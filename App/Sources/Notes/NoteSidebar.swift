import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// The other notes, beside the open one (spec N10, Figma N10.1 375:10178): pinned, then
/// folders (N12), then recent, one line each. A click switches notes; + starts a new one.
/// Drag a note onto a folder to move it in, or onto Recent to take it out.
struct NoteSidebar: View {
    let model: NotesModel
    let openID: UUID
    let onOpen: (UUID) -> Void
    /// A new note, in a folder or in none.
    let onNewNote: (UUID?) -> Void
    /// Set by dragging the line beside it (NoteSidebarDivider).
    var width = NoteSidebar.defaultWidth
    @State private var isRecentTargeted = false

    /// About 30% of an open note's panel; the note gets the rest.
    static let defaultWidth: CGFloat = 216
    static let widths: ClosedRange<CGFloat> = 140 ... 320
    /// A new key, so the 30% start replaces widths saved under the old 176 pt one.
    static let widthKey = "noteSidebarWidth.v2"

    var body: some View {
        VStack(alignment: .leading, spacing: NoteLayout.rowGap) {
            HStack {
                label("Notes")
                Button { model.addFolder() } label: { Image(decorative: "icon-folder-plus") }
                    .buttonStyle(.margin(.icon))
                    .tip("New folder")
                    .accessibilityLabel("New folder")
                Button { onNewNote(nil) } label: { Image(decorative: "icon-plus") }
                    .buttonStyle(.margin(.icon))
                    .tip("New note", key: "⌘N")
                    .accessibilityLabel("New note")
            }
            .padding(.bottom, 4)
            if let index = model.index {
                if !index.pinned.isEmpty {
                    label("Pinned").padding(.top, NoteLayout.sidebarGap / 2)
                    rows(index.pinned)
                }
                // No header: the folder icons say what they are.
                if !index.folders.isEmpty {
                    Spacer().frame(height: NoteLayout.sidebarGap)
                    ForEach(index.folders) { contents in
                        NoteFolderHeader(contents: contents, model: model) { onNewNote($0) }
                        if !model.collapsedFolders.contains(contents.id) {
                            rows(contents.notes)
                                .padding(.leading, 12)
                        }
                    }
                }
                if !index.recent.isEmpty || !index.folders.isEmpty {
                    label("Loose notes")
                        .background(
                            isRecentTargeted ? Color.Margin.stateHover : .clear,
                            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                        )
                        .padding(.top, NoteLayout.sidebarGap)
                        .dropDestination(for: String.self) { ids, _ in
                            for id in ids.compactMap(UUID.init(uuidString:)) {
                                model.move(id, to: nil)
                            }
                            return true
                        } isTargeted: { isRecentTargeted = $0 }
                    rows(index.recent)
                }
            }
        }
        .padding(.trailing, 12)
        .frame(width: width, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Other notes")
    }

    private func rows(_ notes: [NoteSummary]) -> some View {
        ForEach(notes) { note in
            Button { onOpen(note.id) } label: {
                SidebarRow(note: note, isOpen: note.id == openID)
            }
            .buttonStyle(.plain)
            .draggable(note.id.uuidString) {
                Text(note.title.isEmpty ? "Untitled" : note.title)
                    .marginText(.small)
                    .padding(6)
            }
            .contextMenu { MoveToFolderMenu(note: note, model: model) }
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
        .frame(height: NoteLayout.rowHeight)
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
