import AppKit
import MarginDesign
import SwiftUI

/// The `[[` link picker or the list picker, under the caret or the list tag it's for.
struct NotePopover: View {
    let editor: NoteEditor

    /// Where the open picker goes, and how many rows it has; nil when none is open.
    struct Placement: Equatable {
        var anchor: CGRect
        var rows: Int
        /// The rows with a header above them.
        var headed: Set<Int> = []

        @MainActor init?(_ editor: NoteEditor) {
            if let picker = editor.linkPicker {
                self.init(anchor: picker.caret, rows: picker.matches.count)
            } else if let picker = editor.slashPicker {
                self.init(anchor: picker.caret, rows: picker.items.count)
            } else if let picker = editor.listPicker {
                self.init(anchor: picker.caret, rows: picker.lists.count)
                headed = Set(picker.headers.keys)
            } else {
                return nil
            }
        }

        init(anchor: CGRect, rows: Int) {
            self.anchor = anchor
            self.rows = rows
        }
    }

    var body: some View {
        if let picker = editor.linkPicker {
            NotePickerList(
                rows: picker.matches,
                highlighted: picker.highlighted,
                empty: picker.query.isEmpty ? "No other notes" : "No note called “\(picker.query)”",
                label: "Link to a note"
            ) { index in
                guard let view = editor.textView else { return }
                NoteTextView.insertLink(picker.matches[index], picker: picker, in: view)
            }
        } else if let picker = editor.slashPicker {
            NotePickerList(
                rows: picker.items.map(\.title),
                highlighted: picker.highlighted,
                empty: "Nothing called “\(picker.query)”",
                notes: Dictionary(uniqueKeysWithValues: picker.items.enumerated().map { ($0.offset, $0.element.hint) }),
                label: "Turn this line into"
            ) { index in
                guard let view = editor.textView else { return }
                NoteTextView.insertSlash(picker.items[index], picker: picker, in: view)
            }
        } else if let picker = editor.listPicker {
            NotePickerList(
                rows: picker.lists.map { "→ " + $0.displayTitle },
                highlighted: picker.highlighted,
                empty: "No lists",
                headers: picker.headers,
                notes: picker.notes,
                label: picker.moving == nil ? "Add to a list" : "Move to a list"
            ) { editor.pickList(at: $0) }
        }
    }
}

/// A window over the panel for the note's pickers. It never takes the keyboard, so typing
/// and ↑ ↓ ↵ stay with the note.
@MainActor
final class NotePopoverWindow {
    static let shared = NotePopoverWindow()

    private let window: NSPanel
    private let host = PopoverHostingView(rootView: AnyView(EmptyView()))

    private init() {
        window = PopoverPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.contentView = host
        window.title = "Suggestions"
        window.setAccessibilityTitle("Suggestions")
    }

    func update(_ placement: NotePopover.Placement?, editor: NoteEditor) {
        guard let placement, let view = editor.textView, let parent = view.window, parent.isVisible else {
            return hide()
        }
        host.rootView = AnyView(NotePopover(editor: editor))
        host.rows = placement.rows
        host.headed = placement.headed
        host.pick = { [weak editor] row in editor?.pickRow(row) }
        host.highlight = { [weak editor] row in editor?.highlightRow(row) }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let anchor = parent.convertToScreen(view.convert(placement.anchor, to: nil))
        let room = parent.screen?.visibleFrame ?? parent.frame
        // Toward the middle of the panel, like its menus (MenuMetrics.x), and on the screen.
        let frame = parent.frame
        let inPanel = anchor.offsetBy(dx: -frame.minX, dy: 0)
        let wanted = frame.minX + MenuMetrics.x(for: inPanel, width: size.width, in: frame.width)
        let x = min(max(wanted, room.minX + 4), room.maxX - size.width - 4)
        // Under the anchor; over it when there's no room under it on the screen.
        let below = anchor.minY - 4 - size.height
        let y = below >= room.minY + 4 ? below : anchor.maxY + 4
        window.level = parent.level
        window.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
        if window.parent !== parent {
            window.parent?.removeChildWindow(window)
            parent.addChildWindow(window, ordered: .above)
        }
        window.orderFront(nil)
    }

    func hide() {
        guard window.isVisible else { return }
        window.parent?.removeChildWindow(window)
        window.orderOut(nil)
        host.rootView = AnyView(EmptyView())
    }
}

