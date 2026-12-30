import AppKit
import MarginDesign
import MarginKit
import MarginStore
import Observation
import OSLog
import SwiftUI

/// Home's live data, and what its rows and capture field do.
@MainActor
@Observable
final class HomeModel {
    /// Nil until the first load.
    private(set) var contents: HomeContents?
    /// The dots' tasks, ranked when `contents` last changed or a task fell due.
    private(set) var upNext: [RankedTask] = []
    /// The dots in the notch and on the rows, which take a moment to follow `upNext`.
    let dots = DotAnimator()
    /// Tasks that can't be checked off yet, here and in lists.
    let refusals = RefusalModel()
    /// What's in the capture field. Kept when the panel closes or Margin quits. Typing `/n` or `/t` and a space
    /// switches what it makes (`lockTypedCommand`).
    var draft = Drafts.capture {
        didSet {
            if draft != oldValue {
                highlightedSuggestion = 0
                Drafts.capture = draft
            }
        }
    }

    /// Whether the field makes a to-do or a note.
    var mode: CaptureMode = .todo
    /// True once `/n` or `/t` picked the mode, which shows it as a tag in the field.
    var isModeLocked = false
    /// True while the capture field has the cursor, which lights up where it's going in the nav.
    var isCapturing = false
    /// The suggestion ↵ or Tab would pick.
    var highlightedSuggestion = 0
    /// The text Esc hid the suggestions for. They come back once it changes.
    var dismissedSuggestionsFor: String?
    /// The list picked for it. Nil for Today.
    var destinationID: UUID?
    /// The name of a new list for it, while that's being typed.
    var newListTitle: String?

    @ObservationIgnored private let database: MarginDatabase
    @ObservationIgnored private let commands: CommandLog
    @ObservationIgnored private let toasts: ToastModel
    @ObservationIgnored private var follower: Task<Void, Never>?
    @ObservationIgnored private var latest: DotState?
    @ObservationIgnored private var preview: Task<Void, Never>?
    @ObservationIgnored private var refresh: Task<Void, Never>?

