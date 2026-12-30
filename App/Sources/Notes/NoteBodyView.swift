import AppKit
import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// The note body's text view. Sized to its text, so the panel scrolls rather than the view.
final class NoteBodyView: NSTextView {
    /// The accent chosen in Settings, for the picked line and to-do tags.
    var accent = NSColor(Color.Margin.accentHighlighter) {
        didSet { needsDisplay = true }
    }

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
        // The text view leaves its drawing clipped to the text; Margin's draws in the margin too.
        NSGraphicsContext.saveGraphicsState()
        super.draw(dirtyRect)
        NSGraphicsContext.restoreGraphicsState()
        drawTodoRows()
        drawLineSelection()
        drawIndentGuides()
        drawTables()
        drawCheckboxes()
        drawTodoTags()
        drawCaretHint()
    }

    /// ⇧⌘L or ⌘K was pressed in the text.
    var onShortcut: ((NoteShortcut) -> Void)?

    /// An image was pasted, which notes can't hold yet.
    var onImagePaste: (() -> Void)?

    /// Rich text from the web, Notes or Docs comes in as Markdown, keeping headings, lists and
    /// links. Plain text comes in as it is. Images aren't kept, and a toast says so.
    override func paste(_ sender: Any?) {
        let board = NSPasteboard.general
        let types = board.types ?? []
        if !types.contains(.string), types.contains(where: { [.png, .tiff, .fileURL].contains($0) }) {
            onImagePaste?()
            return
        }
        guard let markdown = RichPaste.markdown(from: board), !markdown.isEmpty else {
            super.paste(sender)
            return
        }
        insertText(markdown, replacementRange: selectedRange())
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        // ⇧⌘V: always the plain words, whatever was copied.
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == [.command, .shift],
           event.charactersIgnoringModifiers?.lowercased() == "v"
        {
            pasteAsPlainText(nil)
            return true
        }
        // ⌘V goes through paste(_:) above even without an Edit menu.
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "v"
        {
            paste(nil)
            return true
        }
        if ShortcutStore.shared.matches(.checkbox, event) {
            onShortcut?(.checkbox)
            return true
        }
        if ShortcutStore.shared.matches(.link, event) {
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
        if point.x < textLeft || (event.modifierFlags.contains(.shift) && lineBlock != nil) {
            return selectLines(from: event)
        }
        if toggleCheckbox(at: point) || clickTodoTag(at: point) {
            return
        }
        super.mouseDown(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        hoveredMargin = point.x < textLeft ? line(atY: point.y).location : nil
        if hoveredMargin != nil {
            hoveredTag = nil
            hoveredRow = nil
            return NSCursor.arrow.set()
        }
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

    /// The line whose margin the pointer is in, by where it starts: it shows a handle.
    var hoveredMargin: Int? {
        didSet {
            if hoveredMargin != oldValue {
                needsDisplay = true
            }
        }
    }

    /// The right-click menu for the lines picked (spec N2).
    var lineMenu: (() -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let lineMenu else { return super.menu(for: event) }
        pickLines(for: event)
        return lineMenu() ?? super.menu(for: event)
    }

    override func mouseExited(with event: NSEvent) {
        hoveredMargin = nil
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
        // Segments are in the text container; the margin is left of it.
        return rect == .zero ? .zero : rect.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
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
