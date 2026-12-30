import AppKit
import MarginDesign
import MarginKit
import MarginStore
import Observation
import OSLog
import SwiftUI

/// What the Lists pages do: open, make, rename and delete lists.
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
    /// Which list `renaming` is for.
    private(set) var renamingID: UUID?
    /// The lines of the list on screen.
    let editor: OutlineEditor
    /// The open ••• menu, of a list or of a line in one.
    let menu = MenuModel()

    @ObservationIgnored private let database: MarginDatabase
    @ObservationIgnored private let commands: CommandLog
    @ObservationIgnored private let toasts: ToastModel
    @ObservationIgnored private let home: HomeModel

    init(database: MarginDatabase, commands: CommandLog, toasts: ToastModel, home: HomeModel) {
        self.database = database
        self.commands = commands
        self.toasts = toasts
        self.home = home
        editor = OutlineEditor(database: database, commands: commands, toasts: toasts, home: home, menu: menu)
    }

    /// The list on screen. Nil until it loads.
    var contents: ListContents? {
        editor.contents
    }

    /// Every list, Today first.
    var index: [ListProgress] {
        home.contents?.lists ?? []
    }

    /// The list whose tasks are the notch dots.
    var trackedID: UUID {
        home.contents?.trackedListID ?? TaskList.todayID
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
            editor.reset()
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
                withAnimation(contents == nil ? nil : ListsMotion.rows) { editor.show(latest) }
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
            toasts.show("List created", undoes: entry?.id, opens: .list(id: draft.id.uuidString))
            return true
        } catch {
            self.draft = draft
            report(error)
            return false
        }
    }

    // MARK: - The ••• menu

    /// Makes a list the notch dots, or goes back to Today if it already is.
    func toggleTracking(_ list: TaskList) {
        let isTracked = trackedID == list.id
        let id = isTracked ? TaskList.todayID : list.id
        Task {
            do {
                try await database.track(id)
                toasts.show("Tracking \(isTracked ? "Today" : list.title)")
            } catch {
                report(error)
            }
        }
    }

    func startRenaming(_ list: TaskList) {
        renamingID = list.id
        renaming = list.title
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

    /// Before Margin quits: saves the line being typed, and a list's name if one is.
    func saveTyping() async {
        await editor.saveTyping()
        if let id = renamingID, let title = OutlineEditor.trimmed(renaming ?? "") {
            renaming = nil
            _ = try? await commands.perform(.renameList(id, title: title))
        }
        if draft != nil {
            _ = await createDraft()
        }
    }

    func delete(_ list: TaskList) {
        perform(.deleteList(list.id), toast: "Deleted \(list.title)")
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
        toasts.show("Couldn't save that. Try again.", icon: .none)
    }

    private static let log = Logger(subsystem: "studio.ggrainger.margin", category: "lists")
}

enum ListsMotion {
    /// Rows arriving, leaving and moving up.
    @MainActor static var rows: Animation? {
        Animation.spring(duration: 0.28, bounce: 0).unlessReduced
    }

    /// How long a checked-off task stays in its place (spec § Lists, L3).
    static let finishTime = 0.6
}
