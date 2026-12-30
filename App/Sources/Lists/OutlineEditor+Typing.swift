import Foundation
import MarginKit
import MarginStore
import OSLog

/// Saving what's typed in a line or a task's notes: a little at a time while it's typed
/// (`Autosave`), and for good when the cursor leaves. One ⌘Z takes back the whole edit.
extension OutlineEditor {
    /// A line or notes being typed in.
    struct Typing {
        /// As it was before.
        let item: Item
        let original: String
        /// What the database has now.
        var saved: String
        /// The undo step the edit is in, once some of it is saved.
        var undo: CommandLog.Entry.ID?
    }

    func text(of item: Item) -> String {
        edits[item.id] ?? item.text
    }

    func setText(_ text: String, of item: Item) {
        let field = Focus.row(item.id)
        // A field reports its text a last time as it goes away.
        guard focus == field, begin(field, item, from: item.text, to: text) else { return }
        edits[item.id] = text
        autosave.typed { [weak self] in self?.step { await $0.saveSoFar(field) } }
    }

    func notes(of item: Item) -> String {
        noteEdits[item.id] ?? item.notes
    }

    func setNotes(_ text: String, of item: Item) {
        let field = Focus.notes(item.id)
        guard focus == field, begin(field, item, from: item.notes, to: text) else { return }
        noteEdits[item.id] = text
        autosave.typed { [weak self] in self?.step { await $0.saveSoFar(field) } }
    }

    /// Notes what a field said before its first change. False if nothing has changed yet.
    private func begin(_ field: Focus, _ item: Item, from original: String, to text: String) -> Bool {
        if typing[field] == nil {
            guard text != original else { return false }
            typing[field] = Typing(item: item, original: original, saved: original)
        }
        return true
    }

    /// The cursor moved off a line: save it.
    func left(_ old: Focus?) {
        switch old {
        case let .row(id):
            autosave.cancel()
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
            autosave.cancel()
            step { await $0.saveNotes(id) }
        case .title, .newTask, nil:
            break
        }
    }

    /// Before Margin quits: saves the line being typed as if the cursor had left it, and waits
    /// for that and anything still on its way.
    func saveTyping() async {
        focus = nil
        await lastStep?.value
    }

    /// Keeps lines that aren't added yet for the next launch.
    func keepDrafts() {
        var drafts = newTasks
        if let insertion, let listID, drafts[listID]?.isEmpty ?? true {
            drafts[listID] = insertion.text
        }
        Drafts.newTasks = drafts
    }

    // MARK: - Private

    /// Deleted from the list on screen, so there's nothing to save into.
    private func isGone(_ item: Item) -> Bool {
        listID == item.listID && row(item.id) == nil
    }

    /// Saves a line that's still being typed. Not an empty one, nor one that will become a
    /// section: those wait until the cursor leaves.
    private func saveSoFar(_ field: Focus) async {
        guard focus == field, var current = typing[field] else { return }
        let text: String
        let command: Command
        switch field {
        case let .row(id):
            guard let line = Self.trimmed(edits[id] ?? ""), OutlineText.sectionTitle(line) == nil else { return }
            text = line
            command = .editText(item: id, text: line)
        case let .notes(id):
            text = (noteEdits[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            command = .setNotes(item: id, text)
        default:
            return
        }
        guard text != current.saved else { return }
        do {
            current.undo = try await commands.perform(command, extending: current.undo)?.id
            current.saved = text
            if typing[field] != nil {
                typing[field] = current
            }
        } catch {
            // Leaving the line tries again, and says so if it can't.
            Self.log.error("Couldn't save while typing: \(error.localizedDescription)")
        }
    }

    private func save(_ id: UUID) async {
        let field = Focus.row(id)
        guard let typed = edits[id], let line = typing[field] else { return }
        guard !isGone(line.item) else {
            edits[id] = nil
            typing[field] = nil
            return
        }
        // Left empty, it goes back to what it said.
        let text = Self.trimmed(typed) ?? line.original
        if text != line.saved {
            let title = OutlineText.sectionTitle(text)
            let saved = title ?? text
            let command: Command = title != nil && line.item.kind == .task
                ? .makeSection(item: id, title: saved)
                : .editText(item: id, text: saved)
            if await run(command, extending: line.undo) {
                typing[field]?.saved = saved
            }
        }
        if let saved = typing[field]?.saved {
            await settle { $0.row(id).map { $0.item.text == saved } ?? true }
        }
        // Unless it's being typed in again.
        if edits[id] == typed, focus != field {
            edits[id] = nil
            typing[field] = nil
        }
    }

    private func saveNotes(_ id: UUID) async {
        let field = Focus.notes(id)
        guard let typed = noteEdits[id], let current = typing[field] else { return }
        guard !isGone(current.item) else {
            noteEdits[id] = nil
            typing[field] = nil
            return
        }
        let notes = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if notes != current.saved, await run(.setNotes(item: id, notes), extending: current.undo) {
            typing[field]?.saved = notes
        }
        if let saved = typing[field]?.saved {
            await settle { $0.row(id).map { $0.item.notes == saved } ?? true }
        }
        if noteEdits[id] == typed, focus != field {
            noteEdits[id] = nil
            typing[field] = nil
        }
    }
}
