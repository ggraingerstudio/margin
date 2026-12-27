import Foundation

/// ⌘ ⌥ ⌃ ⇧, without AppKit so the rules can be tested anywhere.
public struct KeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let command = Self(rawValue: 1 << 0)
    public static let option = Self(rawValue: 1 << 1)
    public static let control = Self(rawValue: 1 << 2)
    public static let shift = Self(rawValue: 1 << 3)

    /// "⌃⌥⇧⌘", in Apple's order.
    public var symbols: String {
        (contains(.control) ? "⌃" : "") + (contains(.option) ? "⌥" : "")
            + (contains(.shift) ? "⇧" : "") + (contains(.command) ? "⌘" : "")
    }
}

/// One key and its modifiers. The key is a virtual key code (the key's place on the keyboard),
/// as macOS and the global-hotkey library use.
public struct KeyCombo: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    public var modifiers: KeyModifiers

    public init(_ keyCode: UInt16, _ modifiers: KeyModifiers = []) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Keys that keep their job and can't be given another: arrows, ↵, Esc, Tab, ⌫, Space.
    public var isReserved: Bool {
        let fixed: Set<UInt16> = [
            KeyCodes.returnKey, KeyCodes.keypadEnter, KeyCodes.escape, KeyCodes.tab, KeyCodes.delete,
            KeyCodes.space, KeyCodes.upArrow, KeyCodes.downArrow, KeyCodes.leftArrow, KeyCodes.rightArrow,
        ]
        return fixed.contains(keyCode) && modifiers.subtracting(.shift).isEmpty
    }
}

// swiftlint:disable identifier_name
/// The virtual key codes Margin's defaults use (Carbon `kVK_…`).
public enum KeyCodes {
    public static let a: UInt16 = 0
    public static let d: UInt16 = 2
    public static let f: UInt16 = 3
    public static let z: UInt16 = 6
    public static let one: UInt16 = 18
    public static let two: UInt16 = 19
    public static let three: UInt16 = 20
    public static let equal: UInt16 = 24
    public static let minus: UInt16 = 27
    public static let l: UInt16 = 37
    public static let k: UInt16 = 40
    public static let comma: UInt16 = 43
    public static let n: UInt16 = 45
    public static let period: UInt16 = 47
    public static let slash: UInt16 = 44
    public static let returnKey: UInt16 = 36
    public static let tab: UInt16 = 48
    public static let space: UInt16 = 49
    public static let delete: UInt16 = 51
    public static let escape: UInt16 = 53
    public static let keypadEnter: UInt16 = 76
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126
}

// swiftlint:enable identifier_name

/// Every command that has keys, in the order Settings → Shortcuts lists them.
public enum ShortcutCommand: String, CaseIterable, Codable, Identifiable, Sendable {
    case openMargin
    case quickActions
    case goLists
    case goHome
    case goNotes
    case search
    case settings
    case newItem
    case undo
    case redo
    case dueDate
    case skip
    case bringBack
    case fold
    case checkbox
    case link
    case promoteToToday
    case chooseList

