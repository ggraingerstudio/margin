import MarginDesign
import MarginKit
import SwiftUI

/// A linked ticket's ID, which opens it (Figma "ID Chip").
struct TicketChip: View {
    let link: ItemLink
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { link.open(with: openURL) } label: { TicketLabel(id: link.ticketID, leavesApp: true) }
            .buttonStyle(TicketChipStyle())
            .tip("Open in \(link.provider?.name ?? "your browser")")
            .accessibilityLabel("Open \(link.ticketID)")
            .accessibilityAddTraits(.isLink)
    }
}

@MainActor
extension ItemLink {
    /// Reads the address again first, so only a real ticket link is ever opened.
    func open(with openURL: OpenURLAction) {
        if let ticket = TicketLink(url) {
            openURL(ticket.url)
        }
    }
}

/// How the ID looks, without the button.
struct TicketLabel: View {
    let id: String
    /// Shows ↗: clicking it opens the ticket outside Margin.
    var leavesApp = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // Lines get lighter with Increase Contrast, too light to read text on.
        let background = contrast == .increased ? Color.Margin.stateHover : Color.Margin.borderRule
        HStack(spacing: 3) {
            Text(id)
            if leavesApp {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Color.Margin.textMuted)
            }
        }
        .marginText(.monoID)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 6)
        .frame(height: 18)
        .background(background, in: RoundedRectangle(cornerRadius: Size.radiusSm))
        .foregroundStyle(Color.Margin.textSecondary)
    }
}

private struct TicketChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Chip(configuration: configuration)
    }

    private struct Chip: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            let isLit = isHovered || configuration.isPressed
            configuration.label
                .brightness(isLit ? 0.12 : 0)
                .animation(Motion.hover, value: isLit)
                .onHover { isHovered = $0 }
        }
    }
}
