import AppKit
import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// A note's body: a TextKit 2 text view that styles its Markdown as you type (spec § Notes).
/// The text stays plain Markdown; only how it looks changes.
struct NoteTextView: NSViewRepresentable {
    let editor: NoteEditor
    /// Titles of the other notes, for `[[`.
    let titles: () -> [String]
    let onOpenLink: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NoteBodyView {
        let view = NoteBodyView(usingTextLayoutManager: true)
        view.delegate = context.coordinator
        view.textStorage?.delegate = context.coordinator
        view.textContentStorage?.delegate = context.coordinator
        view.drawsBackground = false
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.insertionPointColor = NSColor(Color.Margin.accentHighlighter)
        view.selectedTextAttributes = [.backgroundColor: NSColor(Color.Margin.stateHover)]
        view.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        view.typingAttributes = NoteStyle.body
        view.string = editor.body
        editor.textView = view
        view.onShortcut = { [weak editor] shortcut in
            switch shortcut {
            case .checkbox: editor?.toggle(.checkbox)
            case .link: editor?.startLink()
            }
        }
        view.onTodoTagClick = { [weak editor] lineID, rect in editor?.chooseList(forTodo: lineID, at: rect) }
        return view
    }

    func updateNSView(_ view: NoteBodyView, context: Context) {
        context.coordinator.parent = self
        // Text set from outside, such as the note loading or a to-do checked in a list.
        if view.string != editor.body, !view.hasMarkedText() {
            view.show(editor.body)
        }
        if view.todos != editor.todos {
            view.todos = editor.todos
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate, NSTextContentStorageDelegate {
        var parent: NoteTextView

        init(_ parent: NoteTextView) {
            self.parent = parent
        }

        // MARK: Typing

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NoteBodyView else { return }
            parent.editor.body = view.string
            parent.editor.wasTypedIn = true
            parent.editor.listPicker = nil
            view.invalidateIntrinsicContentSize()
            updateLinkPicker(in: view)
            parent.editor.updateCaretLine()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NoteBodyView else { return }
            view.highlightCaretLine()
            view.wrapCaretTodo()
            updateLinkPicker(in: view)
            parent.editor.updateCaretLine()
            if let picker = parent.editor.listPicker,
               view.selectedRange() != NSRange(location: picker.line, length: 0)
            {
                parent.editor.listPicker = nil
            }
        }

        func textView(
            _ view: NSTextView,
            willChangeSelectionFromCharacterRange old: NSRange,
            toCharacterRange new: NSRange
        ) -> NSRange {
            NoteBodyView.caretOutsideTodoIDs(from: old, to: new, in: view.string)
        }

        func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?) -> Bool {
            guard NoteBodyView.editKeepsTodoIDs(range, in: view.string) else { return false }
            // "[] " at the start of a line makes it a checkbox, without typing "- [ ] ".
            if text == " ", range.length == 0 {
                let string = view.string as NSString
                let line = string.lineRange(for: NSRange(location: range.location, length: 0))
                let typed = string.substring(with: NSRange(
                    location: line.location,
                    length: range.location - line.location
                ))
                let indent = typed.prefix { $0 == " " }.count
                if typed.dropFirst(indent) == "[]" {
                    let marker = NSRange(location: line.location + indent, length: 2)
                    DispatchQueue.main.async { view.insertText("- [ ] ", replacementRange: marker) }
                    return false
                }
            }
            return true
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            if parent.editor.linkPicker != nil, handlePicker(selector, in: view) {
                return true
            }
            if parent.editor.listPicker != nil, handleListPicker(selector) {
                return true
            }
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                return continueList(in: view)
            case #selector(NSResponder.insertTab(_:)):
                return indentItem(in: view, by: 1)
            case #selector(NSResponder.insertBacktab(_:)):
                // ⇧Tab outside a list does nothing, rather than leave the text.
                _ = indentItem(in: view, by: -1)
                return true
            case #selector(NSResponder.deleteBackward(_:)):
                return stepOutOfItem(in: view)
            default:
                return false
            }
        }

        func textView(_: NSTextView, clickedOnLink link: Any, at _: Int) -> Bool {
            guard let title = link as? String else { return false }
            parent.onOpenLink(title)
            return true
        }

        // MARK: Styling

        nonisolated func textStorage(
            _ storage: NSTextStorage,
            didProcessEditing actions: NSTextStorageEditActions,
            range edited: NSRange,
            changeInLength _: Int
        ) {
            guard actions.contains(.editedCharacters) else { return }
            NoteStyle.apply(to: storage, in: (storage.string as NSString).paragraphRange(for: edited))
        }

        /// Shows headings in capitals and `-` as a bullet, without changing the text.
        nonisolated func textContentStorage(
            _ storage: NSTextContentStorage,
            textParagraphWith range: NSRange
        ) -> NSTextParagraph? {
            guard let text = storage.textStorage?.attributedSubstring(from: range),
                  let shown = NoteStyle.displayed(text)
            else { return nil }
            return NSTextParagraph(attributedString: shown)
        }

