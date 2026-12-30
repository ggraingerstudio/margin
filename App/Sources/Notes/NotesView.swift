import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Every note (Figma 26:2184 and N1.1 51:5529): search, then two even columns: folders (N12) on
/// the left, and pinned notes as cards, then the rest with the newest change first, on the right.
struct NotesView: View {
    let model: NotesModel
    let onOpen: (UUID) -> Void
    /// A new note, in a folder or in none.
    let onNewNote: (UUID?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NoteLayout.sectionGap) {
            HStack(spacing: 10) {
                PageTitle(title: "Notes", detail: model.count == 1 ? "1 note" : "\(model.count) notes")
                Button { model.addFolder() } label: { Image(decorative: "icon-folder-plus") }
                    .buttonStyle(.margin(.icon))
                    .tip("New folder")
                    .keyTarget(.newFolder) { model.addFolder() }
                    .accessibilityLabel("New folder")
                Button { onNewNote(nil) } label: {
                    HStack(spacing: 6) {
                        Image(decorative: "icon-plus")
                        Text("New note")
                    }
                }
                .buttonStyle(.margin(.primary))
                .tip("New note", key: "⌘N")
                .keyTarget(.newNote) { onNewNote(nil) }
            }
            NotesSearchField(model: model)
            HStack(alignment: .top, spacing: 0) {
                // No header: the folder icons say what they are.
                VStack(alignment: .leading, spacing: 8) {
                    if let folders = model.index?.folders, !folders.isEmpty {
                        self.folders(folders)
                    } else {
                        Text("No folders yet")
                            .marginText(.small)
                            .foregroundStyle(Color.Margin.textMuted)
                            .padding(.horizontal, 8)
                    }
                }
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: NoteLayout.sectionGap) {
                    if let results = model.results {
                        section("Results", notes: results, empty: "Nothing matches “\(model.query)”")
                    } else if let index = model.index {
                        if !index.pinned.isEmpty {
                            label("Pinned")
                            pinned(index.pinned)
                        }
                        section(
                            "Loose notes",
                            notes: index.recent,
                            empty: index.pinned.isEmpty && index.folders.isEmpty ? "No notes yet" : nil
                        )
                    }
                }
                .padding(.leading, 12)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            // Half and half, with a line down the middle.
            .overlay {
                Rectangle()
                    .fill(Color.Margin.borderRule)
                    .frame(width: 1)
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
    }

    private func pinned(_ notes: [NoteSummary]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(notes) { note in
                Button { onOpen(note.id) } label: { PinnedNoteCard(note: note) }
                    .buttonStyle(NoteCardStyle())
                    .keyTarget(.note(note.id), radius: NotchMetrics.cardRadius) { onOpen(note.id) }
            }
        }
    }

    private func folders(_ folders: [FolderContents]) -> some View {
        VStack(alignment: .leading, spacing: NoteLayout.rowGap) {
            ForEach(folders) { contents in
                NoteFolderHeader(contents: contents, model: model) { onNewNote($0) }
                    .keyTarget(.folder(contents.id)) { model.toggleCollapsed(contents.id) }
                if !model.collapsedFolders.contains(contents.id) {
                    folderRows(contents.notes)
                        .padding(.leading, 16)
                        .padding(.bottom, NoteLayout.folderGap)
                }
            }
        }
    }

