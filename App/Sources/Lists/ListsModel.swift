import AppKit
import MarginKit
import MarginStore
import Observation
import OSLog
import SwiftUI

/// What the Lists pages do: open, make, rename and delete lists, and check off their tasks.
@MainActor
@Observable
final class ListsModel {
    /// A list being named. It isn't saved until it has a title, and is kept if you leave.
    struct Draft: Equatable {
        let id: UUID
        var title = ""
        /// Saved, but its page hasn't loaded yet. The draft stays up until then so typing
        /// carries on without a flash.
        var isSaved = false
    }

    private(set) var draft: Draft?
    /// The new title while a list is being renamed.
    var renaming: String?
    /// What's typed in each list's "Add a task" field. Kept when you leave.
    var newTasks: [UUID: String] = [:]
    /// The list on screen. Nil until it loads.
    private(set) var contents: ListContents?

    @ObservationIgnored private let database: MarginDatabase
    @ObservationIgnored private let commands: CommandLog
    @ObservationIgnored private let toasts: ToastModel
    @ObservationIgnored private let home: HomeModel

    init(database: MarginDatabase, commands: CommandLog, toasts: ToastModel, home: HomeModel) {
        self.database = database
        self.commands = commands
        self.toasts = toasts
        self.home = home
    }

    /// Every list, Today first.
    var index: [ListProgress] {
        home.contents?.lists ?? []
    }

    var draftTitle: String {
        get { draft?.title ?? "" }
        set { draft?.title = newValue }
    }

    var hasDraftTitle: Bool {
        !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Follows a list until the caller's task is canceled. Returns when the list is gone.
    func follow(_ id: UUID) async {
        if contents?.list.id != id {
            contents = nil
        }
        renaming = nil
        do {
            for try await latest in database.contents(ofList: id) {
                if latest == nil, draft?.id == id {
                    continue
                }
                if latest != nil, draft?.id == id {
                    draft = nil
                }
                withAnimation(contents == nil ? nil : ListsMotion.rows) { contents = latest }
                if latest == nil {
                    return
                }
            }
        } catch {
            Self.log.error("List stopped updating: \(error.localizedDescription)")
        }
    }

    /// The id for a new list's page. Goes back to an unfinished one if there is one.
    func startDraft() -> UUID {
        if let draft, !draft.isSaved {
            return draft.id
        }
        let new = Draft(id: UUID())
        draft = new
        return new.id
    }

    /// ↵ in a new list's title. False if there's no title yet.
    func createDraft() async -> Bool {
        guard let draft, !draft.isSaved else { return true }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        self.draft?.isSaved = true
        do {
            let entry = try await commands.perform(.addList(id: draft.id, title: title))
            toasts.show("List created", undoes: entry?.id)
            return true
        } catch {
            self.draft = draft
            report(error)
            return false
        }
    }

    /// Typing in the title. Ignored once renaming ends: the field reports its text a last time
    /// as it goes away.
    func setNewTitle(_ title: String) {
        if renaming != nil {
            renaming = title
        }
    }

    func finishRenaming(_ list: TaskList) {
        guard let title = renaming?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        renaming = nil
        guard !title.isEmpty, title != list.title else { return }
        perform(.renameList(list.id, title: title))
    }

    func delete(_ list: TaskList) {
        perform(.deleteList(list.id), toast: "Deleted \(list.title)")
    }

    /// ↵ in "Add a task". Creates the list first if it's still being named.
    func addTask(to id: UUID) async {
        let text = (newTasks[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if draft?.id == id {
            guard await createDraft() else { return }
        }
        newTasks[id] = nil
        home.add(text, toList: id) { [weak self] in
            if self?.newTasks[id]?.isEmpty ?? true {
                self?.newTasks[id] = text
            }
        }
    }

    /// Checks a task off, or reopens one that's done or skipped.
    func toggle(_ item: Item) {
        perform(.setState(item: item.id, item.state == .open ? .done : .open))
    }

    private func perform(_ command: Command, toast: String? = nil) {
        Task {
            do {
                let entry = try await commands.perform(command)
                if let toast {
                    toasts.show(toast, undoes: entry?.id)
                }
            } catch {
                report(error)
            }
        }
    }

    private func report(_ error: any Error) {
        Self.log.error("Couldn't save: \(error.localizedDescription)")
        NSSound.beep()
        toasts.show("Couldn't save that. Try again.", isError: true)
    }

    private static let log = Logger(subsystem: "studio.ggrainger.margin", category: "lists")
}

enum ListsMotion {
    /// Rows arriving, leaving and moving up.
    static let rows = Animation.spring(duration: 0.28, bounce: 0)
}
