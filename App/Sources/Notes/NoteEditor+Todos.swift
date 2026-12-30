import AppKit
import MarginKit
import MarginStore

/// Making a note's lines into to-dos (spec N2, Figma N2.1–N2.3).
extension NoteEditor {
    /// ⌘↵: a to-do line is checked or unchecked; any other line goes to Today.
    /// ⌘⇧↵ asks which list first. False when there's no line to act on.
    func commandReturn(choosingList: Bool) -> Bool {
        guard let view = textView else { return false }
        let caret = view.selectedRange().location
        let isTodo = NoteText.todoLines(in: body).contains { NSLocationInRange(caret, lineSpan($0.line)) }
        if isTodo, !choosingList, let isChecked = NoteText.checkbox(at: caret, in: body) {
            setChecked(!isChecked, lineAt: caret)
            return true
        }
        guard NoteText.promote(lineAt: caret, in: body, id: "aaaaaa") != nil else {
            NSSound.beep()
            return true
        }
        if choosingList {
            let lists = notes.lists()
            guard !lists.isEmpty else { return false }
            let rect = (view as? NoteBodyView)?.caretRect(at: caret) ?? .zero
            listPicker = ListPicker(line: caret, lists: lists, caret: rect)
        } else {
            Task { await promoteLine(at: caret, to: TaskList.todayID, named: "Today") }
        }
        return true
    }

    /// ↵ in the list picker.
    func pickList(at index: Int? = nil) {
        guard let picker = listPicker else { return }
        let index = index ?? picker.highlighted
        listPicker = nil
        guard picker.lists.indices.contains(index) else { return }
        let list = picker.lists[index]
        if let moving = picker.moving {
            Task { await move(moving, to: list) }
        } else {
            Task { await promoteLine(at: picker.line, to: list.id, named: list.displayTitle) }
        }
    }

    /// A click on a to-do line's "→ Today": the list picker, on the list it's in now.
    func chooseList(forTodo lineID: String, at rect: CGRect) {
        guard let todo = todos[lineID], let view = textView else { return }
        var lists = notes.lists()
        guard !lists.isEmpty else { return }
        // Its own list first, marked "Active list"; the others under it.
        if let active = lists.firstIndex(where: { $0.id == todo.listID }) {
            lists.insert(lists.remove(at: active), at: 0)
        }
        listPicker = ListPicker(
            line: view.selectedRange().location,
            lists: lists,
            caret: rect,
            moving: todo.itemID
        )
    }

    /// Moves a to-do made from a line to the end of another list. The line stays as it is.
    private func move(_ item: UUID, to list: TaskList) async {
        guard todos.values.first(where: { $0.itemID == item })?.listID != list.id else { return }
        do {
            let entry = try await notes.performUndoable(.move(item: item, to: Placement(list: list.id)))
            notes.toasts.show(
                "Moved to \(list.displayTitle)",
                undoes: entry?.id,
                opens: .list(id: list.id.uuidString)
            )
        } catch {
            NotesModel.log.error("Couldn't move the to-do: \(error.localizedDescription)")
            NSSound.beep()
            notes.toasts.show("Couldn't move it. Try again.", icon: .none)
        }
    }

    func moveListHighlight(by step: Int) {
        guard var picker = listPicker else { return }
        picker.highlighted = min(max(picker.highlighted + step, 0), picker.lists.count - 1)
        listPicker = picker
        VoiceOver.say(picker.lists.map(\.displayTitle), at: picker.highlighted)
    }

    /// Checks or unchecks the checkbox on the line at `location`, as typing would, so ⌘Z in
    /// the text takes it back. Saving it checks the line's to-do too.
    func setChecked(_ isChecked: Bool, lineAt location: Int) {
        (textView as? NoteBodyView)?.setCheckbox(isChecked, lineAt: location)
    }

    /// Saves the note, then makes the line a to-do in `listID`, marking the line in the same
    /// step so one undo takes back both.
    private func promoteLine(at location: Int, to listID: UUID, named listName: String) async {
        await saveAndWait()
        let lineID = NoteText.newTodoID()
        guard isSaved, let promoted = NoteText.promote(lineAt: location, in: body, id: lineID) else {
            return NSSound.beep()
        }
        do {
            let entry = try await notes.performUndoable(.promote(
                line: Item.NoteLine(noteID: id, lineID: lineID),
                NewItem(text: promoted.todo),
                to: Placement(list: listID),
                body: promoted.text
            ))
            adopt(body: promoted.text)
            notes.toasts.show(
                "Added to \(listName)",
                undoes: entry?.id,
                opens: .list(id: listID.uuidString)
            )
        } catch {
            NotesModel.log.error("Couldn't make the to-do: \(error.localizedDescription)")
            NSSound.beep()
            notes.toasts.show("Couldn't make the to-do. Try again.", icon: .none)
        }
    }

    /// A line's range with the caret allowed at its end.
    private func lineSpan(_ line: NSRange) -> NSRange {
        NSRange(location: line.location, length: line.length + 1)
    }
}
