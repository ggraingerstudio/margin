import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// A folder's name above its notes (spec N12), in the sidebar and on the Notes page. A click
/// opens or shuts it; + makes a note in it; drop a note on it to move it in. Its count turns
/// into ••• on hover, for renaming it, dating its new notes, or deleting it; so does right-click.
struct NoteFolderHeader: View {
    @Environment(\.marginPalette) private var palette
    let contents: FolderContents
    let model: NotesModel
    let onNewNote: (UUID) -> Void
    @State private var isHovered = false
    @State private var isTargeted = false
    @State private var name = ""
    @FocusState private var isNameFocused: Bool
    @Environment(KeySelection.self) private var keys: KeySelection?

    private var folder: NoteFolder {
        contents.folder
    }

    private var isCollapsed: Bool {
        model.collapsedFolders.contains(folder.id)
    }

    private var isRenaming: Bool {
        model.renamingFolder == folder.id
    }

    private var isMenuOpen: Bool {
        model.menu.openID == folder.id
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(decorative: "icon-chevron")
                .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                .animation(Motion.hover.unlessReduced, value: isCollapsed)
                .foregroundStyle(Color.Margin.textDim)
            Image(decorative: "icon-folder")
                .foregroundStyle(Color.Margin.textMuted)
            title
            if folder.datesNotes {
                Image(decorative: "icon-calendar")
                    .resizable()
                    .frame(width: 12, height: 12)
                    .foregroundStyle(Color.Margin.textDim)
                    .tip("New notes are dated")
            }
            Spacer(minLength: 4)
            if !isRenaming {
                if isHovered {
                    Button { onNewNote(folder.id) } label: { Image(decorative: "icon-plus") }
                        .buttonStyle(.margin(.icon))
                        .tip("New note in \(folder.title)")
                        .accessibilityLabel("New note in \(folder.title)")
                }
                moreButton
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 2)
        .frame(height: NoteLayout.rowHeight)
        .background(
            isTargeted ? Color.Margin.stateHover : isHovered ? Color.Margin.bgRaised : .clear,
            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if !isRenaming {
                model.toggleCollapsed(folder.id)
            }
        }
        .onHover { isHovered = $0 }
        .animation(Motion.hover, value: isHovered)
        .contextMenu { menu }
        .dropDestination(for: String.self) { ids, _ in
            for id in ids.compactMap(UUID.init(uuidString:)) {
                model.move(id, to: folder.id)
            }
            return true
        } isTargeted: { isTargeted = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            "\(folder.title), \(contents.notes.count) \(contents.notes.count == 1 ? "note" : "notes")"
        )
        .accessibilityValue(isCollapsed ? "Closed" : "Open")
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityAction { model.toggleCollapsed(folder.id) }
    }

    @ViewBuilder
    private var title: some View {
        if isRenaming {
            TextField("Folder name", text: $name)
                .textFieldStyle(.plain)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textPrimary)
                .tint(palette.accentColor)
                .focused($isNameFocused)
                .onSubmit { model.rename(folder, to: name) }
                .onExitCommand { model.renamingFolder = nil }
                .onAppear {
                    name = folder.title
                    isNameFocused = true
                }
                .onChange(of: isNameFocused) { _, focused in
                    if !focused, isRenaming {
                        model.rename(folder, to: name)
                    }
                }
        } else {
            Text(folder.title)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textPrimary)
                .lineLimit(1)
        }
    }

    /// The count, or ••• while hovered, selected by the arrow keys, or open.
    private var moreButton: some View {
        let showsMore = isHovered || isMenuOpen || keys?.selected == .folderMenu(folder.id)
        return Button { model.menu.open(folder.id) } label: {
            if showsMore {
                Image(decorative: "icon-more")
            } else {
                Text("\(contents.notes.count)")
                    .marginText(.monoLabel)
                    .foregroundStyle(Color.Margin.textDim)
            }
        }
        .buttonStyle(.margin(.icon))
        .menuAnchor(isOpen: isMenuOpen)
        .keyTarget(.folderMenu(folder.id)) { model.menu.open(folder.id) }
        .tip("More")
        .accessibilityLabel("More for \(folder.title)")
    }

    @ViewBuilder
    private var menu: some View {
        Button("New Note in \(folder.title)") { onNewNote(folder.id) }
        Button("Rename") { model.renamingFolder = folder.id }
        Toggle("Date New Notes", isOn: Binding(get: { folder.datesNotes }, set: { _ in model.toggleDates(folder) }))
        Divider()
        Button("Delete Folder", role: .destructive) { model.delete(folder) }
    }
}

/// Right-click on a note: move it into a folder, or out of one.
struct MoveToFolderMenu: View {
    let note: NoteSummary
    let model: NotesModel

    var body: some View {
        if !model.folders.isEmpty {
            Menu("Move to Folder") {
                ForEach(model.folders) { contents in
                    Toggle(contents.folder.title, isOn: Binding(
                        get: { note.folderID == contents.id },
                        set: { _ in model.move(note.id, to: contents.id) }
                    ))
                }
                if note.folderID != nil {
                    Divider()
                    Button("Take Out of Folder") { model.move(note.id, to: nil) }
                }
            }
        }
        Button("New Folder") { model.addFolder() }
    }
}
