import AppKit
import MarginKit
import MarginStore

/// Folders for notes (spec N12).
extension NotesModel {
    static let collapsedFoldersKey = "collapsedNoteFolders"

    static func savedCollapsedFolders() -> Set<UUID> {
        let saved = UserDefaults.standard.stringArray(forKey: collapsedFoldersKey) ?? []
        return Set(saved.compactMap(UUID.init(uuidString:)))
    }

    var folders: [FolderContents] {
        index?.folders ?? []
    }

    /// A folder's •••: rename it, date its new notes, or delete it. Nil if `id` isn't a folder.
    func folderMenu(for id: UUID) -> MenuContent? {
        guard let folder = folders.first(where: { $0.id == id })?.folder else { return nil }
        return MenuContent(
            name: folder.title,
            groups: [[
                .init(title: "Rename") { self.renamingFolder = folder.id },
                .init(title: "Date new notes", mark: folder.datesNotes ? .check : nil) { self.toggleDates(folder) },
            ]],
            deletion: .init(name: folder.title) { self.delete(folder) }
        )
    }

    /// Makes a folder and starts typing its name.
    func addFolder() {
        let id = UUID()
        Task {
            guard await run(.addFolder(id: id, title: "New folder")) else { return }
            collapsedFolders.remove(id)
            renamingFolder = id
        }
    }

    func rename(_ folder: NoteFolder, to title: String) {
        renamingFolder = nil
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title != folder.title else { return }
        Task { await run(.editFolder(folder.id, title: title, datesNotes: folder.datesNotes)) }
    }

    func toggleDates(_ folder: NoteFolder) {
        Task { await run(.editFolder(folder.id, title: folder.title, datesNotes: !folder.datesNotes)) }
    }

    /// Its notes stay, out of any folder; the toast's Undo puts them back.
    func delete(_ folder: NoteFolder) {
        Task { await run(.deleteFolder(folder.id), toast: "Deleted \(folder.title)") }
    }

    func move(_ note: UUID, to folder: UUID?) {
        guard all.first(where: { $0.id == note })?.folderID != folder else { return }
        let name = folder.flatMap { id in folders.first { $0.id == id }?.folder.title }
        Task { await run(
            .moveNote(note, toFolder: folder),
            toast: name.map { "Moved to \($0)" } ?? "Moved out of the folder"
        ) }
    }

    func toggleCollapsed(_ folder: UUID) {
        if collapsedFolders.contains(folder) {
            collapsedFolders.remove(folder)
        } else {
            collapsedFolders.insert(folder)
        }
    }

    @discardableResult
    private func run(_ command: Command, toast: String? = nil) async -> Bool {
        do {
            let entry = try await performUndoable(command)
            if let toast {
                toasts.show(toast, undoes: entry?.id)
            }
            return true
        } catch {
            Self.log.error("Couldn't change the folder: \(error.localizedDescription)")
            NSSound.beep()
            toasts.show("Couldn't save that. Try again.", icon: .none)
            return false
        }
    }
}
