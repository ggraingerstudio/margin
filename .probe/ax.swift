import AppKit
import ApplicationServices
setbuf(stdout, nil)
let args = CommandLine.arguments
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "studio.ggrainger.margin").first else { print("not running"); exit(1) }
let ax = AXUIElementCreateApplication(app.processIdentifier)
func get(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
func str(_ e: AXUIElement, _ a: String) -> String { get(e, a).map { "\($0)" } ?? "" }
func dump(_ e: AXUIElement, _ depth: Int) {
    var names: CFArray?; AXUIElementCopyActionNames(e, &names)
    let acts = ((names as? [String]) ?? []).map { $0.split(separator: "\n").first.map(String.init) ?? $0 }.filter { !["AXShowMenu","AXScrollToVisible"].contains($0) }
    var line = String(repeating: "  ", count: depth) + str(e, "AXRole")
    for a in ["AXSubrole","AXTitle","AXDescription","AXValue","AXHelp","AXPlaceholderValue","AXSelected","AXFocused"] { let s = str(e, a); if !s.isEmpty, s != "0" { line += " \(a.dropFirst(2))=“\(s.prefix(90))”" } }
    if !acts.isEmpty { line += " acts=\(acts)" }
    print(line)
    for c in (get(e, "AXChildren") as? [AXUIElement]) ?? [] { dump(c, depth + 1) }
}
func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
    for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!; e.flags = flags; e.post(tap: .cghidEventTap) }
}
switch args[1] {
case "dump":
    for w in (get(ax, "AXWindows") as? [AXUIElement]) ?? [] { dump(w, 0) }
    print("-- children"); for c in (get(ax, "AXChildren") as? [AXUIElement]) ?? [] { print(str(c, "AXRole"), str(c, "AXSubrole"), str(c, "AXTitle")) }
    if let f = get(ax, "AXFocusedUIElement") { print("focused:"); dump(f as! AXUIElement, 1) }
case "focused":
    if let f = get(ax, "AXFocusedUIElement") { print("focused:", str(f as! AXUIElement, "AXRole"), str(f as! AXUIElement, "AXDescription"), "=", str(f as! AXUIElement, "AXValue")) } else { print("focused: nothing") }
case "focus": // description, value prefix: put the cursor at the end of that field
    func find(_ e: AXUIElement) -> AXUIElement? {
        if str(e, "AXRole").hasPrefix("AXText"), str(e, "AXDescription") == args[2], args.count < 4 || str(e, "AXValue").hasPrefix(args[3]) { return e }
        for c in (get(e, "AXChildren") as? [AXUIElement]) ?? [] { if let f = find(c) { return f } }
        return nil
    }
    let t = ContinuousClock.now
    var done = false
    while !done, ContinuousClock.now - t < .seconds(8) {
        for w in (get(ax, "AXWindows") as? [AXUIElement]) ?? [] {
            if let f = find(w) {
                if get(f, "AXFocused") as? Bool == true { done = true } else { AXUIElementSetAttributeValue(f, "AXFocused" as CFString, kCFBooleanTrue) }
                break
            }
        }
        usleep(200_000)
    }
    print("focus", args[2], done, "after", ContinuousClock.now - t)
    key(124, .maskCommand); usleep(200_000)
case "key": key(CGKeyCode(Int(args[2])!), args.count > 3 ? CGEventFlags(rawValue: UInt64(args[3], radix: 16)!) : [])
case "toggle":
    for i in 0 ..< 8 {
        let t = ContinuousClock.now
        key(49, .maskAlternate)
        var ok = false
        while ContinuousClock.now - t < .seconds(5) {
            if let f = get(ax, "AXFocusedUIElement"), ["AXTextField","AXTextArea"].contains(str(f as! AXUIElement, "AXRole")) { ok = true; break }
            usleep(1000)
        }
        print("open \(i):", ok ? "\((ContinuousClock.now - t))" : "timeout")
        usleep(1_200_000); key(49, .maskAlternate); usleep(1_200_000)
    }
case "type":
    for ch in args[2] {
        let u = Array(String(ch).utf16)
        for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)!; e.flags = []; e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u); e.post(tap: .cghidEventTap) }
        usleep(args.count > 3 ? UInt32(args[3])! : 25000)
    }
case "quit": print("terminate", app.terminate())
    let t = ContinuousClock.now
    while !app.isTerminated, ContinuousClock.now - t < .seconds(8) { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
    print("quit took", ContinuousClock.now - t, app.isTerminated)
default: break
}
