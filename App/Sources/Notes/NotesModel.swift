import AppKit
import MarginKit
import MarginStore
import Observation
import OSLog
import SwiftUI

/// What the Notes pages do: list and search notes, and keep the open one saved.
@MainActor
@Observable
final class NotesModel {
    private(set) var index: NotesIndex?
    /// What's typed in the Notes page's search field.
    var query = "" {
        didSet { search() }
    }

    /// The notes matching `query`, best first. Nil while there's no query.
    private(set) var results: [NoteSummary]?
    /// The note on screen.
    private(set) var editor: NoteEditor?
    /// Asks the search field for the cursor (⌘F).
    var isSearchFocused = false

    /// Every list, for ⌘⇧↵. Set by the panel, from Home's.
    @ObservationIgnored var lists: () -> [TaskList] = { [] }

    @ObservationIgnored let database: MarginDatabase
    @ObservationIgnored private let commands: CommandLog
    @ObservationIgnored let toasts: ToastModel
    @ObservationIgnored private var searching: Task<Void, Never>?

    init(database: MarginDatabase, commands: CommandLog, toasts: ToastModel) {
        self.database = database
        self.commands = commands
        self.toasts = toasts
        Task { await follow() }
    }

    var all: [NoteSummary] {
        (index?.pinned ?? []) + (index?.recent ?? [])
    }

    var count: Int {
        all.count
    }

    // MARK: - The open note

    /// The editor for `id`. A note that isn't saved yet starts empty, with its title focused.
    func open(_ id: UUID) -> NoteEditor {
        if let editor, editor.id == id {
            return editor
        }
        editor?.saveNow()
        let editor = NoteEditor(id: id, notes: self)
        self.editor = editor
        return editor
    }

    /// A new note's id, for its page. Nothing is saved until something is typed.
    func newNoteID() -> UUID {
        if let editor, !editor.isSaved, editor.isEmpty {
            return editor.id
        }
        return UUID()
    }

    /// Leaving the note's page, or closing the panel: saves what's left to save.
    func saveOpenNote() {
        editor?.saveNow()
    }

    /// The note with this title, or a new one with it. For `[[links]]`.
    func noteID(titled title: String) async -> UUID {
        let titles = await (try? database.noteTitles()) ?? []
        if let match = titles.first(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) {
            return match.id
        }
        let id = UUID()
        await perform(.addNote(id: id, title: title, body: ""))
        return id
    }

    /// Saves without an undo step: typing has its own undo.
    func perform(_ command: Command) async {
        do {
            try await commands.perform(command, remembers: false)
        } catch {
            Self.log.error("Couldn't save the note: \(error.localizedDescription)")
            NSSound.beep()
            toasts.show("Couldn't save the note. Try again.", icon: .none)
        }
    }

    /// Runs a command ⌘Z and a toast's Undo can take back.
    func performUndoable(_ command: Command) async throws -> CommandLog.Entry? {
        try await commands.perform(command)
    }

    // MARK: - Private

    private func follow() async {
        do {
            for try await latest in database.notesIndex() {
                index = latest
                if !query.isEmpty {
                    search()
                }
            }
        } catch {
            Self.log.error("Notes stopped updating: \(error.localizedDescription)")
        }
    }

    /// `#tag` filters by tag; anything else searches titles and text.
    private func search() {
        searching?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            results = nil
            return
        }
        if text.hasPrefix("#") {
            let tag = text.dropFirst().lowercased()
            results = all.filter { note in note.tags.contains { $0.lowercased().hasPrefix(tag) } }
            return
        }
        searching = Task {
            guard let found = try? await database.search(text), !Task.isCancelled else { return }
            let byID = Dictionary(all.map { ($0.id, $0) }) { first, _ in first }
            results = found.notes.compactMap { byID[$0.id] }
        }
    }

    static let log = Logger(subsystem: "studio.ggrainger.margin", category: "notes")
}

/// One note being read or written. Saves 300 ms after typing stops, and right away on leaving.
@MainActor
@Observable
final class NoteEditor {
    let id: UUID
    var title = "" {
        didSet {
            if title != oldValue {
                scheduleSave()
            }
        }
    }

    var body = "" {
        didSet {
            if body != oldValue {
                scheduleSave()
            }
        }
    }

