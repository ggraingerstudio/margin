import MarginDesign
import MarginKit
import SwiftUI

/// Lists pill · Logo button · Notes pill, floating under the chin with no panel.
/// Figma 24:1548 ("01 · Quick actions"), Float variants of the nav buttons.
struct QuickActionsRow: View {
    /// The button picked with ← → when Quick actions came from the keyboard.
    let focus: PanelSection?
    /// False while only the logo button shows: Lists and Notes hide behind it, then slide
    /// out sideways.
    let sidesOut: Bool
    /// Shared with the chin, so its mark travels down into the logo button.
    let glyphSpace: Namespace.ID
    let onPick: (PanelSection) -> Void
    /// Called when the pointer first rests on a button.
    let onButtonHover: () -> Void

    var body: some View {
        HStack(spacing: QuickActionsMetrics.spacing) {
            ForEach(PanelSection.quickActions, id: \.self) { screen in
                button(for: screen)
                    .offset(x: sidesOut ? 0 : tuck(screen))
                    .scaleEffect(sidesOut || screen == .home ? 1 : 0.5)
                    .opacity(sidesOut || screen == .home ? 1 : 0)
                    .zIndex(screen == .home ? 1 : 0)
            }
        }
        .frame(width: QuickActionsMetrics.rowSize.width, height: QuickActionsMetrics.rowSize.height)
    }

    private func button(for screen: PanelSection) -> some View {
        Button { onPick(screen) } label: { label(for: screen) }
            .buttonStyle(FocusableMarginButtonStyle(kind: kind(for: screen), isFocused: focus == screen))
            .accessibilityLabel(screen.title)
            .onHover {
                if $0 {
                    onButtonHover()
                }
            }
            .allowsHitTesting(sidesOut || screen == .home)
    }

    /// How far a side button moves to sit behind the logo button.
    private func tuck(_ screen: PanelSection) -> CGFloat {
        let distance = Size.navPillWidth / 2 + QuickActionsMetrics.spacing + Size.logoButton / 2
        switch screen {
        case .lists: return distance
        case .notes: return -distance
        default: return 0
        }
    }

    private func kind(for screen: PanelSection) -> MarginButtonKind {
        screen == .home ? .logo(context: .float) : .navPill(context: .float)
    }

    @ViewBuilder
    private func label(for screen: PanelSection) -> some View {
        if screen == .home {
            MarginGlyph()
                .fill(Color.Margin.textPrimary)
                .matchedGeometryEffect(id: GlyphID.mark, in: glyphSpace)
        } else {
            Text(screen.title)
        }
    }
}

/// Quick actions grow out of the chin and shrink back into it. When the panel opens they
/// fade into the nav row's buttons instead, which sit slightly lower.
///
/// Reads the model as it runs, because SwiftUI keeps the transition a view was inserted with.
struct QuickActionsTransition: Transition {
    let model: NotchModel

    func body(content: Content, phase: TransitionPhase) -> some View {
        let isHidden = !phase.isIdentity
        let becomesNavRow = model.quickActionsBecomeNavRow
        let hiddenOffset = becomesNavRow
            ? (Size.navRowHeight - QuickActionsMetrics.rowSize.height) / 2 - QuickActionsMetrics.gap
            : -QuickActionsMetrics.gap - QuickActionsMetrics.rowSize.height / 2
        content
            .scaleEffect(isHidden && !becomesNavRow ? 0.3 : 1, anchor: .top)
            .offset(y: isHidden ? hiddenOffset : 0)
            .opacity(isHidden ? 0 : 1)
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
    /// The logo button drops out of the chin: quick, with a little overshoot.
    static let showAnimation = Animation.spring(duration: 0.24, bounce: 0.12)
    /// Lists and Notes start sliding out this long after the logo button.
    static let sidesDelay: Duration = .milliseconds(80)
    /// Lists and Notes slide out sideways from behind the logo button.
    static let sidesOutAnimation = Animation.spring(duration: 0.22, bounce: 0.15)
    /// Lists and Notes tuck back behind the logo button before it retracts.
    static let sidesInAnimation = Animation.easeIn(duration: 0.1)
    /// The logo button shrinks back up into the chin.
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
