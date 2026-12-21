import MarginDesign
import SwiftUI

/// The pages the panel can open on. The router (GGS-104) replaces this with full routes.
enum PanelScreen: String, CaseIterable, Sendable {
    case lists
    case home
    case notes

    var title: String {
        switch self {
        case .lists: "Lists"
        case .home: "Home"
        case .notes: "Notes"
        }
    }
}

/// Lists pill · Logo button · Notes pill, floating under the chin with no panel.
/// Figma 24:1548 ("01 · Quick actions"), Float variants of the nav buttons.
struct QuickActionsRow: View {
    /// The button picked with ← → when Quick actions came from the keyboard.
    let focus: PanelScreen?
    let onPick: (PanelScreen) -> Void
    /// Called when the pointer first rests on a button.
    let onButtonHover: () -> Void

    var body: some View {
        HStack(spacing: QuickActionsMetrics.spacing) {
            ForEach(PanelScreen.allCases, id: \.self) { screen in
                Button { onPick(screen) } label: { label(for: screen) }
                    .buttonStyle(FocusableMarginButtonStyle(kind: kind(for: screen), isFocused: focus == screen))
                    .accessibilityLabel(screen.title)
                    .onHover {
                        if $0 {
                            onButtonHover()
                        }
                    }
            }
        }
        .frame(width: QuickActionsMetrics.rowSize.width, height: QuickActionsMetrics.rowSize.height)
    }

    private func kind(for screen: PanelScreen) -> MarginButtonKind {
        screen == .home ? .logo(context: .float) : .navPill(context: .float)
    }

    @ViewBuilder
    private func label(for screen: PanelScreen) -> some View {
        if screen == .home {
            // Placeholder until the Logo / Glyph asset lands (GGS-88).
            Image(systemName: "line.diagonal").font(.system(size: 18, weight: .bold))
        } else {
            Text(screen.title)
        }
    }
}

enum QuickActionsMetrics {
    /// Figma 29:2623 "Panel / Top Nav": 84 + 40 + 84 pt with 10 pt gaps.
    static let spacing: CGFloat = 10
    static let rowSize = CGSize(width: Size.navPillWidth * 2 + Size.logoButton + spacing * 2, height: Size.logoButton)
    /// Space between the chin and the row. Tighter than the 18 pt in Figma 24:1548, per
    /// review of the first build.
    static let gap: CGFloat = 8
    /// Hover hitbox around the row, and room for it to scale while it pops in.
    static let margin: CGFloat = 16
    /// How long the pointer rests on the notch before Quick actions show.
    static let hoverDelay: Duration = .milliseconds(500)
    /// How long hover-shown Quick actions stay after the pointer leaves, before and after
    /// the pointer has been on a button. Recorded in docs/decisions/0005.
    static let dismissGrace: Duration = .milliseconds(300)
    static let dismissGraceAfterButtonHover: Duration = .milliseconds(1500)
    /// Pop in: quick, with a little overshoot.
    static let showAnimation = Animation.spring(duration: 0.24, bounce: 0.12)
    /// Shrink back up into the chin.
    static let hideAnimation = Animation.easeIn(duration: 0.16)
}

/// `MarginButtonStyle`'s chrome, plus a keyboard focus that shows the Hover state.
private struct FocusableMarginButtonStyle: ButtonStyle {
    let kind: MarginButtonKind
    let isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        FocusableChrome(kind: kind, isFocused: isFocused, configuration: configuration)
    }
}

private struct FocusableChrome: View {
    let kind: MarginButtonKind
    let isFocused: Bool
    let configuration: ButtonStyleConfiguration
    @State private var isHovered = false

    private var state: InteractionState {
        if configuration.isPressed {
            return .pressed
        }
        return isHovered || isFocused ? .hover : .default
    }

    var body: some View {
        MarginButtonChrome(kind: kind, state: state) { configuration.label }
            .animation(configuration.isPressed ? .easeOut(duration: 0.06) : Motion.hover, value: state)
            .onHover { isHovered = $0 }
    }
}
