import AppKit
import KeyboardShortcuts
import MarginKit
import Observation

/// The keys for every command (Settings → Shortcuts). Open Margin and Quick actions are global
/// hotkeys, so they live in KeyboardShortcuts; the rest are a `ShortcutMap` in UserDefaults.
@MainActor
@Observable
final class ShortcutStore {
    static let shared = ShortcutStore()

    private(set) var map: ShortcutMap
    /// The command whose new keys are being pressed in Settings.
    private(set) var recording: ShortcutCommand?
    /// Why the last keys pressed weren't taken.
    private(set) var refusal: String?
    /// Bumped when a global hotkey changes, so its label redraws.
    private var globalRevision = 0

    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "shortcuts.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        map = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(ShortcutMap.self, from: $0) }
            ?? ShortcutMap()
    }

    // MARK: Reading

    func combos(for command: ShortcutCommand) -> [KeyCombo] {
        if let name = command.hotkeyName {
            _ = globalRevision
            return KeyboardShortcuts.getShortcut(for: name).map { [KeyCombo($0)] } ?? []
        }
        return map.combos(for: command)
    }

    /// Whether `event` is one of `command`'s keys.
    func matches(_ command: ShortcutCommand, _ event: NSEvent) -> Bool {
        combos(for: command).contains(KeyCombo(event))
    }

    /// "⌘N", or nil when the command has no keys.
    func label(for command: ShortcutCommand) -> String? {
        combos(for: command).first.map(Self.label)
    }

    static func label(_ combo: KeyCombo) -> String {
        if let special = specialKeys[combo.keyCode] {
            return combo.modifiers.symbols + special
        }
        let key = KeyboardShortcuts.Key(rawValue: Int(combo.keyCode))
        return KeyboardShortcuts.Shortcut(key, modifiers: combo.modifiers.flags).description
    }

    // MARK: Recording

    func startRecording(_ command: ShortcutCommand) {
        recording = command
        refusal = nil
        // So ⌥Space can be pressed as a new key instead of closing the panel.
        KeyboardShortcuts.disable(.openHome)
    }

    func stopRecording() {
        guard recording != nil else { return }
        recording = nil
        KeyboardShortcuts.enable(.openHome)
    }

    /// While recording, every key comes here. Esc cancels, ⌫ clears, anything else is tried.
    /// Returns true when the key was used.
    func record(_ event: NSEvent) -> Bool {
        guard let command = recording else { return false }
        let combo = KeyCombo(event)
        if combo.modifiers.isEmpty, combo.keyCode == KeyCodes.escape {
            stopRecording()
        } else if combo.modifiers.isEmpty, combo.keyCode == KeyCodes.delete {
            clear(command)
            stopRecording()
        } else if let refusal = refusal(combo, for: command) {
            self.refusal = refusal
            NSSound.beep()
        } else {
            set(combo, for: command)
            stopRecording()
        }
        return true
    }

    // MARK: Changing

    func reset(_ command: ShortcutCommand) {
        if let name = command.hotkeyName {
            KeyboardShortcuts.reset(name)
            globalRevision += 1
        } else {
            map.reset(command)
            save()
        }
    }

    func resetAll() {
        KeyboardShortcuts.reset(.openHome, .quickActions)
        globalRevision += 1
        map.resetAll()
        save()
    }

    var isDefault: Bool {
        map.isDefault && ShortcutCommand.allCases.allSatisfy { command in
            command.hotkeyName == nil || combos(for: command) == command.defaults
        }
    }

    // MARK: Private

    private func refusal(_ combo: KeyCombo, for command: ShortcutCommand) -> String? {
        // The globals are checked against everything; the map doesn't know their current keys.
        var everything = map
        for global in ShortcutCommand.allCases where global.hotkeyName != nil && global != command {
            if let keys = combos(for: global).first {
                everything.forceSet(keys, for: global)
            }
        }
        switch everything.refusal(combo, for: command) {
        case .reserved: return "\(Self.label(combo)) keeps its own job"
        case .needsModifier: return "Add ⌘, ⌥ or ⌃, so typing isn't caught"
        case let .taken(other): return "\(Self.label(combo)) is already \(other.title)"
        case nil: return nil
        }
    }

    private func set(_ combo: KeyCombo, for command: ShortcutCommand) {
        if let name = command.hotkeyName {
            KeyboardShortcuts.setShortcut(
                .init(carbonKeyCode: Int(combo.keyCode), carbonModifiers: 0)
                    .with(combo.modifiers),
                for: name
            )
            globalRevision += 1
        } else {
            map.set(combo, for: command)
            save()
        }
    }

    private func clear(_ command: ShortcutCommand) {
        if let name = command.hotkeyName {
            KeyboardShortcuts.setShortcut(nil, for: name)
            globalRevision += 1
        } else {
            map.clear(command)
            save()
        }
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(map), forKey: Self.key)
    }

    /// Keys whose name the hotkey library doesn't spell the way Margin does.
    private static let specialKeys: [UInt16: String] = [
        KeyCodes.space: " Space",
        KeyCodes.returnKey: "↵",
        KeyCodes.upArrow: "↑",
        KeyCodes.downArrow: "↓",
        KeyCodes.leftArrow: "←",
        KeyCodes.rightArrow: "→",
        KeyCodes.minus: "−",
        KeyCodes.equal: "=",
    ]
}

extension ShortcutCommand {
    /// The two that work from anywhere.
    var hotkeyName: KeyboardShortcuts.Name? {
        switch self {
        case .openMargin: .openHome
        case .quickActions: .quickActions
        default: nil
        }
    }
}

extension KeyCombo {
    init(_ event: NSEvent) {
        self.init(event.keyCode, KeyModifiers(event.modifierFlags))
    }

    init(_ shortcut: KeyboardShortcuts.Shortcut) {
        self.init(UInt16(shortcut.carbonKeyCode), KeyModifiers(shortcut.modifiers))
    }
}

extension KeyModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        var modifiers: KeyModifiers = []
        if flags.contains(.command) {
            modifiers.insert(.command)
        }
        if flags.contains(.option) {
            modifiers.insert(.option)
        }
        if flags.contains(.control) {
            modifiers.insert(.control)
        }
        if flags.contains(.shift) {
            modifiers.insert(.shift)
        }
        self = modifiers
    }

    var flags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if contains(.command) {
            flags.insert(.command)
        }
        if contains(.option) {
            flags.insert(.option)
        }
        if contains(.control) {
            flags.insert(.control)
        }
        if contains(.shift) {
            flags.insert(.shift)
        }
        return flags
    }
}

private extension KeyboardShortcuts.Shortcut {
    func with(_ modifiers: KeyModifiers) -> Self {
        KeyboardShortcuts.Shortcut(
            KeyboardShortcuts.Key(rawValue: carbonKeyCode),
            modifiers: modifiers.flags
        )
    }
}

extension ShortcutMap {
    /// Puts `combo` on `command` without checking, to look for clashes against it.
    mutating func forceSet(_ combo: KeyCombo, for command: ShortcutCommand) {
        var changes = changes
        changes[command] = [combo]
        self = ShortcutMap(changes: changes)
    }
}