        // MARK: Lists

        /// ↵ on a bullet or checkbox line starts another; on an empty one, ends the list.
        private func continueList(in view: NSTextView) -> Bool {
            let text = view.string as NSString
            var caret = view.selectedRange()
            guard caret.length == 0 else { return false }
            let line = text.lineRange(for: NSRange(location: caret.location, length: 0))
            // At the end of a to-do line the caret sits before its hidden id: the new line goes
            // after the id, so the id stays on its line.
            if let todo = NoteText.todoLines(in: view.string).first(where: { $0.marker.location == caret.location }) {
                caret = NSRange(location: NSMaxRange(todo.marker), length: 0)
            }
            let content = text.substring(with: line).trimmingCharacters(in: .newlines)
            guard let marker = NoteStyle.listMarker(of: content) else { return false }
            if content == marker.trimmingCharacters(in: .whitespaces) || content == marker {
                // An empty nested item steps out a level; at the top, it ends the list.
                if indentItem(in: view, by: -1) {
                    return true
                }
                let markerRange = NSRange(location: line.location, length: (content as NSString).length)
                view.insertText("", replacementRange: markerRange)
                return true
            }
            view.insertText("\n" + marker, replacementRange: caret)
            return true
        }

        /// Tab or ⇧Tab on a list item: it moves a level with the items under it (spec N5).
        /// False when the caret isn't on a list item.
        private func indentItem(in view: NSTextView, by step: Int) -> Bool {
            let caret = view.selectedRange()
            guard NoteLists.item(at: caret.location, in: view.string) != nil else { return false }
            guard let edit = NoteLists.indent(at: caret.location, in: view.string, by: step) else {
                // Already as far as it goes: stay in the list rather than type a tab.
                return true
            }
            view.insertText(edit.replacement, replacementRange: edit.range)
            let location = max(edit.range.location, caret.location + edit.caretShift)
            view.setSelectedRange(NSRange(location: location, length: caret.length))
            return true
        }

        /// ⌫ just after an item's bullet steps it out a level, and at the top level turns it
        /// back into a plain line.
        private func stepOutOfItem(in view: NSTextView) -> Bool {
            let caret = view.selectedRange()
            guard caret.length == 0,
                  let item = NoteLists.item(at: caret.location, in: view.string),
                  caret.location == item.contentStart
            else { return false }
            if item.level > 0 {
                return indentItem(in: view, by: -1)
            }
            view.insertText("", replacementRange: item.marker)
            return true
        }

        // MARK: Links

        private func updateLinkPicker(in view: NoteBodyView) {
            let editor = parent.editor
            let caret = view.selectedRange()
            guard caret.length == 0, view.window?.firstResponder === view,
                  let open = NoteText.openLink(in: view.string, caret: caret.location)
            else {
                editor.linkPicker = nil
                return
            }
            let query = open.query.lowercased()
            let others = parent.titles().filter { !$0.isEmpty && $0 != editor.title }
            let matches = Array(others.filter { query.isEmpty || $0.lowercased().contains(query) }.prefix(5))
            let caretRect = view.caretRect(at: caret.location)
            let highlighted = editor.linkPicker?.query == open.query ? editor.linkPicker?.highlighted ?? 0 : 0
            editor.linkPicker = LinkPicker(
                start: open.start,
                query: open.query,
                matches: matches,
                highlighted: min(highlighted, max(0, matches.count - 1)),
                caret: caretRect
            )
        }

        private func handleListPicker(_ selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)):
                parent.editor.moveListHighlight(by: 1)
            case #selector(NSResponder.moveUp(_:)):
                parent.editor.moveListHighlight(by: -1)
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
                parent.editor.pickList()
            default:
                return false
            }
            return true
        }

        private func handlePicker(_ selector: Selector, in view: NSTextView) -> Bool {
            guard var picker = parent.editor.linkPicker else { return false }
            switch selector {
            case #selector(NSResponder.moveDown(_:)):
                picker.highlighted = min(picker.highlighted + 1, max(0, picker.matches.count - 1))
            case #selector(NSResponder.moveUp(_:)):
                picker.highlighted = max(picker.highlighted - 1, 0)
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
                guard let title = picker.highlightedTitle else { return false }
                NoteTextView.insertLink(title, picker: picker, in: view)
                return true
            default:
                return false
            }
            parent.editor.linkPicker = picker
            return true
        }
    }

    /// Replaces the `[[` being typed with a whole link.
    static func insertLink(_ title: String, picker: LinkPicker, in view: NSTextView) {
        let caret = view.selectedRange().location
        let range = NSRange(location: picker.start, length: max(0, caret - picker.start))
        view.insertText("[[\(title)]]", replacementRange: range)
    }
}

/// The note body's text view. Sized to its text, so the panel scrolls rather than the view.
final class NoteBodyView: NSTextView {
    /// The to-dos made from its lines, by line id, for their list tags.
    var todos: [String: NoteTodo] = [:] {
        didSet { needsDisplay = true }
    }

