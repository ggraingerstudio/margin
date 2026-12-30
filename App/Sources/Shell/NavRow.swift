import MarginDesign
import MarginKit
import SwiftUI

extension PanelSection {
    var title: String {
        switch self {
        case .search: "Search"
        case .lists: "Lists"
        case .home: "Home"
        case .notes: "Notes"
        case .settings: "Settings"
        }
    }

    /// Its command in Settings → Shortcuts.
    var command: ShortcutCommand {
        switch self {
        case .search: .search
        case .lists: .goLists
        case .home: .goHome
        case .notes: .goNotes
        case .settings: .settings
        }
    }
}

/// Global nav at the top of the open panel: Search · Lists · Home · Notes · Settings.
/// Figma 29:2468 ("Top bar") with 28:928 ("Panel / Top Nav") in the middle.
struct NavRow: View {
    @Environment(\.marginPalette) private var palette
    let selected: PanelSection
    /// Where Home's field is adding to while it's typed in, shown in yellow.
    var lit: PanelSection?
    /// Shared with the chin and Quick actions, so the mark travels into the logo button.
    let glyphSpace: Namespace.ID
    let onSelect: (PanelSection) -> Void

    var body: some View {
        HStack(spacing: 0) {
            button(.search)
            Spacer(minLength: 0)
            HStack(spacing: QuickActionsMetrics.spacing) {
                ForEach(PanelSection.quickActions, id: \.self) { button($0) }
            }
            Spacer(minLength: 0)
            button(.settings)
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .frame(height: Size.navRowHeight)
    }

    private func button(_ section: PanelSection) -> some View {
        Button { onSelect(section) } label: { label(section) }
            .buttonStyle(.margin(kind(section)))
            .tip(section.title, key: ShortcutStore.shared.label(for: section.command))
            .accessibilityLabel(section.title)
            .keyTarget(.section(section), radius: section == .home ? 12 : Size.radiusMd) { onSelect(section) }
            .accessibilityAddTraits(selected == section ? .isSelected : [])
    }

    private func kind(_ section: PanelSection) -> MarginButtonKind {
        switch section {
        case .search, .settings: .icon
        case .lists, .notes: .navPill(selected: selected == section)
        case .home: .logo(selected: selected == section)
        }
    }

    @ViewBuilder
    private func label(_ section: PanelSection) -> some View {
        switch section {
        case .search: Image(decorative: "icon-search")
        case .settings: Image(decorative: "icon-settings")
        case .home:
            MarginGlyph()
                .fill(Color.Margin.textPrimary)
                .matchedGeometryEffect(id: GlyphID.mark, in: glyphSpace)
        case .lists, .notes:
            if section == lit {
                Text(section.title).foregroundStyle(palette.accentColor)
            } else {
                Text(section.title)
            }
        }
    }
}
