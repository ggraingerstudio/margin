import AppKit
import MarginKit

/// Moving around the open panel with the arrow keys (docs/decisions/0008).
extension PanelController {
    /// The open menu has the keyboard: ↑ ↓ and ↵, the keys beside its rows, or holding ↵ to delete.
    /// Returns true when handled.
    func handleMenuKey(_ event: NSEvent) -> Bool {
        guard let content = openMenu else { return false }
        if let shortcut = RowShortcut(event), lists.menu.pick(shortcut, in: content) {
            return true
        }
        switch event.keyCode {
        case KeyCode.upArrow, KeyCode.downArrow:
            lists.menu.moveHighlight(by: event.keyCode == KeyCode.upArrow ? -1 : 1, in: content)
            VoiceOver.say(lists.menu.spokenHighlight(in: content) ?? "")
        case KeyCode.leftArrow, KeyCode.rightArrow: lists.menu.close()
        case KeyCode.returnKey, KeyCode.keypadEnter:
            if !event.isARepeat {
                lists.menu.pickHighlighted(in: content)
            }
        default: return false
        }
        return true
    }

    /// Arrows move the selection, ↵ opens it. Text fields keep the keys they need.
    /// Returns true when handled.
    func handleArrowKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let field = panel.firstResponder as? NSTextView
        if field == nil, handleDetailsKey(event, modifiers) || handleShortcut(event) {
            return true
        }
        if field == nil, case let .row(id) = model.keys.selected, case .list = model.router.current,
           lists.editor.handleSelected(id, event.keyCode, modifiers)
        {
            return true
        }
        guard modifiers.isEmpty, let direction = Self.direction(of: event.keyCode) else {
            let isReturn = [KeyCode.returnKey, KeyCode.keypadEnter].contains(event.keyCode)
            guard modifiers.isEmpty, field == nil else { return false }
            if isReturn {
                return model.keys.activate()
            }
            if event.keyCode == KeyCode.space, case let .task(id) = model.keys.selected,
               let item = home.upNext.first(where: { $0.id == id })?.item
            {
                home.complete(item)
                return true
            }
            return false
        }
        if let field {
            guard canLeave(field, going: direction) else { return false }
        }
        if model.keys.move(direction) {
            focusSelection()
            speakSelection()
        } else if direction == .left, field == nil, model.router.canGoBack {
            model.router.back()
        }
        return true
    }

    /// ↵ let go before the menu's delete was full.
    func handleKeyUp(_ event: NSEvent) {
        if [KeyCode.returnKey, KeyCode.keypadEnter].contains(event.keyCode) {
            lists.menu.isHoldingKey = false
        }
    }

    /// Esc while typing in a list: stop typing, but keep the row selected.
    func leaveRow() -> Bool {
        guard case let .row(id) = lists.editor.focus else { return false }
        lists.editor.focus = nil
        model.keys.select(.row(id), byKey: true)
        return true
    }

    /// Esc with details open: out of the field being typed in, then closes them.
    func leaveDetails() -> Bool {
        let editor = lists.editor
        guard case .list = model.router.current, editor.showsDetails, let id = editor.detailsID else { return false }
        if case .notes = editor.focus {
            editor.focus = nil
        } else if editor.ticketDraft != nil {
            editor.closeTicket()
        } else {
            editor.closeDetails()
            model.keys.select(.row(id), byKey: true)
        }
        return true
    }

    /// The page changed. Coming back from a list, the keys carry on from its card.
    func selectAfterMoving(from old: PanelRoute, to new: PanelRoute) {
        let keys = model.keys
        guard keys.usesKeys else { return keys.select(nil) }
        switch (old, new, keys.selected) {
        case let (.list(id), .lists, selected) where selected?.isSection != true:
            keys.select(UUID(uuidString: id).map(KeyTarget.list), byKey: true)
        case let (_, .list, .task(id)):
            // From Home, straight to the same task in its list.
            keys.select(.row(id), byKey: true)
        case (_, _, .section):
            break
        default:
            keys.select(nil, byKey: true)
        }
    }

    // MARK: - Private

    /// → opens a task's details (`RowShortcut`) and goes on to its •••, or into the ticket's chip.
    /// ← comes back the same way and then closes them. ⌘V links a copied ticket.
    private func handleDetailsKey(_ event: NSEvent, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        guard case .list = model.router.current, let selected = model.keys.selected else { return false }
        let editor = lists.editor
        if modifiers == .command, event.charactersIgnoringModifiers == "v" {
            return pasteTicket(on: selected)
        }
        guard modifiers.isEmpty, let direction = Self.direction(of: event.keyCode),
              direction == .left || direction == .right
        else { return false }
        switch (selected, direction) {
        case let (.row(id), .left) where editor.detailsID == id:
            editor.closeDetails()
        case (.detail, .left):
            model.keys.select(editor.detailsID.map(KeyTarget.row), byKey: true)
        case (.detail(.ticket), .right) where editor.detailsID.flatMap(editor.link) != nil:
            model.keys.select(.ticketLink, byKey: true)
        case (.ticketLink, .left):
            model.keys.select(.detail(.ticket), byKey: true)
        case (.detail, .right), (.ticketLink, .right):
            break
        default:
            return false
        }
        return true
    }

    private func pasteTicket(on selected: KeyTarget) -> Bool {
        switch selected {
        case let .row(id): lists.editor.pasteTicket(on: id)
        case .detail, .ticketLink: lists.editor.detailsID.map(lists.editor.pasteTicket) ?? false
        default: false
        }
    }

    /// The task menu's keys, without opening it. On Home, only − does anything.
    private func handleShortcut(_ event: NSEvent) -> Bool {
        guard let shortcut = RowShortcut(event) else { return false }
        if shortcut == .details {
            // Already open, or nothing to open: → moves on to the •••.
            guard case let .row(id) = model.keys.selected, lists.editor.detailsID != id,
                  lists.editor.row(id)?.item.kind == .task
            else { return false }
        }
        switch (model.router.current, model.keys.selected) {
        case let (.list, .row(id)), let (.list, .rowMenu(id)):
            if !event.isARepeat || shortcut.repeats {
                lists.editor.perform(shortcut, on: id)
            }
        case let (.home, .task(id)) where shortcut == .skip:
            if !event.isARepeat, let item = home.upNext.first(where: { $0.id == id })?.item {
                home.skip(item)
            }
        default:
            return false
        }
        return true
    }

    /// The fields you type in take the cursor when they're selected; anything else drops it.
    private func focusSelection() {
        lists.editor.focus = model.keys.selected == .newTask ? .newTask : nil
        if model.keys.selected != .capture, model.keys.selected != .newTask, model.keys.selected != .searchField {
            panel.makeFirstResponder(nil)
        }
    }

    /// Home's field and a list's lines are one line tall, so ↑ and ↓ can leave them. → only does
    /// while there's no text to move through. Names being typed keep every key.
    private func canLeave(_ field: NSTextView, going direction: ArrowNavigation.Direction) -> Bool {
        guard !field.hasMarkedText() else { return false }
        let isVertical = direction == .up || direction == .down
        switch model.router.current {
        case .home:
            return home.newListTitle == nil && (isVertical || (direction == .right && field.string.isEmpty))
        case .search:
            return isVertical
        case .list:
            switch lists.editor.focus {
            case .row, .newTask: return isVertical
            default: return false
            }
        default:
            return false
        }
    }

    private static func direction(of key: UInt16) -> ArrowNavigation.Direction? {
        switch key {
        case KeyCode.upArrow: .up
        case KeyCode.downArrow: .down
        case KeyCode.leftArrow: .left
        case KeyCode.rightArrow: .right
        default: nil
        }
    }
}
