import Foundation

// Plain value types for everything Margin stores (spec § Data model). MarginStore maps them
// to database rows; nothing here knows about persistence.

/// Fields every stored thing has. `deletedAt` is a soft delete, so undo and future sync
/// stay simple.
public struct RecordInfo: Hashable, Codable, Sendable {
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(createdAt: Date, updatedAt: Date? = nil, deletedAt: Date? = nil) {
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.deletedAt = deletedAt
    }
}

/// How much a task matters. Raw values are what the database stores.
public enum Priority: Int, CaseIterable, Codable, Comparable, Sendable {
    case none = 0
    case low
    case medium
    case high

    public static func < (lhs: Priority, rhs: Priority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// When something is due: a whole day, or a moment on it.
public struct DueDate: Hashable, Codable, Sendable {
    /// Start of the day when `hasTime` is false.
    public var date: Date
    public var hasTime: Bool

    public init(date: Date, hasTime: Bool) {
        self.date = date
        self.hasTime = hasTime
    }
}

/// A list: a title and lines. "Today" is a built-in one that always exists.
public struct TaskList: Identifiable, Hashable, Codable, Sendable {
    /// The built-in Today list has the same id on every Mac.
    public static let todayID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 1))

    public var id: UUID
    public var title: String
    public var emoji: String?
    public var dueAt: Date?
    public var templateID: UUID?
    public var sortKey: String
    public var archivedAt: Date?
    public var record: RecordInfo

    public init(
        id: UUID = UUID(),
        title: String,
        emoji: String? = nil,
        dueAt: Date? = nil,
        templateID: UUID? = nil,
        sortKey: String,
        archivedAt: Date? = nil,
        record: RecordInfo
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.dueAt = dueAt
        self.templateID = templateID
        self.sortKey = sortKey
        self.archivedAt = archivedAt
        self.record = record
    }
}

/// One line in a list: a task, or a `##` section heading. `parentID` and `sortKey` make
/// the outline.
public struct Item: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case task
        case section
    }

    public enum State: String, Codable, Sendable {
        case open
        case done
        case skipped
    }

    /// Who added it. Stored as `user` or `mcp:<app>`.
    public enum Source: Hashable, Sendable {
        case user
        case mcp(app: String)
    }

    /// The note line a task was made from.
    public struct NoteLine: Hashable, Codable, Sendable {
        public var noteID: UUID
        public var lineID: String

        public init(noteID: UUID, lineID: String) {
            self.noteID = noteID
            self.lineID = lineID
        }
    }

    public var id: UUID
    public var listID: UUID
    public var parentID: UUID?
    public var kind: Kind
    public var text: String
    /// Plain text, shown in the task's details. Not a `Note`.
    public var notes: String
    public var sortKey: String
    public var state: State
    public var due: DueDate?
    public var priority: Priority
    public var completedAt: Date?
    public var source: Source
    public var noteLine: NoteLine?
    /// A section whose lines are hidden.
    public var isFolded: Bool
    public var record: RecordInfo

    public init(
        id: UUID = UUID(),
        listID: UUID,
        parentID: UUID? = nil,
        kind: Kind = .task,
        text: String,
        notes: String = "",
        sortKey: String,
        state: State = .open,
        due: DueDate? = nil,
        priority: Priority = .none,
        completedAt: Date? = nil,
        source: Source = .user,
        noteLine: NoteLine? = nil,
        isFolded: Bool = false,
        record: RecordInfo
    ) {
        self.id = id
        self.listID = listID
        self.parentID = parentID
        self.kind = kind
        self.text = text
        self.notes = notes
        self.sortKey = sortKey
        self.state = state
        self.due = due
        self.priority = priority
        self.completedAt = completedAt
        self.source = source
        self.noteLine = noteLine
        self.isFolded = isFolded
        self.record = record
    }
}

extension Item.Source: RawRepresentable, Codable {
    private static let mcpPrefix = "mcp:"

