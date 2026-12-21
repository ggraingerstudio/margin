import AppKit

/// The keys on the right of a task's ••• menu. They work on the selected row, and on the menu's
/// row while it's open.
enum RowShortcut {
    case details
    case due
    case skip
    case unskip
    case nest
    case unnest
    case moveUp
    case moveDown

    /// Nil when the key isn't one of these.
    init?(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard modifiers.isEmpty || modifiers == .shift else { return nil }
        let isShifted = modifiers == .shift
        switch event.keyCode {
        case KeyCode.rightArrow where !isShifted: self = .details
        case KeyCode.tab: self = isShifted ? .unnest : .nest
        case KeyCode.upArrow where isShifted: self = .moveUp
        case KeyCode.downArrow where isShifted: self = .moveDown
        default: self.init(character: event.charactersIgnoringModifiers, isShifted: isShifted)
        }
    }

    private init?(character: String?, isShifted: Bool) {
        switch character?.lowercased() {
        case "-": self = .skip
        // + is ⇧= on most keyboards, so = alone counts too.
        case "+", "=": self = .unskip
        case "d" where !isShifted: self = .due
        default: return nil
        }
    }

    var label: String {
        switch self {
        case .details: "→"
        case .due: "D"
        case .skip: "−"
        case .unskip: "+"
        case .nest: "Tab"
        case .unnest: "⇧Tab"
        case .moveUp: "⇧↑"
        case .moveDown: "⇧↓"
        }
    }

    /// Whether holding the key down keeps going.
    var repeats: Bool {
        switch self {
        case .moveUp, .moveDown: true
        default: false
        }
    }
}

extension OutlineEditor {
    func perform(_ shortcut: RowShortcut, on id: UUID) {
        guard let item = row(id)?.item else { return }
        switch shortcut {
        case .details: openDetails(id)
        case .due:
            if item.kind == .task, item.state == .open {
                editDue(of: item)
            } else {
                NSSound.beep()
            }
        case .skip, .unskip:
            // Already that way: nothing to do.
            if (item.state == .skipped) == (shortcut == .unskip) {
                skip(item)
            }
        case .nest: nest(id)
        case .unnest: unnest(id)
        case .moveUp: shift(id, down: false)
        case .moveDown: shift(id, down: true)
        }
    }
}