    /// Delete held on linked to-do lines (spec N2): which lines, and since when.
    var hold: TodoHold? {
        didSet { needsDisplay = true }
    }

    var holdTimer: Timer?
    /// The delete key that finished a hold, ignored until it's let go so its repeats don't
    /// delete more.
    var spentKey: UInt16?

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawTodoRows()
        drawIndentGuides()
        drawCheckboxes()
        drawTodoTags()
        drawCaretHint()
    }

    /// ⇧⌘L or ⌘K was pressed in the text.
    var onShortcut: ((NoteShortcut) -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased()
        if modifiers == [.command, .shift], key == "l" {
            onShortcut?(.checkbox)
            return true
        }
        if modifiers == .command, key == "k" {
            onShortcut?(.link)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// A to-do's list tag was clicked: its line id, and where the tag is.
    var onTodoTagClick: ((String, NSRect) -> Void)?
    /// The to-do line whose list tag the pointer is on.
    var hoveredTag: String? {
        didSet {
            if hoveredTag != oldValue {
                needsDisplay = true
            }
        }
    }

    override func keyDown(with event: NSEvent) {
        if holdDelete(event) {
            return
        }
        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if releaseDelete(event) {
            return
        }
        super.keyUp(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if toggleCheckbox(at: point) || clickTodoTag(at: point) {
            return
        }
        super.mouseDown(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        hoveredTag = todoTags().first { $0.rect.contains(point) }?.lineID
        hoveredRow = todoRows().first { $0.rect.contains(point) }?.lineID
        if hoveredTag != nil {
            NSCursor.pointingHand.set()
        } else {
            super.mouseMoved(with: event)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if !trackingAreas.contains(where: { $0.owner === self && $0.userInfo?["tags"] != nil }) {
            addTrackingArea(NSTrackingArea(
                rect: .zero,
                options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: ["tags": true]
            ))
        }
    }

    /// The linked to-do line the pointer is on, drawn lighter.
    var hoveredRow: String? {
        didSet {
            if hoveredRow != oldValue {
                needsDisplay = true
            }
        }
    }

    override func mouseExited(with event: NSEvent) {
        hoveredTag = nil
        hoveredRow = nil
        super.mouseExited(with: event)
    }

    override var intrinsicContentSize: NSSize {
        guard let layout = textLayoutManager else { return super.intrinsicContentSize }
        layout.ensureLayout(for: layout.documentRange)
        let height = max(layout.usageBoundsForTextContainer.height, NoteStyle.lineHeight)
        return NSSize(width: NSView.noIntrinsicMetric, height: ceil(height))
    }

    override func setFrameSize(_ size: NSSize) {
        let widthChanged = size.width != frame.width
        super.setFrameSize(size)
        if widthChanged {
            invalidateIntrinsicContentSize()
        }
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        highlightCaretLine()
        return became
    }

    override func resignFirstResponder() -> Bool {
        cancelHold()
        let resigned = super.resignFirstResponder()
        if resigned, let layout = textLayoutManager {
            layout.removeRenderingAttribute(.foregroundColor, for: layout.documentRange)
        }
        return resigned
    }

    /// The line being written is brighter than the rest (Figma N1.3).
    func highlightCaretLine() {
        guard let layout = textLayoutManager, let content = textContentStorage,
              let storage = textStorage else { return }
        layout.removeRenderingAttribute(.foregroundColor, for: layout.documentRange)
        needsDisplay = true
        guard window?.firstResponder === self, selectedRange().length == 0 else { return }
        let paragraph = (string as NSString).paragraphRange(for: selectedRange())
        storage.enumerateAttribute(.notePlain, in: paragraph) { value, range, _ in
            guard value != nil, let textRange = content.textRange(for: range) else { return }
            layout.addRenderingAttribute(.foregroundColor, value: NoteStyle.caretLineColor, for: textRange)
        }
    }

    /// Where the caret is drawn, in this view.
    func caretRect(at location: Int) -> CGRect {
        guard let content = textContentStorage, let layout = textLayoutManager,
              let position = content.location(content.documentRange.location, offsetBy: location)
        else { return .zero }
        var rect = CGRect.zero
        layout
            .enumerateTextSegments(
                in: NSTextRange(location: position),
                type: .selection,
                options: []
            ) { _, frame, _, _ in
                rect = frame
                return false
            }
        return rect
    }
}

private extension NSTextContentStorage {
    func textRange(for range: NSRange) -> NSTextRange? {
        guard let start = location(documentRange.location, offsetBy: range.location),
              let end = location(start, offsetBy: range.length)
        else { return nil }
        return NSTextRange(location: start, end: end)
    }
}

/// Keys for the toolbar's Checkbox and Link (spec N10).
enum NoteShortcut {
    /// ⇧⌘L, as in Apple Notes.
    case checkbox
    /// ⌘K: a link to a note, from the words picked if there are any.
    case link
}
