import MarginKit

/// The arrow keys move Margin's own selection, which VoiceOver doesn't follow, so it's told
/// what they landed on.
extension PanelController {
    func speakSelection() {
        guard VoiceOver.isOn, let selected = model.keys.selected, let words = spoken(selected) else { return }
        VoiceOver.say(words)
    }

    /// Nil for a field, which VoiceOver reads by itself as the cursor goes in.
    private func spoken(_ target: KeyTarget) -> String? {
        switch target {
        case let .section(section): section.title
        case .back: "Back"
        case .newList: "New list"
        case .newNote: "New note"
        case .newFolder: "New folder"
        case let .task(id): home.upNext.first { $0.id == id }.map { task in
                task.dot == .overdue ? "\(task.item.text), overdue" : task.item.text
            }
        case let .row(id): lists.editor.row(id).map { row in
                switch (row.item.kind, row.item.state) {
                case (.section, _): "\(row.item.text), section"
                case (_, .done): "\(row.item.text), done"
                case (_, .skipped): "\(row.item.text), skipped"
                default: row.item.text
                }
            }
        case .rowMenu, .listMenu, .folderMenu: "More options"
        case let .list(id): home.lists.first { $0.id == id }?.displayTitle
        case let .note(id), let .result(id): notes.all.first { $0.id == id }?.displayTitle
        case let .folder(id): notes.folders.first { $0.id == id }.map { "\($0.folder.title), folder" }
        case .detail(.due): "Due date"
        case .detail(.priority): "Priority"
        case .detail(.ticket): "Ticket"
        case .ticketLink: "Open ticket"
        case .destination: "Choose a list"
        case .trackedList: "Open list"
        default: nil
        }
    }
}
