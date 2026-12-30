import AppKit
import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// A note's body: a TextKit 2 text view that styles its Markdown as you type (spec § Notes).
/// The text stays plain Markdown; only how it looks changes.
struct NoteTextView: NSViewRepresentable {
    @Environment(\.marginPalette) private var palette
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
        // A margin on the left, where a click picks a whole line.
        view.textContainerInset = NSSize(width: NoteStyle.gutter, height: 0)
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.accent = NSColor(palette.accentColor)
        view.insertionPointColor = view.accent
        view.selectedTextAttributes = [.backgroundColor: NSColor(Color.Margin.stateHover)]
        view.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        view.typingAttributes = NoteStyle.body
        view.string = editor.body
        editor.textView = view
        view.lineMenu = { [weak editor] in editor?.lineMenu() }
        view.onShortcut = { [weak editor] shortcut in
            switch shortcut {
            case .checkbox: editor?.toggle(.checkbox)
            case .link: editor?.startLink()
            }
        }
        view.onTodoTagClick = { [weak editor] lineID, rect in editor?.chooseList(forTodo: lineID, at: rect) }
        view.onImagePaste = { [weak editor] in
            editor?.notes.toasts.show("Images can’t go in notes yet.", icon: .none)
        }
        return view
    }

    func updateNSView(_ view: NoteBodyView, context: Context) {
        context.coordinator.parent = self
        let accent = NSColor(palette.accentColor)
        if view.accent != accent {
            view.accent = accent
            view.insertionPointColor = accent
        }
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
            updateSlashPicker(in: view)
            parent.editor.updateCaretLine()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NoteBodyView else { return }
            view.highlightCaretLine()
            view.wrapCaretTodo()
            view.updateSelectionLook()
            updateLinkPicker(in: view)
            updateSlashPicker(in: view)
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
            if parent.editor.slashPicker != nil, handleSlashPicker(selector, in: view) {
                return true
            }
            if let body = view as? NoteBodyView, body.handleTableCommand(selector) {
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
            // A web address opens in the browser; only these schemes, never a file or an app.
            if let url = link as? URL {
                if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                    NSWorkspace.shared.open(url)
                }
                return true
            }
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
            let lines = (storage.string as NSString).paragraphRange(for: edited)
            NoteStyle.apply(to: storage, in: NoteStyle.rangeIncludingTables(lines, in: storage.string))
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
            VoiceOver.say(picker.matches, at: picker.highlighted)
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
