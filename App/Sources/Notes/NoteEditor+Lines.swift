import AppKit
import MarginKit
import MarginStore

/// The right-click menu on whole lines picked in a note's margin (spec N2): make them
/// to-dos, turn them into another kind of line, check them, indent them, copy or delete
/// them. Each text change is one edit, so ⌘Z takes it back.
extension NoteEditor {
    func lineMenu() -> NSMenu? {
        guard let view = textView as? NoteBodyView, let block = view.lineBlock else { return nil }
        let text = view.string
        let menu = NSMenu()
        menu.autoenablesItems = false
        if let convert = convertItem(for: block, in: text) {
            menu.addItem(convert)
            menu.addItem(.separator())
        }
        menu.addItem(turnIntoItem(for: block, in: text))
        let boxes = NoteLineBlock.boxes(in: block, of: text)
        if boxes.open > 0 {
            menu.addItem(edit("Check", NoteLineBlock.check(block, true, in: text)))
        }
        if boxes.checked > 0 {
            menu.addItem(edit("Uncheck", NoteLineBlock.check(block, false, in: text)))
        }
        for (title, step) in [("Indent", 1), ("Outdent", -1)] {
            if let change = NoteLineBlock.indent(block, by: step, in: text) {
                menu.addItem(edit(title, change))
            }
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Copy") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(NoteLineBlock.copy(block, in: text), forType: .string)
        })
        menu.addItem(ActionMenuItem("Delete") { [weak view] in
            // Linked to-dos go with their lines, and the toast's Undo brings both back.
            view?.insertText("", replacementRange: block)
        })
        return menu
    }

    /// Makes the lines in `block` to-dos in `list`, or in a new list called `name`.
    func convertLines(_ block: NSRange, to list: TaskList?, named name: String) async {
        await saveAndWait()
        guard isSaved, let made = NoteLineBlock.promote(block, in: body, newID: NoteText.newTodoID) else {
            return NSSound.beep()
        }
        let listID = list?.id ?? UUID()
        let lines = made.lines.map {
            NotePromotion(lineID: $0.lineID, item: NewItem(text: $0.todo, state: $0.isChecked ? .done : .open))
        }
        do {
            let entry = try await notes.performUndoable(.promoteLines(
                note: id,
                lines,
                to: Placement(list: listID),
                body: made.text,
                newList: list == nil ? name : nil
            ))
            adopt(body: made.text)
            let count = lines.count == 1 ? "1 to-do" : "\(lines.count) to-dos"
            notes.toasts.show(
                list == nil ? "Made \(name) with \(count)" : "Added \(count) to \(name)",
                undoes: entry?.id,
                opens: .list(id: listID.uuidString)
            )
        } catch {
            NotesModel.log.error("Couldn't convert the lines: \(error.localizedDescription)")
            NSSound.beep()
            notes.toasts.show("Couldn't make the to-dos. Try again.", icon: .none)
        }
    }

    // MARK: - Private

    /// "Convert to list", or "Convert group to list" for more than one line: a new list
    /// named for the heading above, or the note, then the lists there are.
    private func convertItem(for block: NSRange, in text: String) -> NSMenuItem? {
        let count = NoteLineBlock.promotable(block, in: text)
        guard count > 0 else { return nil }
        let item = NSMenuItem(
            title: count > 1 ? "Convert group to list" : "Convert to list",
            action: nil,
            keyEquivalent: ""
        )
        let choices = NSMenu()
        let name = NoteLineBlock.heading(above: block.location, in: text) ?? (title.isEmpty ? "New list" : title)
        choices.addItem(ActionMenuItem("New list “\(name)”") { [weak self] in
            Task { await self?.convertLines(block, to: nil, named: name) }
        })
        let lists = notes.lists()
        if !lists.isEmpty {
            choices.addItem(.separator())
        }
        for list in lists {
            choices.addItem(ActionMenuItem(list.displayTitle) { [weak self] in
                Task { await self?.convertLines(block, to: list, named: list.displayTitle) }
            })
        }
        item.submenu = choices
        return item
    }

    private func turnIntoItem(for block: NSRange, in text: String) -> NSMenuItem {
        let item = NSMenuItem(title: "Turn into", action: nil, keyEquivalent: "")
        let kinds = NSMenu()
        kinds.autoenablesItems = false
        let targets: [(String, NoteLineBlock.Target)] = [
            ("Heading", .heading), ("Bullet", .bullet), ("Checkbox", .checkbox), ("Plain text", .plain),
        ]
        for (title, target) in targets {
            kinds.addItem(edit(title, NoteLineBlock.turn(block, into: target, in: text)))
        }
        item.submenu = kinds
        return item
    }

    /// An item that makes `change` to the text, keeping the changed lines picked. Greyed out
    /// when it would change nothing.
    private func edit(_ title: String, _ change: NoteLists.Edit?) -> NSMenuItem {
        let item = ActionMenuItem(title) { [weak self] in
            guard let change, let view = self?.textView else { return }
            view.insertText(change.replacement, replacementRange: change.range)
            view.setSelectedRange(NSRange(
                location: change.range.location,
                length: (change.replacement as NSString).length
            ))
        }
        item.isEnabled = change != nil
        return item
    }
}

/// A menu item that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(runAction), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder _: NSCoder) {
        fatalError("Not made from a nib")
    }

    @objc private func runAction() {
        run()
    }
}
