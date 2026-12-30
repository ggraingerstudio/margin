import AppKit
import MarginDesign
import MarginKit
import MarginStore
import Observation
import OSLog
import SwiftUI

/// Editing one list as an outline: where the cursor is, what's typed but not saved, and what
/// each key does. Lines are saved when the cursor leaves them.
@MainActor
@Observable
final class OutlineEditor {
    /// What has the cursor.
    enum Focus: Hashable {
        case title
        case row(UUID)
        /// The empty line ↵ opens between two rows.
        case insertion
        /// "Add a task", always last.
        case newTask
        /// The due date under a task.
        case due
        /// The notes in a task's details, and the address of its ticket.
        case notes(UUID)
        case ticket
    }

    struct Insertion: Equatable {
        /// The row right above it.
        var after: UUID
        var depth: Int
        var text = ""
    }

    /// The list on screen. Nil until it loads.
    private(set) var contents: ListContents?
    var focus: Focus? {
        didSet {
            if focus != oldValue {
                left(oldValue)
            }
        }
    }

    var insertion: Insertion?
    /// How far in "Add a task" sits, before it's fitted to the rows above it.
    var newTaskDepth = 0
    /// What's typed in each list's "Add a task". Kept when you leave.
    var newTasks: [UUID: String] = [:]
    /// Rows with typing that isn't saved yet.
    var edits: [UUID: String] = [:]
    /// Tasks just checked off, which stay put for a beat.
    var finishing: Set<UUID> = []
    var drag: OutlineDrag?
    /// Open under a task while its due date is being set.
    var dueDraft: DueDraft?
    /// The task whose details are open.
    var detailsID: UUID?
    /// How tall they are, for dragging rows past them.
    @ObservationIgnored var detailsHeight: CGFloat = 0
    /// Notes with typing that isn't saved yet.
    var noteEdits: [UUID: String] = [:]
    /// Open in the details while a ticket is being linked.
    var ticketDraft: TicketDraft?
    /// Every template, for `/` in "Add a task".
    var templates: [Template] = []
    var templateHighlight = 0
    /// What was typed when Esc closed the templates; they stay closed until it changes.
    var templateDismissedFor: String?

    /// The open ••• menu.
    let menu: MenuModel

    @ObservationIgnored let database: MarginDatabase
    @ObservationIgnored private let commands: CommandLog
    @ObservationIgnored let toasts: ToastModel
    @ObservationIgnored private let home: HomeModel
    @ObservationIgnored private var lastStep: Task<Void, Never>?

    init(database: MarginDatabase, commands: CommandLog, toasts: ToastModel, home: HomeModel, menu: MenuModel) {
        self.database = database
        self.commands = commands
        self.toasts = toasts
        self.home = home
        self.menu = menu
        Task { [weak self] in await self?.followTemplates() }
    }

    // MARK: - What's on screen

    var listID: UUID? {
        contents?.list.id
    }

    var page: ListPage {
        guard let contents else {
            return ListPage([], of: UUID(), finishing: [], now: Date(), calendar: .autoupdatingCurrent)
        }
        return ListPage(
            contents.rows,
            of: contents.list.id,
            finishing: finishing.union(home.dots.dots.filter(\.isFinishing).map(\.id)),
            now: Date(),
            calendar: .autoupdatingCurrent
        )
    }

    /// The rows you can see, without folded ones.
    var rows: [OutlineRow] {
        Outline.unfolded(page.rows)
    }

    /// Tasks just refused, and the ones in their way.
    var refusals: RefusalModel {
        home.refusals
    }

    func isFinishing(_ item: Item) -> Bool {
        item.state == .done && finishing.contains(item.id)
    }

    func show(_ latest: ListContents?) {
        contents = latest
        if let insertion, !rows.contains(where: { $0.id == insertion.after }) {
            self.insertion = nil
        }
    }

    /// Forgets the last list before another one opens.
    func reset() {
        focus = nil
        contents = nil
        insertion = nil
        drag = nil
        dueDraft = nil
        detailsID = nil
        ticketDraft = nil
        newTaskDepth = 0
    }

    func row(_ id: UUID) -> OutlineRow? {
        contents?.rows.first { $0.id == id }
    }

