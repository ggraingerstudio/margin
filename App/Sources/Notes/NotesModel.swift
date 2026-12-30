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
    /// The panel's one ••• menu, shared with Lists. A folder's opens with its id.
    @ObservationIgnored let menu: MenuModel
    @ObservationIgnored private var searching: Task<Void, Never>?
    @ObservationIgnored private var lastSave: Task<Void, Never>?

    init(database: MarginDatabase, commands: CommandLog, toasts: ToastModel, menu: MenuModel) {
        self.database = database
        self.commands = commands
        self.toasts = toasts
        self.menu = menu
        Task { await follow() }
    }

    /// Every note, in the order the sidebar shows them.
    var all: [NoteSummary] {
        (index?.pinned ?? []) + (index?.folders ?? []).flatMap(\.notes) + (index?.recent ?? [])
    }

    /// Folders shut in the sidebar and on the Notes page. How they look, so not a command.
    var collapsedFolders: Set<UUID> = NotesModel.savedCollapsedFolders() {
        didSet {
            UserDefaults.standard.set(collapsedFolders.map(\.uuidString), forKey: Self.collapsedFoldersKey)
        }
    }

    /// The folder whose name is being typed.
    var renamingFolder: UUID?
    /// The folder each new, unsaved note goes in when it's saved.
    @ObservationIgnored var newNoteFolders: [UUID: UUID] = [:]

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
    func newNoteID(in folder: UUID? = nil) -> UUID {
        if let editor, !editor.isSaved, editor.isEmpty, newNoteFolders[editor.id] == folder {
            return editor.id
        }
        let id = UUID()
        newNoteFolders[id] = folder
        return id
    }

    /// Leaving the note's page, or closing the panel: saves what's left to save.
    func saveOpenNote() {
        editor?.saveNow()
    }

    /// Saves the open note, and waits for that and any save already on its way.
    func saveTyping() async {
        editor?.saveNow()
        await lastSave?.value
    }

    /// Runs a save after the ones before it.
    @discardableResult
    func enqueue(_ save: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = lastSave
        let task = Task {
            await previous?.value
            await save()
        }
        lastSave = task
        return task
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

/// One note being read or written. Saves as it's typed (`Autosave`), and right away on leaving.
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
    /// The `/word` at the start of a line, and what the line could become (N7).
    var slashPicker: SlashPicker?
    /// Esc closed the `/` menu that starts here; it stays closed until that `/` goes.
    var slashDismissedAt: Int?
    /// The caret's line, for the toolbar (N10).
    var caretLine = CaretLine()
    /// The to-dos made from its lines, by line id.
    private(set) var todos: [String: NoteTodo] = [:]
    /// The folder a new note is saved in (N12).
    private(set) var folderID: UUID?
    /// The day's date, given as a new note's title by a dated folder. A note with only that
    /// isn't saved.
    private(set) var autoTitle: String?
    /// The body's text view, to type into from outside (a picked link).
    @ObservationIgnored weak var textView: NSTextView?

    @ObservationIgnored unowned let notes: NotesModel
    @ObservationIgnored private let autosave = Autosave()
    @ObservationIgnored private var following: [Task<Void, Never>] = []
    @ObservationIgnored private var saved = (title: "", body: "")

    init(id: UUID, notes: NotesModel) {
        self.id = id
        self.notes = notes
    }

    var isEmpty: Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return (title.isEmpty || title == autoTitle)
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
        guard let note else {
            // Not saved yet: a new note, maybe in a folder that dates its notes.
            startNew()
            isLoaded = true
            follow()
            return true
        }
        isLoaded = true
        follow()
        isSaved = true
        saved = (note.title, note.body)
        title = note.title
        body = note.body
        updatedAt = note.record.updatedAt
        tags = NoteText.tags(in: note.body)
        autosave.cancel()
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

    /// Files a new note in the folder it was made in, titled with the day if that folder dates
    /// its notes. Set before the note counts as loaded, so it isn't saved yet.
    private func startNew() {
        guard let folder = notes.newNoteFolders[id] else { return }
        folderID = folder
        let contents = notes.index?.folders.first { $0.id == folder }
        if contents?.folder.datesNotes == true {
            let date = NoteFolder.datedTitle(for: Date(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent)
            autoTitle = date
            title = date
        }
    }

    func saveNow() {
        autosave.cancel()
        notes.enqueue { await self.save() }
    }

    /// Saves what's typed, and waits for it.
    func saveAndWait() async {
        autosave.cancel()
        await notes.enqueue { await self.save() }.value
    }

    /// Shows text saved from elsewhere, such as checking one of its to-dos in a list or
    /// undoing ⌘↵. Typing that isn't saved yet wins.
    func adopt(body new: String) {
        guard new != body, body == saved.body else { return }
        saved.body = new
        body = new
        updatedAt = Date()
    }

    /// A title saved from elsewhere, such as an AI app renaming the note. Typing wins here too.
    func adopt(title new: String) {
        guard new != title, title == saved.title else { return }
        saved.title = new
        title = new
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
                            adopt(title: note.title)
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
        autosave.typed { [weak self] in self?.saveNow() }
    }

    private func save() async {
        let current = (title: title, body: body)
        guard current != saved, isSaved || !isEmpty else { return }
        let kept = Set(NoteText.todoLines(in: current.body).map(\.id))
        let removed = NoteText.todoLines(in: saved.body).compactMap { kept.contains($0.id) ? nil : todos[$0.id] }
        saved = current
        if isSaved, !removed.isEmpty {
            // Its tasks go too: one step ⌘Z and the toast's Undo can take back.
            await deleteTodos(removed, title: current.title, body: current.body)
            return
        }
        let command: Command = isSaved
            ? .editNote(id, title: current.title, body: current.body)
            : .addNote(id: id, title: current.title, body: current.body, folder: folderID)
        isSaved = true
        updatedAt = Date()
        await notes.perform(command)
    }
}

private extension NoteEditor {
    /// Saves text with linked to-do lines taken out, which deletes their tasks.
    func deleteTodos(_ removed: [NoteTodo], title: String, body: String) async {
        updatedAt = Date()
        do {
            let entry = try await notes.performUndoable(.editNote(id, title: title, body: body))
            let message = removed.count == 1
                ? "Deleted the to-do from \(removed[0].listTitle)"
                : "Deleted \(removed.count) to-dos"
            notes.toasts.show(message, undoes: entry?.id)
        } catch {
            NotesModel.log.error("Couldn't save the note: \(error.localizedDescription)")
            NSSound.beep()
            notes.toasts.show("Couldn't save the note. Try again.", icon: .none)
        }
    }
}

/// ⌘⇧↵: the lists a note's line could go to, under it.
struct ListPicker: Equatable {
    /// Where the line is in the body.
    var line: Int
    var lists: [TaskList]
    var highlighted = 0
    var caret: CGRect
    /// The to-do being moved to another list, when its list tag was clicked. Nil when the
    /// picker makes a new to-do.
    var moving: UUID?

    /// The headers above rows, by row: "Lists", or the to-do's list first and then "Other lists".
    var headers: [Int: String] {
        guard moving != nil else { return [0: "Lists"] }
        return lists.count > 1 ? [1: "Other lists"] : [:]
    }

    /// The to-do's own list, first when moving, is marked "Active list".
    var notes: [Int: String] {
        moving == nil ? [:] : [0: "Active list"]
    }
}

/// What the line a `/` starts could become.
struct SlashPicker: Equatable {
    /// Where the `/` is in the body.
    var start: Int
    var query: String
    var items: [NoteSlash.Item]
    var highlighted = 0
    var caret: CGRect

    var highlightedItem: NoteSlash.Item? {
        items.indices.contains(highlighted) ? items[highlighted] : nil
    }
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
