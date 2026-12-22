import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// The other notes, beside the open one (spec N10, Figma N10.1 375:10178): pinned, then
/// recent, one line each. A click switches notes; + starts a new one.
struct NoteSidebar: View {
    let model: NotesModel
    let openID: UUID
    let onOpen: (UUID) -> Void
    let onNewNote: () -> Void

    static let width: CGFloat = 176

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                label("Notes")
                Button(action: onNewNote) { Image("icon-plus") }
                    .buttonStyle(.margin(.icon))
                    .tip("New note", key: "⌘N")
                    .accessibilityLabel("New note")
            }
            .padding(.bottom, 4)
            if let index = model.index {
                if !index.pinned.isEmpty {
                    label("Pinned").padding(.top, 4)
                    rows(index.pinned)
                }
                if !index.recent.isEmpty {
                    label("Recent").padding(.top, 8)
                    rows(index.recent)
                }
            }
        }
        .padding(.trailing, 12)
        .frame(width: Self.width, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Other notes")
    }

    private func rows(_ notes: [NoteSummary]) -> some View {
        ForEach(notes) { note in
            Button { onOpen(note.id) } label: {
                SidebarRow(note: note, isOpen: note.id == openID)
            }
            .buttonStyle(.plain)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased())
            .marginText(.monoLabel)
            .foregroundStyle(Color.Margin.textMuted)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 20)
            .padding(.horizontal, 8)
    }
}

/// "Trip — Lisbon   now": the title, cut short, and when it was edited.
private struct SidebarRow: View {
    let note: NoteSummary
    let isOpen: Bool
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Text(note.title.isEmpty ? "Untitled" : note.title)
                .marginText(.small)
                .foregroundStyle(note.title.isEmpty ? Color.Margin.textMuted : Color.Margin.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            TimelineView(.everyMinute) { context in
                Text(DateLabels.age(
                    note.updatedAt,
                    now: context.date,
                    calendar: .autoupdatingCurrent,
                    locale: .autoupdatingCurrent
                ))
                .marginText(.monoLabel)
                .foregroundStyle(Color.Margin.textDim)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(
            isOpen ? Color.Margin.stateHover : isHovered ? Color.Margin.bgRaised : .clear,
            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .animation(Motion.hover, value: isHovered)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}
