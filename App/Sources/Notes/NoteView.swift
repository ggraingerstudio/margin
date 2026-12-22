import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// One note (Figma N1.2 51:5754 and N1.3 51:5932): its title, when it was edited and its tags,
/// then the text. A new note starts with the title focused; ↵ goes on to the text.
struct NoteView: View {
    let editor: NoteEditor
    let model: NotesModel
    let onBack: () -> Void
    let onOpenNote: (UUID) -> Void
    @FocusState private var isTitleFocused: Bool
    @AppStorage("notes.hintDismissed") private var isHintDismissed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if editor.isLoaded {
                if showsHint {
                    hint
                }
                NoteTextView(
                    editor: editor,
                    titles: { model.all.map(\.title) },
                    onOpenLink: openLink
                )
                .padding(.horizontal, 8)
                // Under the text rather than floating, so the panel grows to fit it.
                picker
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .padding(.bottom, NotchMetrics.panelPadding)
        .task(id: editor.id) {
            _ = await editor.load()
            if editor.isSaved {
                editor.focusBody(atEnd: true)
            } else {
                isTitleFocused = true
            }
        }
        .onChange(of: editor.wasTypedIn) { _, typed in
            if typed {
                isHintDismissed = true
            }
        }
        .onDisappear { editor.saveNow() }
    }

    private var showsHint: Bool {
        !isHintDismissed && editor.body.isEmpty
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onBack) { Image("icon-back") }
                .buttonStyle(.margin(.icon))
                .help("Back")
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

    /// Shown in a new note until the first time anything is written in one (Figma 51:5927).
    private var hint: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Start typing.")
                .marginText(.bodyStrong)
                .foregroundStyle(Color.Margin.textSecondary)
            Text("⌘↵ on a line makes it a todo  ·  #tag files the note  ·  [[ links another note")
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 18)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
                .strokeBorder(Color.Margin.borderRule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .accessibilityElement(children: .combine)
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
                label: "Add to a list"
            ) { editor.pickList(at: $0) }
                .padding(.leading, 8 + min(picker.caret.minX, 200))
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