    /// A folder's notes, one line each, to fit the narrow column.
    private func folderRows(_ notes: [NoteSummary]) -> some View {
        VStack(spacing: NoteLayout.rowGap) {
            ForEach(notes) { note in
                Button { onOpen(note.id) } label: {
                    Text(note.displayTitle)
                        .marginText(.small)
                        .foregroundStyle(Color.Margin.textPrimary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .frame(height: NoteLayout.rowHeight)
                        .tip(note.displayTitle)
                }
                .buttonStyle(NoteCardStyle(isRow: true))
                .keyTarget(.note(note.id), radius: NotchMetrics.cardRadius) { onOpen(note.id) }
                .draggable(note.id.uuidString) {
                    Text(note.displayTitle)
                        .marginText(.small)
                        .padding(6)
                }
                .contextMenu { MoveToFolderMenu(note: note, model: model) }
            }
        }
    }

    private func rows(_ notes: [NoteSummary]) -> some View {
        VStack(spacing: 0) {
            ForEach(notes) { note in
                Button { onOpen(note.id) } label: { NoteRow(note: note) }
                    .buttonStyle(NoteCardStyle(isRow: true))
                    .keyTarget(.note(note.id), radius: NotchMetrics.cardRadius) { onOpen(note.id) }
                    .draggable(note.id.uuidString) {
                        Text(note.displayTitle)
                            .marginText(.small)
                            .padding(6)
                    }
                    .contextMenu { MoveToFolderMenu(note: note, model: model) }
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, notes: [NoteSummary], empty: String?) -> some View {
        HStack {
            label(title)
                .dropDestination(for: String.self) { ids, _ in
                    guard title == "Loose notes" else { return false }
                    for id in ids.compactMap(UUID.init(uuidString:)) {
                        model.move(id, to: nil)
                    }
                    return true
                }
            if title == "Loose notes" {
                Text("Sort: edited")
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .padding(.trailing, 8)
            }
        }
        if notes.isEmpty, let empty {
            Text(empty)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .padding(.horizontal, 8)
        }
        rows(notes)
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased())
            .marginText(.monoLabel)
            .foregroundStyle(Color.Margin.textMuted)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 13)
            .padding(.horizontal, 8)
    }
}

/// "Search notes, or #tag" (Figma 51:5549). ⌘F puts the cursor here on the Notes page.
private struct NotesSearchField: View {
    @Environment(\.marginPalette) private var palette
    @Bindable var model: NotesModel
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(decorative: "icon-search")
                .foregroundStyle(Color.Margin.textMuted)
            TextField(
                "Search",
                text: $model.query,
                prompt: Text("Search notes, or #tag").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(palette.accentColor)
            .focused($isFocused)
            .accessibilityLabel("Search notes")
            Text("⌘F")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.Margin.borderRule, lineWidth: 1) }
        .keyTarget(.noteSearch, radius: 10) { isFocused = true }
        .onChange(of: model.isSearchFocused) { _, focus in
            if focus {
                isFocused = true
                model.isSearchFocused = false
            }
        }
    }
}

/// A pinned note (Figma 51:5559): pin, title, two lines of text, the first tag.
private struct PinnedNoteCard: View {
    let note: NoteSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(decorative: "icon-pin")
                    .foregroundStyle(Color.Margin.textMuted)
                    .frame(width: 14, height: 14)
                Text(note.displayTitle)
                    .marginText(.bodyStrong)
                    .foregroundStyle(Color.Margin.textPrimary)
                    .lineLimit(1)
            }
            Text(note.previewLine)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .lineLimit(2, reservesSpace: true)
            Text(note.tags.first.map { "#" + $0 } ?? " ")
                .accessibilityHidden(note.tags.isEmpty)
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, NoteLayout.notePadding)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(note.displayTitle), pinned")
    }
}

/// A recent note (Figma 51:5580): title and first line, then its age and a tag or its to-dos.
private struct NoteRow: View {
    let note: NoteSummary

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: NoteLayout.titleGap) {
                Text(note.displayTitle)
                    .marginText(.bodyStrong)
                    .foregroundStyle(Color.Margin.textPrimary)
                Text(note.previewLine.isEmpty ? " " : note.previewLine)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .frame(height: 17)
                    .accessibilityHidden(note.previewLine.isEmpty)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 4) {
                TimelineView(.everyMinute) { context in
                    Text(DateLabels.age(
                        note.updatedAt,
                        now: context.date,
                        calendar: .autoupdatingCurrent,
                        locale: .autoupdatingCurrent
                    ))
                    .foregroundStyle(Color.Margin.textDim)
                }
                if note.openTodos > 0 {
                    Text("☐ \(note.openTodos) \(note.openTodos == 1 ? "todo" : "todos")")
                        .foregroundStyle(Color.Margin.textSecondary)
                } else if let tag = note.tags.first {
                    Text("#" + tag)
                        .foregroundStyle(Color.Margin.textDim)
                }
            }
            .marginText(.monoMeta)
            .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, NoteLayout.notePadding)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.Margin.bgRaised).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

struct NoteCardStyle: ButtonStyle {
    /// A recent note: no fill until hovered.
    var isRow = false

    func makeBody(configuration: Configuration) -> some View {
        Card(configuration: configuration, isRow: isRow)
    }

    private struct Card: View {
        let configuration: ButtonStyleConfiguration
        let isRow: Bool
        @State private var isHovered = false

        private var background: Color {
            if configuration.isPressed {
                return Color.Margin.statePressed
            }
            if isHovered {
                return Color.Margin.bgRaised
            }
            return isRow ? .clear : Color.Margin.bgPanel
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
            configuration.label
                .background(background, in: shape)
                .contentShape(shape)
                .onHover { isHovered = $0 }
                .animation(configuration.isPressed ? Motion.press : Motion.hover, value: background)
        }
    }
}

extension NoteSummary {
    var displayTitle: String {
        title.isEmpty ? "Untitled" : title
    }

    /// The first line of writing, without its Markdown.
    var previewLine: String {
        NoteText.preview(of: preview)
    }
}
