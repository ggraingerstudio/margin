import MarginDesign
import MarginKit
import SwiftUI

/// Finds a note's title and opens it, for the badge on a task made from one of its lines.
struct NoteLinks {
    var title: (UUID) -> String? = { _ in nil }
    var open: (UUID) -> Void = { _ in }
}

extension EnvironmentValues {
    @Entry var noteLinks = NoteLinks()
}

/// Marks a task that's synced with a line in a note (spec N2): the note's title. A click
/// opens the note; Back comes back. Hidden once the note is gone.
struct NoteBadge: View {
    let noteID: UUID
    @Environment(\.noteLinks) private var links
    @State private var isHovered = false

    var body: some View {
        if let title = links.title(noteID) {
            Button { links.open(noteID) } label: {
                HStack(spacing: 5) {
                    Image(decorative: "icon-note")
                        .resizable()
                        .frame(width: 12, height: 12)
                        .accessibilityHidden(true)
                    Text(title.isEmpty ? "Untitled" : title)
                        .marginText(.badge)
                        .lineLimit(1)
                        .frame(maxWidth: 120, alignment: .leading)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(isHovered ? Color.Margin.textPrimary : Color.Margin.textMuted)
                .padding(.horizontal, 9)
                .frame(height: 20)
                .overlay(Capsule().strokeBorder(Color.Margin.borderRule))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .animation(Motion.hover, value: isHovered)
            .tip("Synced with a note. Open it")
            .accessibilityLabel("Synced with the note \(title). Open it")
        }
    }
}
