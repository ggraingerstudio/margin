import AppKit
import MarginDesign
import MarginKit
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
        return view
    }

    func updateNSView(_ view: NoteBodyView, context: Context) {
        context.coordinator.parent = self
        // Text set from outside, such as the note loading.
        if view.string != editor.body, !view.hasMarkedText() {
            view.string = editor.body
            view.invalidateIntrinsicContentSize()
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
            view.invalidateIntrinsicContentSize()
            updateLinkPicker(in: view)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NoteBodyView else { return }
            view.highlightCaretLine()
            updateLinkPicker(in: view)
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            if parent.editor.linkPicker != nil, handlePicker(selector, in: view) {
                return true
            }
            if selector == #selector(NSResponder.insertNewline(_:)) {
                return continueList(in: view)
            }
            return false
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
            let caret = view.selectedRange()
            guard caret.length == 0 else { return false }
            let line = text.lineRange(for: NSRange(location: caret.location, length: 0))
            let content = text.substring(with: line).trimmingCharacters(in: .newlines)
            guard let marker = NoteStyle.listMarker(of: content) else { return false }
            if content == marker.trimmingCharacters(in: .whitespaces) || content == marker {
                let markerRange = NSRange(location: line.location, length: (content as NSString).length)
                view.insertText("", replacementRange: markerRange)
                return true
            }
            view.insertText("\n" + marker, replacementRange: caret)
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