/// Its window is never the key one, where SwiftUI buttons don't answer clicks, so it takes
/// the clicks and hovering itself and hands them to the rows.
private final class PopoverHostingView: NSHostingView<AnyView> {
    var rows = 0
    var headed: Set<Int> = []
    var pick: (Int) -> Void = { _ in }
    var highlight: (Int) -> Void = { _ in }

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseDown(with event: NSEvent) {
        if let row = row(at: event) {
            pick(row)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        if let row = row(at: event) {
            highlight(row)
        }
    }

    /// Laid out as NotePickerList does: rows with a gap between, and a header over some.
    private func row(at event: NSEvent) -> Int? {
        let point = convert(event.locationInWindow, from: nil)
        let fromTop = isFlipped ? point.y : bounds.height - point.y
        var top = NotePickerList.padding
        for row in 0 ..< rows {
            if headed.contains(row) {
                top += NotePickerList.headerHeight + NotePickerList.spacing
            }
            if fromTop >= top, fromTop < top + NotePickerList.rowHeight {
                return row
            }
            top += NotePickerList.rowHeight + NotePickerList.spacing
        }
        return nil
    }
}

/// Clicks go to its rows without it becoming the key window.
private final class PopoverPanel: NSPanel {
    /// Not "system dialog", which VoiceOver calls a borderless panel by default.
    override func accessibilitySubrole() -> NSAccessibility.Subrole? {
        .floatingWindow
    }

    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }
}

/// Choices under the caret: the notes a `[[` could link to, or the lists ⌘⇧↵ could send a
/// line to. ↑ ↓ choose, ↵ or Tab picks, Esc closes.
struct NotePickerList: View {
    let rows: [String]
    let highlighted: Int
    let empty: String
    /// Headers above rows, by row.
    var headers: [Int: String] = [:]
    /// Muted words on the right of a row, by row.
    var notes: [Int: String] = [:]
    let label: String
    let onPick: (Int) -> Void

    nonisolated static let padding: CGFloat = 4
    nonisolated static let spacing: CGFloat = 2
    nonisolated static let rowHeight: CGFloat = 26
    nonisolated static let headerHeight: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            if rows.isEmpty {
                if let header = headers[0] {
                    headerView(header)
                }
                Text(empty)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .padding(.horizontal, 8)
                    .frame(height: Self.rowHeight)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, title in
                if let header = headers[index] {
                    headerView(header)
                }
                Button { onPick(index) } label: {
                    HStack(spacing: 8) {
                        Text(title)
                            .marginText(.small)
                            .foregroundStyle(Color.Margin.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let note = notes[index] {
                            Text(note)
                                .marginText(.monoMeta)
                                .foregroundStyle(Color.Margin.textMuted)
                                .fixedSize()
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: Self.rowHeight)
                    .background(
                        index == highlighted ? Color.Margin.stateHover : .clear,
                        in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Self.padding)
        .frame(width: 240, alignment: .leading)
        .background(Color.Margin.bgRaised, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
                .strokeBorder(Color.Margin.borderRule, lineWidth: 1)
        }
        .truncationMode(.middle)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func headerView(_ header: String) -> some View {
        Text(header.uppercased())
            .marginText(.monoLabel)
            .foregroundStyle(Color.Margin.textMuted)
            .padding(.horizontal, 8)
            .frame(height: Self.headerHeight, alignment: .bottom)
            .accessibilityLabel(header)
            .accessibilityAddTraits(.isHeader)
    }
}

extension NoteEditor {
    /// A click on a row of the open picker.
    func pickRow(_ row: Int) {
        if let picker = linkPicker, picker.matches.indices.contains(row), let view = textView {
            NoteTextView.insertLink(picker.matches[row], picker: picker, in: view)
        } else if let picker = slashPicker, picker.items.indices.contains(row), let view = textView {
            NoteTextView.insertSlash(picker.items[row], picker: picker, in: view)
        } else if listPicker != nil {
            pickList(at: row)
        }
    }

    /// The pointer over a row of the open picker.
    func highlightRow(_ row: Int) {
        if linkPicker != nil {
            linkPicker?.highlighted = row
        } else if slashPicker != nil {
            slashPicker?.highlighted = row
        } else if listPicker != nil {
            listPicker?.highlighted = row
        }
    }
}
