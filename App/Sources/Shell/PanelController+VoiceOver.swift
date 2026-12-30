import MarginKit

/// The arrow keys move Margin's own selection, which VoiceOver doesn't follow, so it's told
/// what they landed on.
extension PanelController {
    func speakSelection() {
        guard VoiceOver.isOn, let selected = model.keys.selected else { return }
        VoiceOver.say(Self.spokenNames[selected] ?? spoken(selected) ?? "")
    }

    private static let spokenNames: [KeyTarget: String] = [
        .back: "Back",
        .newList: "New list",
        .newNote: "New note",
        .newFolder: "New folder",
        .detail(.due): "Due date",
        .detail(.priority): "Priority",
        .detail(.ticket): "Ticket",
        .ticketLink: "Open ticket",
        .destination: "Choose a list",
        .trackedList: "Open list",
    ]

    /// Nil for a field, which VoiceOver reads by itself as the cursor goes in.
    private func spoken(_ target: KeyTarget) -> String? {
        switch target {
        case let .section(section):
            section.title
        case let .task(id):
            home.upNext.first { $0.id == id }.map { $0.item.text + ($0.dot == .overdue ? ", overdue" : "") }
        case let .row(id):
            lists.editor.row(id).map { Self.spoken($0.item) }
        case .rowMenu, .listMenu, .folderMenu:
            "More options"
        case let .list(id):
            home.lists.first { $0.id == id }?.displayTitle
        case let .note(id), let .result(id):
            notes.all.first { $0.id == id }?.displayTitle
        case let .folder(id):
            notes.folders.first { $0.id == id }.map { "\($0.folder.title), folder" }
        default:
            nil
        }
    }

    private static func spoken(_ item: Item) -> String {
        if item.kind == .section {
            return "\(item.text), section"
        }
        return switch item.state {
        case .open: item.text
        case .done: "\(item.text), done"
        case .skipped: "\(item.text), skipped"
        }
    }
}