    public init?(rawValue: String) {
        if rawValue == "user" {
            self = .user
        } else if rawValue.hasPrefix(Self.mcpPrefix), rawValue.count > Self.mcpPrefix.count {
            self = .mcp(app: String(rawValue.dropFirst(Self.mcpPrefix.count)))
        } else {
            return nil
        }
    }

    public var rawValue: String {
        switch self {
        case .user: "user"
        case let .mcp(app): Self.mcpPrefix + app
        }
    }
}

/// The ticket a task points to.
public struct ItemLink: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var itemID: UUID
    public var url: String
    public var provider: TicketLink.Provider?
    /// `MRG-51`, or `#42` on GitHub.
    public var ticketID: String
    public var record: RecordInfo

    public init(id: UUID = UUID(), itemID: UUID, ticket: TicketLink, record: RecordInfo) {
        self.init(
            id: id,
            itemID: itemID,
            url: ticket.url.absoluteString,
            provider: ticket.provider,
            ticketID: ticket.ticketID,
            record: record
        )
    }

    public init(
        id: UUID,
        itemID: UUID,
        url: String,
        provider: TicketLink.Provider?,
        ticketID: String,
        record: RecordInfo
    ) {
        self.id = id
        self.itemID = itemID
        self.url = url
        self.provider = provider
        self.ticketID = ticketID
        self.record = record
    }
}

/// A note. The body is plain Markdown.
public struct Note: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String
    public var isPinned: Bool
    public var sortKey: String
    /// The folder it's in (N12). Nil when it's in none.
    public var folderID: UUID?
    public var record: RecordInfo

    public init(
        id: UUID = UUID(),
        title: String,
        body: String = "",
        isPinned: Bool = false,
        sortKey: String,
        folderID: UUID? = nil,
        record: RecordInfo
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.isPinned = isPinned
        self.sortKey = sortKey
        self.folderID = folderID
        self.record = record
    }
}

/// A group of notes (spec N12), such as "Standups". Folders hold notes, not other folders.
public struct NoteFolder: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var title: String
    /// New notes in it are titled with the day they're made, e.g. "Mon, Dec 21".
    public var datesNotes: Bool
    public var sortKey: String
    public var record: RecordInfo

    public init(
        id: UUID = UUID(),
        title: String,
        datesNotes: Bool = false,
        sortKey: String,
        record: RecordInfo
    ) {
        self.id = id
        self.title = title
        self.datesNotes = datesNotes
        self.sortKey = sortKey
        self.record = record
    }

    /// A dated note's title: the day, short, in the user's language. "Mon, Dec 21".
    public static func datedTitle(for date: Date, calendar: Calendar, locale: Locale) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar)
            .weekday(.abbreviated).month(.abbreviated).day()
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }
}

/// A `#tag` found in a note body, without the `#`.
public struct Tag: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var record: RecordInfo

    public init(id: UUID = UUID(), name: String, record: RecordInfo) {
        self.id = id
        self.name = name
        self.record = record
    }
}

/// A reusable outline, stamped into a list by typing its `/command`.
public struct Template: Identifiable, Hashable, Codable, Sendable {
    public struct Line: Hashable, Codable, Sendable {
        public var kind: Item.Kind
        public var text: String
        /// A date relative to the stamped list, as typed ("+2d"). GGS-124 resolves it.
        public var relativeDue: String?
        public var children: [Line]

        public init(kind: Item.Kind = .task, text: String, relativeDue: String? = nil, children: [Line] = []) {
            self.kind = kind
            self.text = text
            self.relativeDue = relativeDue
            self.children = children
        }
    }

    public var id: UUID
    public var name: String
    /// Including the slash: `/release`.
    public var command: String
    public var body: [Line]
    public var record: RecordInfo

    public init(id: UUID = UUID(), name: String, command: String, body: [Line], record: RecordInfo) {
        self.id = id
        self.name = name
        self.command = command
        self.body = body
        self.record = record
    }
}
