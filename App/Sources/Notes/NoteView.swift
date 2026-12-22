import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// One note (Figma N1.2 51:5754, N1.3 51:5932 and N10.1 375:10178): the other notes in a
/// sidebar, then its title, when it was edited and its tags, the text, and the toolbar. A new
/// note starts with the title focused; ↵ goes on to the text.
struct NoteView: View {
    let editor: NoteEditor
    let model: NotesModel
    /// The screen is at least this tall; the toolbar sits at the bottom.
    let minHeight: CGFloat
    let onBack: () -> Void
    /// A `[[link]]` was clicked.
    let onOpenNote: (UUID) -> Void
    /// A note in the sidebar was clicked.
    let onSwitchNote: (UUID) -> Void
    /// + in the sidebar, or in one of its folders.
    let onNewNote: (UUID?) -> Void
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            NoteSidebar(model: model, openID: editor.id, onOpen: switchNote, onNewNote: onNewNote)
            VStack(alignment: .leading, spacing: 14) {
                header
                if editor.isLoaded {
                    NoteTextView(
                        editor: editor,
                        titles: { model.all.map(\.title) },
                        onOpenLink: openLink
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    // Under the text rather than floating, so the panel grows to fit it.
                    picker
                    // The room under the text is part of it: a click there types at the end.
                    Color.clear
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { editor.focusBody(atEnd: true) }
                    NoteToolbar(editor: editor)
                }
            }
            .padding(.leading, 17)
        }
        // The rule between them runs the height of whichever side is taller.
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Color.Margin.borderRule)
                .frame(width: 1)
                .padding(.leading, NoteSidebar.width)
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .padding(.bottom, NotchMetrics.panelPadding)
        .modifier(AtLeast(height: minHeight))
        .task(id: editor.id) {
            _ = await editor.load()
            // A dated note already has its title, so it starts in the text.
            if editor.isSaved || editor.autoTitle != nil {
                editor.focusBody(atEnd: true)
            } else {
                isTitleFocused = true
            }
        }
        .onDisappear { editor.saveNow() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onBack) { Image("icon-back") }
                .buttonStyle(.margin(.icon))
                .tip("Back")
                .keyTarget(.back, action: onBack)
                .accessibilityLabel("Back")
            VStack(alignment: .leading, spacing: 1) {
                TextField(
                    "Title",
                    text: Binding { editor.title } set: { editor.title = $0 },
                    prompt: Text("Untitled").foregroundStyle(Color.Margin.textDim)
                )
                .textFieldStyle(.plain)
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
                .tint(Color.Margin.accentHighlighter)
                .focused($isTitleFocused)
                .onSubmit(goToBody)
                .onKeyPress(.downArrow) {
                    goToBody()
                    return .handled
                }
                .frame(height: 19)
                .accessibilityLabel("Note title")
                TimelineView(.everyMinute) { context in
                    Text(detail(now: context.date))
                        .marginText(.small)
                        .foregroundStyle(Color.Margin.textMuted)
                        .lineLimit(1)
                        .frame(height: 16)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var picker: some View {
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
            .padding(.leading, 8 + min(picker.caret.minX, 200))
        } else if let picker = editor.listPicker {
            NotePickerList(
                rows: picker.lists.map { "→ " + $0.displayTitle },
                highlighted: picker.highlighted,
                empty: "No lists",
                label: picker.moving == nil ? "Add to a list" : "Move to a list"
            ) { editor.pickList(at: $0) }
                .padding(.leading, 8 + min(picker.caret.minX, picker.moving == nil ? 200 : 360))
        }
    }

    /// "New note", or "Edited 2m ago · #team".
    private func detail(now: Date) -> String {
        guard editor.isSaved, let updatedAt = editor.updatedAt else { return "New note" }
        let age = DateLabels.age(updatedAt, now: now, calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent)
        // "2m" and "1h" read as ages; "Sun" and "Nov 27" as days.
        let edited = switch age.first {
        case nil, "n": "Edited just now"
        case let first? where first.isNumber: "Edited \(age) ago"
        default: "Edited \(age)"
        }
        return ([edited] + editor.tags.map { "#" + $0 }).joined(separator: " · ")
    }

    private func goToBody() {
        isTitleFocused = false
        editor.focusBody(atEnd: false)
    }

    private func switchNote(_ id: UUID) {
        guard id != editor.id else { return }
        editor.saveNow()
        onSwitchNote(id)
    }

    private func openLink(_ title: String) {
        editor.saveNow()
        Task { await onOpenNote(model.noteID(titled: title)) }
    }
}

/// Choices under the caret: the notes a `[[` could link to, or the lists ⌘⇧↵ could send a
/// line to. ↑ ↓ choose, ↵ or Tab picks, Esc closes.
private struct NotePickerList: View {
    let rows: [String]
    let highlighted: Int
    let empty: String
    let label: String
    let onPick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if rows.isEmpty {
                Text(empty)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .padding(.horizontal, 8)
                    .frame(height: 26)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, title in
                Button { onPick(index) } label: {
                    Text(title)
                        .marginText(.small)
                        .foregroundStyle(Color.Margin.textPrimary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .frame(height: 26)
                        .background(
                            index == highlighted ? Color.Margin.stateHover : .clear,
                            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .frame(width: 240, alignment: .leading)
        .background(Color.Margin.bgRaised, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
                .strokeBorder(Color.Margin.borderRule, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// Gives its content at least `height`, even inside a scroll view, where a plain
/// `frame(minHeight:)` doesn't stretch what's in it.
private struct AtLeast: ViewModifier {
    let height: CGFloat

    func body(content: Content) -> some View {
        MinHeightLayout(height: height) { content }
    }
}

private struct MinHeightLayout: Layout {
    let height: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? ideal.width, height: max(ideal.height, height))
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
