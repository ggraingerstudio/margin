import AppKit
import MarginKit

extension OutlineEditor {
    /// Keys that mean something in an outline. The rest go to the text field.
    /// Returns true when handled.
    func handle(_ event: NSEvent, in field: NSTextView?) -> Bool {
        guard let focus, focus != .title, let field, !field.hasMarkedText() else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch focus {
        case .due: return handleDueKey(event.keyCode, modifiers)
        case .notes: return handleNotesKey(event.keyCode, modifiers, in: field)
        case .ticket: return false
        default: return handleLineKey(event, modifiers, in: field)
        }
    }

    /// Keys in a row, or in a line being added.
    private func handleLineKey(_ event: NSEvent, _ modifiers: NSEvent.ModifierFlags, in field: NSTextView) -> Bool {
        if focus == .newTask, handleTemplateKey(event.keyCode, modifiers) {
            return true
        }
        switch (event.keyCode, modifiers) {
        case (KeyCode.tab, []), (KeyCode.tab, .shift):
            nestFocused(out: modifiers == .shift)
            return true
        case (KeyCode.upArrow, []), (KeyCode.downArrow, []):
            return moveCursor(by: event.keyCode == KeyCode.upArrow ? -1 : 1)
        case (KeyCode.delete, []) where field.string.isEmpty:
            return deleteBackward()
        default:
            break
        }
        if ShortcutStore.shared.matches(.fold, event) {
            foldFocused()
            return true
        }
        if modifiers == .command, handleCommand(event.charactersIgnoringModifiers) {
            return true
        }
        if case let .row(id) = focus, let item = row(id)?.item {
            return handleRowKey(event.keyCode, modifiers, item)
        }
        return false
    }

    /// ↑ and ↓ pick a suggestion.
    private func handleDueKey(_ key: UInt16, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        guard modifiers.isEmpty, [KeyCode.upArrow, KeyCode.downArrow].contains(key) else { return false }
        moveDueSelection(by: key == KeyCode.upArrow ? -1 : 1)
        return true
    }

    /// ↵ starts a new line in notes. ⌘↵ and Tab are done with them.
    private func handleNotesKey(_ key: UInt16, _ modifiers: NSEvent.ModifierFlags, in field: NSTextView) -> Bool {
        let isReturn = key == KeyCode.returnKey || key == KeyCode.keypadEnter
        if isReturn, modifiers.isEmpty || modifiers == .shift {
            field.insertNewlineIgnoringFieldEditor(nil)
        } else if (isReturn && modifiers == .command) || (key == KeyCode.tab && modifiers.isEmpty) {
            focus = nil
        } else {
            return false
        }
        return true
    }

    /// ⇧↑ ⇧↓ (or ⌥↑ ⌥↓) move the row, ⌘↵ checks it off, ⌘⌫ skips it, ⌘↓ shows its details.
    private func handleRowKey(_ key: UInt16, _ modifiers: NSEvent.ModifierFlags, _ item: Item) -> Bool {
        switch (key, modifiers) {
        case (KeyCode.upArrow, .shift), (KeyCode.downArrow, .shift),
             (KeyCode.upArrow, .option), (KeyCode.downArrow, .option):
            shift(item.id, down: key == KeyCode.downArrow)
        case (KeyCode.returnKey, .command), (KeyCode.keypadEnter, .command):
            toggle(item)
        case (KeyCode.delete, .command):
            skip(item)
        case (KeyCode.downArrow, .command) where item.kind == .task:
            toggleDetails(item.id)
        default:
            return false
        }
        return true
    }

    private func handleCommand(_ key: String?) -> Bool {
        switch key {
        case "v":
            if case let .row(id) = focus, pasteTicket(on: id) {
                return true
            }
            return NSPasteboard.general.string(forType: .string).map(paste) ?? false
        default:
            return false
        }
    }

    /// Keys on a selected row that isn't being typed in: the same as while typing, plus Space to
    /// check it off (or fold a section). ↵ edits it, and `RowShortcut` has the menu's keys.
    /// Returns true when handled.
    func handleSelected(_ id: UUID, _ key: UInt16, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        guard let item = row(id)?.item else { return false }
        switch (key, modifiers) {
        case (KeyCode.space, []):
            if item.kind == .section {
                setFolded(!item.isFolded, id)
            } else {
                toggle(item)
            }
        default:
            return handleRowKey(key, modifiers, item)
        }
        return true
    }

    /// ↑ and ↓, through every line you can type in. False past the first one.
    @discardableResult
    func moveCursor(by step: Int) -> Bool {
        var stops: [Focus] = []
        for row in rows {
            stops.append(.row(row.id))
            if insertion?.after == row.id {
                stops.append(.insertion)
            }
        }
        stops.append(.newTask)
        guard let focus, let index = stops.firstIndex(of: focus), index + step >= 0 else { return false }
        if stops.indices.contains(index + step) {
            self.focus = stops[index + step]
        }
        return true
    }

    private func nestFocused(out: Bool) {
        if case let .row(id) = focus {
            if out {
                unnest(id)
            } else {
                nest(id)
            }
        } else {
            step { editor in
                if !editor.nestLine(by: out ? -1 : 1) {
                    NSSound.beep()
                }
            }
        }
    }

    /// Moves the line being added in or out a level. False if it can't go further.
    @discardableResult
    func nestLine(by step: Int) -> Bool {
        let rows = rows
        if focus == .insertion, let line = insertion, let index = index(of: line.after) {
            let depth = line.depth + step
            guard Outline.depths(after: index, in: rows).contains(depth) else { return false }
            insertion?.depth = depth
            return true
        }
        let depth = fittedNewTaskDepth + step
        guard focus == .newTask, Outline.depths(after: rows.indices.last, in: rows).contains(depth) else {
            return false
        }
        newTaskDepth = depth
        return true
    }

    /// ⌫ with nothing left to delete: takes the line away and moves up. A nested new line moves
    /// out first.
    private func deleteBackward() -> Bool {
        switch focus {
        case let .row(id):
            deleteEmptied(id)
        case .insertion:
            step { editor in
                if !editor.nestLine(by: -1), let line = editor.insertion {
                    editor.focus = .row(line.after)
                }
            }
        case .newTask:
            step { editor in
                if !editor.nestLine(by: -1), let last = editor.rows.last {
                    editor.focus = .row(last.id)
                }
            }
        case .title, .due, .notes, .ticket, nil:
            return false
        }
        return true
    }

    /// ⌘. folds or unfolds the section the cursor is in.
    private func foldFocused() {
        let rows = rows
        var index = rows.indices.last
        if case let .row(id) = focus {
            index = self.index(of: id)
        } else if focus == .insertion, let line = insertion {
            index = self.index(of: line.after)
        }
        guard let index else { return NSSound.beep() }
        var depth = rows[index].depth
        for row in rows[...index].reversed() where row.id == rows[index].id || row.depth < depth {
            depth = row.depth
            if row.item.kind == .section {
                return setFolded(!row.item.isFolded, row.id)
            }
        }
        NSSound.beep()
    }
}