    /// In the database. A new note isn't until something is typed.
    private(set) var isSaved = false
    /// Read from the database; a new note is loaded at once.
    private(set) var isLoaded = false
    private(set) var updatedAt: Date?
    private(set) var tags: [String] = []
    /// Something was written in the text since the note opened.
    var wasTypedIn = false
    /// The `[[` being typed, and the notes it could mean.
    var linkPicker: LinkPicker?
    /// ⌘⇧↵: the lists the line could go to.
    var listPicker: ListPicker?
    /// The caret's line, for the toolbar (N10).
    var caretLine = CaretLine()
    /// The to-dos made from its lines, by line id.
    private(set) var todos: [String: NoteTodo] = [:]
    /// The body's text view, to type into from outside (a picked link).
    @ObservationIgnored weak var textView: NSTextView?

    @ObservationIgnored unowned let notes: NotesModel
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var following: [Task<Void, Never>] = []
    @ObservationIgnored private var saved = (title: "", body: "")

    init(id: UUID, notes: NotesModel) {
        self.id = id
        self.notes = notes
    }

    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Fills the editor from the database, once. Returns false if the note is gone.
    func load() async -> Bool {
        guard !isLoaded else { return true }
        var note: Note?
        do {
            for try await latest in notes.database.note(id) {
                note = latest
                break
            }
        } catch {
            NotesModel.log.error("Couldn't open the note: \(error.localizedDescription)")
        }
        isLoaded = true
        follow()
        guard let note else {
            // Not saved yet: a new note.
            return true
        }
        isSaved = true
        saved = (note.title, note.body)
        title = note.title
        body = note.body
        updatedAt = note.record.updatedAt
        tags = NoteText.tags(in: note.body)
        pending?.cancel()
        return true
    }

    /// Puts the cursor in the text, at its start or end. Waits a moment for the text view to
    /// be in its window.
    func focusBody(atEnd: Bool) {
        Task { @MainActor [weak self] in
            for _ in 0 ..< 10 {
                if let view = self?.textView, let window = view.window {
                    window.makeFirstResponder(view)
                    view.setSelectedRange(NSRange(location: atEnd ? (view.string as NSString).length : 0, length: 0))
                    view.scrollRangeToVisible(view.selectedRange())
                    return
                }
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    func saveNow() {
        pending?.cancel()
        Task { await save() }
    }

    /// Saves what's typed, and waits for it.
    func saveAndWait() async {
        pending?.cancel()
        await save()
    }

    /// Shows text saved from elsewhere, such as checking one of its to-dos in a list or
    /// undoing ⌘↵. Typing that isn't saved yet wins.
    func adopt(body new: String) {
        guard new != body, body == saved.body else { return }
        saved.body = new
        body = new
        updatedAt = Date()
    }

    /// Keeps the note and its to-dos up to date while it's open.
    private func follow() {
        following.forEach { $0.cancel() }
        let database = notes.database
        let id = id
        following = [
            Task { [weak self] in
                do {
                    for try await note in database.note(id) {
                        guard let self else { return }
                        if let note {
                            adopt(body: note.body)
                        }
                    }
                } catch {
                    NotesModel.log.error("The note stopped updating: \(error.localizedDescription)")
                }
            },
            Task { [weak self] in
                do {
                    for try await todos in database.noteTodos(id) {
                        guard let self else { return }
                        self.todos = todos
                    }
                } catch {
                    NotesModel.log.error("The note's to-dos stopped updating: \(error.localizedDescription)")
                }
            },
        ]
    }

    private func scheduleSave() {
        guard isLoaded else { return }
        tags = NoteText.tags(in: body)
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await self?.save()
        }
    }

    private func save() async {
        let current = (title: title, body: body)
        guard current != saved, isSaved || !isEmpty else { return }
        saved = current
        let command: Command = isSaved
            ? .editNote(id, title: current.title, body: current.body)
            : .addNote(id: id, title: current.title, body: current.body)
        isSaved = true
        updatedAt = Date()
        await notes.perform(command)
    }
}

/// ⌘⇧↵: the lists a note's line could go to, under it.
struct ListPicker: Equatable {
    /// Where the line is in the body.
    var line: Int
    var lists: [TaskList]
    var highlighted = 0
    var caret: CGRect
}

/// The notes a `[[` being typed could link to.
struct LinkPicker: Equatable {
    /// Where the `[[` starts in the body.
    var start: Int
    var query: String
    var matches: [String]
    var highlighted = 0
    /// Where the caret is, in the text view, to put the list under it.
    var caret: CGRect

    var highlightedTitle: String? {
        matches.indices.contains(highlighted) ? matches[highlighted] : nil
    }
}