    func index(of id: UUID) -> Int? {
        rows.firstIndex { $0.id == id }
    }

    /// Where "Add a task" really sits.
    var fittedNewTaskDepth: Int {
        let rows = rows
        let allowed = Outline.depths(after: rows.indices.last, in: rows)
        return min(max(newTaskDepth, allowed.lowerBound), allowed.upperBound)
    }

    // MARK: - Typing

    /// What a new line would become. Sections don't have dates.
    func preview(_ text: String) -> CapturePreview {
        OutlineText.sectionTitle(text) == nil ? home.preview(text) : CapturePreview()
    }

    func text(of item: Item) -> String {
        edits[item.id] ?? item.text
    }

    func setText(_ text: String, of item: Item) {
        // A field reports its text a last time as it goes away.
        guard focus == .row(item.id) else { return }
        edits[item.id] = text == item.text ? nil : text
    }

    /// The cursor moved off a line: save it.
    private func left(_ old: Focus?) {
        switch old {
        case let .row(id):
            step { await $0.save(id) }
        case .insertion:
            guard let line = insertion else { return }
            insertion = nil
            if let text = Self.trimmed(line.text) {
                step { await $0.add(text, after: $0.index(of: line.after), depth: line.depth) }
            }
        case .due:
            closeDue()
        case .ticket:
            closeTicket()
        case let .notes(id):
            step { await $0.saveNotes(id) }
        case .title, .newTask, nil:
            break
        }
    }

    private func save(_ id: UUID) async {
        guard let typed = edits[id], let item = row(id)?.item else { return }
        if let text = Self.trimmed(typed), text != item.text {
            let title = OutlineText.sectionTitle(text)
            let saved = title ?? text
            let command: Command = title != nil && item.kind == .task
                ? .makeSection(item: id, title: saved)
                : .editText(item: id, text: saved)
            if await run(command) {
                await settle { $0.row(id)?.item.text == saved }
            }
        }
        // Unless it's being typed in again.
        if edits[id] == typed, focus != .row(id) {
            edits[id] = nil
        }
    }

    // MARK: - Adding lines

    /// ↵ in "Add a task".
    func submitNewTask(to list: UUID) {
        focus = .newTask
        guard let text = Self.trimmed(newTasks[list] ?? "") else {
            return step { $0.nestLine(by: -1) }
        }
        newTasks[list] = nil
        step { editor in
            await editor.settle { $0.listID == list }
            let depth = editor.fittedNewTaskDepth
            let added = await editor.add(text, after: editor.rows.indices.last, depth: depth)
            if added == nil, editor.newTasks[list]?.isEmpty ?? true {
                // Give the text back rather than lose it.
                editor.newTasks[list] = text
            } else {
                editor.newTaskDepth = OutlineText.sectionTitle(text) == nil ? depth : 1
            }
        }
    }

    /// ↵ in the line between two rows: adds it and stays for the next one.
    func submitInsertion() {
        guard let line = insertion else { return }
        guard let text = Self.trimmed(line.text) else {
            return step { editor in
                if !editor.nestLine(by: -1) {
                    editor.focus = .newTask
                }
            }
        }
        insertion?.text = ""
        step { editor in
            // Read now: an earlier step may have moved the line.
            let line = editor.insertion ?? line
            let added = await editor.add(text, after: editor.index(of: line.after), depth: line.depth)
            if let added, editor.insertion != nil {
                editor.insertion?.after = added
                editor.insertion?.depth = OutlineText.sectionTitle(text) == nil ? line.depth : 1
            }
        }
    }

    /// ↵ in a row: opens a line below it at the same level, or inside it if it's a section.
    func openLine(below id: UUID) {
        let rows = rows
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let row = rows[index]
        let isSection = row.item.kind == .section || OutlineText.sectionTitle(text(of: row.item)) != nil
        if isSection, row.item.isFolded {
            setFolded(false, id)
        }
        let last = isSection ? index : Outline.subtree(at: index, in: rows).upperBound - 1
        let depth = isSection ? min(row.depth + 1, Outline.maxDepth - 1) : row.depth
        if last == rows.count - 1 {
            newTaskDepth = depth
            focus = .newTask
        } else {
            insertion = Insertion(after: rows[last].id, depth: depth)
            focus = .insertion
        }
    }