    public enum Group: String, CaseIterable, Sendable {
        case anywhere = "Anywhere"
        case panel = "In the panel"
        case tasks = "A selected task"
        case notes = "Writing a note"
    }

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .openMargin: "Open Margin"
        case .quickActions: "Quick actions"
        case .goLists: "Lists"
        case .goHome: "Home"
        case .goNotes: "Notes"
        case .search: "Search"
        case .settings: "Settings"
        case .newItem: "New list or note"
        case .undo: "Undo"
        case .redo: "Redo"
        case .dueDate: "Due date"
        case .skip: "Skip"
        case .bringBack: "Bring back"
        case .fold: "Fold a section"
        case .checkbox: "Checkbox"
        case .link: "Link"
        case .promoteToToday: "Line to a to-do in Today"
        case .chooseList: "Line to a to-do in a list…"
        }
    }

    public var group: Group {
        switch self {
        case .openMargin, .quickActions: .anywhere
        case .goLists, .goHome, .goNotes, .search, .settings, .newItem, .undo, .redo: .panel
        case .dueDate, .skip, .bringBack, .fold: .tasks
        case .checkbox, .link, .promoteToToday, .chooseList: .notes
        }
    }

    /// The keys out of the box. The first is the one shown; the others also work (+ is ⇧= on
    /// most keyboards, so = alone counts).
    public var defaults: [KeyCombo] {
        switch self {
        case .openMargin: [KeyCombo(KeyCodes.space, .option)]
        case .quickActions: [KeyCombo(KeyCodes.downArrow, .option)]
        case .goLists: [KeyCombo(KeyCodes.one, .command)]
        case .goHome: [KeyCombo(KeyCodes.two, .command)]
        case .goNotes: [KeyCombo(KeyCodes.three, .command)]
        case .search: [KeyCombo(KeyCodes.f, .command)]
        case .settings: [KeyCombo(KeyCodes.comma, .command)]
        case .newItem: [KeyCombo(KeyCodes.n, .command)]
        case .undo: [KeyCombo(KeyCodes.z, .command)]
        case .redo: [KeyCombo(KeyCodes.z, [.command, .shift])]
        case .dueDate: [KeyCombo(KeyCodes.d)]
        case .skip: [KeyCombo(KeyCodes.minus)]
        case .bringBack: [KeyCombo(KeyCodes.equal, .shift), KeyCombo(KeyCodes.equal)]
        case .fold: [KeyCombo(KeyCodes.period, .command)]
        case .checkbox: [KeyCombo(KeyCodes.l, [.command, .shift])]
        case .link: [KeyCombo(KeyCodes.k, .command)]
        case .promoteToToday: [KeyCombo(KeyCodes.returnKey, .command)]
        case .chooseList: [KeyCombo(KeyCodes.returnKey, [.command, .shift])]
        }
    }

    /// Work while text is being typed, so a bare key would eat letters: these need ⌘, ⌥ or ⌃.
    /// A selected task's keys work only when nothing is being typed, so a letter is fine there.
    public var needsModifier: Bool {
        group != .tasks
    }

    /// ↵ is fixed everywhere except for these two, which are ⌘↵ and ⌘⇧↵ by design.
    var mayUseReturn: Bool {
        self == .promoteToToday || self == .chooseList
    }
}

/// The user's keys for each command: the defaults with their changes on top.
public struct ShortcutMap: Equatable, Codable, Sendable {
    /// Changed commands. An empty array means the user cleared it.
    public private(set) var changes: [ShortcutCommand: [KeyCombo]] = [:]

    public init(changes: [ShortcutCommand: [KeyCombo]] = [:]) {
        self.changes = changes
    }

    public func combos(for command: ShortcutCommand) -> [KeyCombo] {
        changes[command] ?? command.defaults
    }

    /// The commands `combo` does, in the order Settings lists them.
    public func commands(for combo: KeyCombo) -> [ShortcutCommand] {
        ShortcutCommand.allCases.filter { combos(for: $0).contains(combo) }
    }

    public enum Refusal: Equatable, Sendable {
        /// Arrows, ↵, Esc, Tab, ⌫ and Space keep their jobs.
        case reserved
        /// A bare key there would eat typing.
        case needsModifier
        /// Already the keys for that command.
        case taken(by: ShortcutCommand)
    }

    /// Why `combo` can't be `command`'s keys, or nil when it can.
    public func refusal(_ combo: KeyCombo, for command: ShortcutCommand) -> Refusal? {
        let isReturn = combo.keyCode == KeyCodes.returnKey || combo.keyCode == KeyCodes.keypadEnter
        if combo.isReserved || (isReturn && !command.mayUseReturn) {
            return .reserved
        }
        if command.needsModifier, combo.modifiers.subtracting(.shift).isEmpty {
            return .needsModifier
        }
        if let other = commands(for: combo).first(where: { $0 != command }) {
            return .taken(by: other)
        }
        return nil
    }

    /// Sets `command`'s keys to `combo` alone. Returns the refusal instead when it can't.
    @discardableResult
    public mutating func set(_ combo: KeyCombo, for command: ShortcutCommand) -> Refusal? {
        if let refusal = refusal(combo, for: command) {
            return refusal
        }
        changes[command] = combo == command.defaults.first ? nil : [combo]
        return nil
    }

    /// No keys for `command`.
    public mutating func clear(_ command: ShortcutCommand) {
        changes[command] = []
    }

    public mutating func reset(_ command: ShortcutCommand) {
        changes[command] = nil
    }

    public mutating func resetAll() {
        changes = [:]
    }

    public var isDefault: Bool {
        changes.isEmpty
    }
}