    init(database: MarginDatabase, commands: CommandLog, toasts: ToastModel) {
        self.database = database
        self.commands = commands
        self.toasts = toasts
        let changes: [(NotificationCenter, Notification.Name)] = [
            (.default, .NSSystemTimeZoneDidChange),
            (.default, .NSSystemClockDidChange),
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
        ]
        for (center, name) in changes {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.follow() }
            }
        }
        follow()
    }

    /// Listens for changes, starting over so "today" is worked out again.
    private func follow() {
        follower?.cancel()
        follower = Task { [weak self, database] in
            do {
                for try await contents in database.home() {
                    self?.update(contents)
                }
            } catch {
                Self.log.error("Home stopped updating: \(error.localizedDescription)")
            }
        }
    }

    private func update(_ contents: HomeContents) {
        let now = Date()
        let state = DotState(
            upNext: contents.upNext,
            done: contents.doneToday,
            now: now,
            calendar: .autoupdatingCurrent
        )
        latest = state
        // Nothing to animate from on the first load.
        if preview != nil {
            // `play` shows the latest when it ends.
        } else if self.contents == nil {
            dots.set(state)
        } else {
            dots.show(state)
        }
        withAnimation(self.contents == nil ? nil : Motion.move.unlessReduced) {
            self.contents = contents
            upNext = state.ranked
        }
        let next = UpNext.nextChange(in: contents.upNext + contents.today, now: now, calendar: .autoupdatingCurrent)
        refresh?.cancel()
        refresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow) + 0.1))
            guard !Task.isCancelled else { return }
            self?.follow()
        }
    }

    var lists: [TaskList] {
        contents?.lists.map(\.list) ?? []
    }

    // MARK: - Actions

    /// ↵ in the capture field: adds a to-do to the picked list, or to the `#list` it names,
    /// or saves a note when the field is making notes.
    func addDraft() {
        if mode == .note {
            return saveDraftAsNote()
        }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        isModeLocked = false
        let list = destination
        Task {
            if await !add(text, to: list), draft.isEmpty {
                // Give the text back rather than lose it.
                draft = text
            }
        }
    }

    /// Adds a task from typed text, with any date, priority or `#list` in it. It goes to `place`,
    /// or the end of `list` (Today when nil), unless it names another list. Says where it went,
    /// except when it's in `place`, where you can see it arrive. False if it couldn't be saved.
    func add(
        _ text: String,
        id: UUID = UUID(),
        at place: Placement? = nil,
        to list: TaskList? = nil
    ) async -> Bool {
        let (capture, named) = read(text)
        let item = NewItem(id: id, text: capture.title, due: capture.due, priority: capture.priority)
        var destination = place ?? Placement(list: list?.id ?? TaskList.todayID)
        if let named, named.id != destination.listID {
            destination = Placement(list: named.id)
        }
        do {
            let entry = try await commands.perform(.add(item, to: destination))
            if destination != place {
                let message = Self.confirmation(list: (named ?? list)?.title ?? "Today", due: capture.due)
                toasts.show(message, undoes: entry?.id, opens: .list(id: destination.listID.uuidString))
            }
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// ⇧↵, or ↵ after `/n`: saves what's typed as a new note, titled with it, and the field goes
    /// back to making to-dos.
    func saveDraftAsNote() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        draft = ""
        mode = .todo
        isModeLocked = false
        Task {
            do {
                let id = UUID()
                let entry = try await commands.perform(.addNote(id: id, title: title, body: ""))
                toasts.show("Saved to Notes", undoes: entry?.id, opens: .note(id: id.uuidString))
            } catch {
                report(error)
                if draft.isEmpty {
                    draft = title
                    lockMode(.note)
                }
            }
        }
    }

    /// What `text` would become, to show while it's being typed.
    func preview(_ text: String) -> CapturePreview {
        let (capture, list) = read(text)
        return CapturePreview(due: capture.due, list: list, priority: capture.priority, chips: capture.chips)
    }

    private func read(_ text: String) -> (capture: CaptureResult, list: TaskList?) {
        let lists = lists
        let capture = CaptureParser.parse(
            text,
            now: Date(),
            calendar: .autoupdatingCurrent,
            locale: .autoupdatingCurrent,
            lists: lists.map(\.title)
        )
        let list = capture.listToken
            .flatMap { ListMatcher.bestMatch(for: $0, in: lists.map(\.title)) }
            .map { lists[$0] }
        return (capture, list)
    }

    /// Makes a list. Returns it once it's among `lists`, or nil if it wasn't saved.
    func addList(_ title: String) async -> TaskList? {
        let id = UUID()
        do {
            let entry = try await commands.perform(.addList(id: id, title: title))
            toasts.show("List created", undoes: entry?.id, opens: .list(id: id.uuidString))
        } catch {
            report(error)
            return nil
        }
        let deadline = ContinuousClock.now + .milliseconds(400)
        while ContinuousClock.now < deadline {
            if let list = lists.first(where: { $0.id == id }) {
                return list
            }
            try? await Task.sleep(for: .milliseconds(4))
        }
        return nil
    }

    func complete(_ item: Item) {
        Task {
            do {
                try await commands.perform(.setState(item: item.id, .done))
            } catch let CommandError.openSubtasks(id, blockers) {
                refuse(id, blockers: blockers)
            } catch {
                report(error)
            }
        }
    }

    /// Crosses a task out without completing it, which takes it off Home.
    func skip(_ item: Item) {
        Task {
            do {
                let entry = try await commands.perform(.setState(item: item.id, .skipped))
                toasts.show("Skipped “\(OutlineEditor.short(item.text))”", undoes: entry?.id, icon: .undo)
            } catch {
                report(error)
            }
        }
    }

    /// Says no to checking off a task with others under it still open.
    func refuse(_ id: UUID, blockers: [UUID]) {
        refusals.refuse(id, blockers: blockers)
        toasts.show(RefusalModel.message(blockers: blockers.count), icon: .none)
    }

    /// Plays motion frames in the notch with made-up tasks, then goes back to the real ones.
    /// Only debug builds offer it.
    func play(_ frames: [DotFrame]) {
        preview?.cancel()
        preview = Task {
            for frame in frames {
                dots.set(frame.steps[0])
                try? await Task.sleep(for: .seconds(1))
                for step in frame.steps.dropFirst() where !Task.isCancelled {
                    dots.show(step)
                    try? await Task.sleep(for: .seconds(frame.steps.count > 2 ? 0.8 : 1.8))
                }
            }
            guard !Task.isCancelled else { return }
            preview = nil
            if let latest {
                dots.set(latest)
            }
        }
    }

    private static func confirmation(list: String, due: DueDate?) -> String {
        let label = due.map {
            DateLabels.due($0, now: Date(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent)
        }
        return ["Added to \(list)", label].compactMap(\.self).joined(separator: " · ")
    }

    private func report(_ error: any Error) {
        Self.log.error("Couldn't save: \(error.localizedDescription)")
        NSSound.beep()
        toasts.show("Couldn't save that. Try again.", icon: .none)
    }

    private static let log = Logger(subsystem: "studio.ggrainger.margin", category: "home")
}