    /// Adds typed text after the row at `index`; `## ` makes a section. Returns the new line's
    /// id once it's on screen, or nil if it wasn't saved.
    @discardableResult
    private func add(_ text: String, after index: Int?, depth: Int) async -> UUID? {
        guard let listID else { return nil }
        let id = UUID()
        let isAdded: Bool
        if let title = OutlineText.sectionTitle(text) {
            let spot = Outline.spot(after: index, depth: 0, in: rows)
            let section = NewItem(id: id, kind: .section, text: title)
            isAdded = await run(.addSection(section, to: Placement(list: listID, spot)))
        } else {
            let spot = Outline.spot(after: index, depth: depth, in: rows)
            isAdded = await home.add(text, id: id, at: Placement(list: listID, spot))
        }
        guard isAdded else { return nil }
        await settle { $0.row(id) != nil }
        return id
    }

    /// Adds several lines below the cursor, keeping their nesting. False if `text` is one line.
    func paste(_ text: String) -> Bool {
        let lines = OutlineText.lines(in: text)
        guard lines.count > 1, let listID, let spot = pasteSpot(hasSections: lines.contains { $0.kind == .section })
        else { return false }
        let items = NewItem.outline(lines, levels: Outline.maxDepth - spot.depth)
        step { editor in
            let place = Outline.spot(after: spot.index, depth: spot.depth, in: editor.rows)
            let command = Command.stamp(items, to: Placement(list: listID, place))
            await editor.run(command, toast: "Added \(lines.count) lines")
        }
        return true
    }

    private func pasteSpot(hasSections: Bool) -> (index: Int?, depth: Int)? {
        let rows = rows
        var index = rows.indices.last
        var depth = fittedNewTaskDepth
        switch focus {
        case let .row(id):
            guard let row = rows.firstIndex(where: { $0.id == id }) else { return nil }
            let isSection = rows[row].item.kind == .section
            index = isSection ? row : Outline.subtree(at: row, in: rows).upperBound - 1
            depth = isSection ? 1 : rows[row].depth
        case .insertion:
            guard let insertion else { return nil }
            index = self.index(of: insertion.after)
            depth = insertion.depth
        case .newTask:
            break
        case .title, .due, .notes, .ticket, nil:
            return nil
        }
        return (index, hasSections ? 0 : depth)
    }

    // MARK: - One step at a time

    /// Steps run in order, each after the last one's rows are on screen, so fast typing can't
    /// put a line in the wrong place.
    func step(_ work: @escaping @MainActor (OutlineEditor) async -> Void) {
        let previous = lastStep
        lastStep = Task {
            await previous?.value
            await work(self)
        }
    }

    /// Waits for the list on screen to catch up with a change. Never long.
    func settle(until isReady: (OutlineEditor) -> Bool) async {
        let deadline = ContinuousClock.now + .milliseconds(400)
        while !isReady(self), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(4))
        }
    }

    @discardableResult
    func run(_ command: Command, toast: String? = nil, icon: Toast.Icon = .check) async -> Bool {
        do {
            let entry = try await commands.perform(command)
            if let toast {
                toasts.show(toast, undoes: entry?.id, icon: icon)
            }
            return true
        } catch let CommandError.openSubtasks(id, blockers) {
            home.refuse(id, blockers: blockers)
        } catch CommandError.tooDeep {
            NSSound.beep()
            toasts.show("Lists go \(Outline.maxDepth) levels deep at most", icon: .none)
        } catch {
            report(error)
        }
        return false
    }

    func report(_ error: any Error) {
        Self.log.error("Couldn't save: \(error.localizedDescription)")
        NSSound.beep()
        toasts.show("Couldn't save that. Try again.", icon: .none)
    }

    static func trimmed(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func short(_ text: String) -> String {
        // Both ends kept, like truncated text everywhere: "Call the…dentist".
        guard text.count > 32 else { return text }
        return text.prefix(15).trimmingCharacters(in: .whitespaces) + "…" + text.suffix(15)
            .trimmingCharacters(in: .whitespaces)
    }

    private static let log = Logger(subsystem: "studio.ggrainger.margin", category: "outline")
}
