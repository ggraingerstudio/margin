import AppKit
import MarginKit

/// What the note toolbar's buttons do (spec N10). Each acts on the caret's line exactly as its
/// key or marker would, through the text view, so ⌘Z takes it back.
extension NoteEditor {
    /// Reads the caret's line, for which buttons show as on and which can act.
    func updateCaretLine() {
        guard let view = textView else { return }
        let caret = view.selectedRange().location
        let text = view.string
        let kind = NoteLineFormat.kind(at: caret, in: text)
        let indent = NoteLists.indent(at: caret, in: text, by: 1) != nil
        let outdent = NoteLists.indent(at: caret, in: text, by: -1) != nil
        // Only when it changes, so typing doesn't redraw the toolbar on every key.
        if caretLine != CaretLine(kind: kind, canIndent: indent, canOutdent: outdent) {
            caretLine = CaretLine(kind: kind, canIndent: indent, canOutdent: outdent)
        }
    }

    /// Heading, Bullet or Checkbox.
    func toggle(_ format: NoteLineFormat.Format) {
        guard let view = focusedTextView() else { return }
        guard let edit = NoteLineFormat.apply(format, at: view.selectedRange().location, in: view.string) else {
            NSSound.beep()
            return
        }
        apply(edit, in: view)
    }

    /// Indent (`by: 1`) or Outdent (`by: -1`): Tab and ⇧Tab.
    func indent(by step: Int) {
        guard let view = focusedTextView(),
              let edit = NoteLists.indent(at: view.selectedRange().location, in: view.string, by: step)
        else { return }
        apply(edit, in: view)
    }

    /// Link: types `[[`, which opens the note picker.
    func startLink() {
        guard let view = focusedTextView() else { return }
        let selection = view.selectedRange()
        let selected = (view.string as NSString).substring(with: selection)
        // Words picked on one line become the link, to the note with that title.
        if !selected.trimmingCharacters(in: .whitespaces).isEmpty, !selected.contains("\n"),
           !selected.contains("[["), !selected.contains("]]")
        {
            view.insertText("[[\(selected)]]", replacementRange: selection)
            return
        }
        view.insertText(spaced("[["), replacementRange: selection)
    }

    /// Tag: types `#`, ready for the tag's name.
    func startTag() {
        guard let view = focusedTextView() else { return }
        view.insertText(spaced("#"), replacementRange: view.selectedRange())
    }

    /// Make to-do (⌘↵), or its arrow (⌘⇧↵).
    func makeTodo(choosingList: Bool) {
        guard focusedTextView() != nil else { return }
        _ = commandReturn(choosingList: choosingList)
    }

    // MARK: - Private

    /// The text view, with the cursor back in it after the click.
    private func focusedTextView() -> NSTextView? {
        guard let view = textView else { return nil }
        if view.window?.firstResponder !== view {
            view.window?.makeFirstResponder(view)
        }
        return view
    }

    private func apply(_ edit: NoteLists.Edit, in view: NSTextView) {
        let caret = view.selectedRange()
        view.insertText(edit.replacement, replacementRange: edit.range)
        let location = max(edit.range.location, caret.location + edit.caretShift)
        view.setSelectedRange(NSRange(location: location, length: 0))
    }

    /// `text` with a space before it unless the caret starts a word already.
    private func spaced(_ text: String) -> String {
        guard let view = textView else { return text }
        let location = view.selectedRange().location
        guard location > 0 else { return text }
        let before = (view.string as NSString).character(at: location - 1)
        let isSpace = CharacterSet.whitespacesAndNewlines.contains(Unicode.Scalar(before) ?? " ")
        return isSpace ? text : " " + text
    }
}

/// The caret's line, as the toolbar shows it.
struct CaretLine: Equatable {
    var kind: NoteLineFormat.Kind = .plain
    var canIndent = false
    var canOutdent = false
}
