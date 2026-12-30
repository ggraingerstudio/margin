import SwiftUI

/// Interaction state of a control, matching the Figma variant property `State`.
public enum InteractionState: String, CaseIterable, Sendable {
    case `default` = "Default"
    case hover = "Hover"
    case pressed = "Pressed"
}

/// Where a nav control sits, matching the Figma variant property `Context`.
public enum ButtonContext: String, CaseIterable, Sendable {
    /// Inside the open panel.
    case panel = "Panel"
    /// Floating on the wallpaper (quick actions).
    case float = "Float"
}

/// The look of one button variant in one state.
public struct ButtonAppearance: Equatable, Sendable {
    public var background: ColorToken
    public var foreground: ColorToken
    public var border: ColorToken?
    public var borderWidth: CGFloat = 0
}

/// Margin's buttons, mirroring the Figma components "Button / Icon", "Button / Primary",
/// "Button / Nav Pill" and "Button / Logo (Home)" (Components page, node 45:41).
public enum MarginButtonKind: Hashable, Sendable {
    /// 28 pt square icon button (search, settings, back, more).
    case icon
    /// The icon button's colors around a word or two, 28 pt tall ("Connect", "Open").
    case secondary
    /// Highlighter primary action, 28 pt tall ("New list").
    case primary
    /// Global nav pill, 84 × 28 pt (Lists / Notes).
    case navPill(context: ButtonContext = .panel, selected: Bool = false)
    /// The 40 pt logo button in the middle of the nav; opens Home.
    case logo(context: ButtonContext = .panel, selected: Bool = false)

    var cornerRadius: CGFloat {
        if case .logo = self {
            return Size.radiusLogoButton
        }
        return Size.radiusMd
    }

    var textStyle: MarginTextStyle {
        switch self {
        case .icon, .logo: .body
        case .secondary: .small
        case .primary: .bodyStrong
        case let .navPill(_, selected): selected ? .pillStrong : .pill
        }
    }

    /// Colors and border for `state`, exactly as in the Figma variants.
    public func appearance(_ state: InteractionState) -> ButtonAppearance {
        switch self {
        case .icon, .secondary: Self.icon(state)
        case .primary: Self.primary(state)
        case let .navPill(context, selected): Self.navPill(context, selected: selected, state)
        case let .logo(context, selected): Self.logo(context, selected: selected, state)
        }
    }

    private static func icon(_ state: InteractionState) -> ButtonAppearance {
        switch state {
        case .default: ButtonAppearance(background: .bgRaised, foreground: .textPrimary)
        case .hover: ButtonAppearance(background: .stateHover, foreground: .textPrimary)
        case .pressed: pressedWithRule(.statePressed)
        }
    }

    private static func primary(_ state: InteractionState) -> ButtonAppearance {
        switch state {
        case .default: ButtonAppearance(background: .accentHighlighter, foreground: .bgInk)
        case .hover: ButtonAppearance(background: .accentHover, foreground: .bgInk)
        case .pressed: ButtonAppearance(background: .accentPressed, foreground: .bgInk)
        }
    }

    /// Selected pills look the same in both contexts; Figma only defines the Panel variant.
    private static func navPill(
        _ context: ButtonContext,
        selected: Bool,
        _ state: InteractionState
    ) -> ButtonAppearance {
        guard selected else {
            return unselected(context, state, panelDefaultForeground: .textMuted)
        }
        switch state {
        case .default: return ButtonAppearance(background: .textPrimary, foreground: .bgInk)
        case .hover: return ButtonAppearance(background: .stateSelectedHover, foreground: .bgInk)
        case .pressed: return ButtonAppearance(background: .stateSelectedPressed, foreground: .bgInk)
        }
    }

    /// Selected (Home showing) adds a 1.5 pt light ring; Figma only defines the Panel variant.
    private static func logo(_ context: ButtonContext, selected: Bool, _ state: InteractionState) -> ButtonAppearance {
        guard selected else {
            return unselected(context, state, panelDefaultForeground: .textPrimary)
        }
        let background: ColorToken = switch state {
        case .default: .bgRaised
        case .hover: .stateHover
        case .pressed: .statePressed
        }
        return ButtonAppearance(
            background: background,
            foreground: .textPrimary,
            border: .textPrimary,
            borderWidth: 1.5
        )
    }

    /// Unselected Nav Pill and Logo share their backgrounds; only the Panel default label color differs.
    private static func unselected(
        _ context: ButtonContext,
        _ state: InteractionState,
        panelDefaultForeground: ColorToken
    ) -> ButtonAppearance {
        switch (context, state) {
        case (.panel, .default): ButtonAppearance(background: .bgRaised, foreground: panelDefaultForeground)
        case (.panel, .hover): ButtonAppearance(background: .stateHover, foreground: .textPrimary)
        case (.panel, .pressed): pressedWithRule(.statePressed)
        case (.float, .default): ButtonAppearance(background: .bgNotch, foreground: .textPrimary)
        case (.float, .hover): ButtonAppearance(background: .bgRaised, foreground: .textPrimary)
        case (.float, .pressed): pressedWithRule(.bgInk)
        }
    }

    private static func pressedWithRule(_ background: ColorToken) -> ButtonAppearance {
        ButtonAppearance(background: background, foreground: .textPrimary, border: .borderRule, borderWidth: 1)
    }
}

/// The visual chrome of a Margin button in a given state. `MarginButtonStyle` uses it for live buttons,
/// and the token gallery uses it to show every state side by side.
public struct MarginButtonChrome<Label: View>: View {
    let kind: MarginButtonKind
    let state: InteractionState
    let label: Label
    @Environment(\.marginPalette) private var palette

    public init(kind: MarginButtonKind, state: InteractionState, @ViewBuilder label: () -> Label) {
        self.kind = kind
        self.state = state
        self.label = label()
    }

    public var body: some View {
        let look = kind.appearance(state)
        let shape = RoundedRectangle(cornerRadius: kind.cornerRadius, style: .continuous)
        sized(label.marginText(kind.textStyle).foregroundStyle(look.foreground.color))
            .background(shape.fill(background(look)))
            .overlay(shape.strokeBorder(look.border?.color ?? .clear, lineWidth: look.borderWidth))
            .contentShape(shape)
    }

    /// The primary button takes the accent chosen in Settings.
    private func background(_ look: ButtonAppearance) -> Color {
        guard kind == .primary else { return look.background.color }
        return switch state {
        case .default: palette.accentColor
        case .hover: palette.accentHover
        case .pressed: palette.accentPressed
        }
    }

    @ViewBuilder
    private func sized(_ content: some View) -> some View {
        switch kind {
        case .icon:
            content.frame(width: Size.buttonHeight, height: Size.buttonHeight)
        case .secondary:
            content
                .padding(.horizontal, 12)
                .frame(minWidth: Size.buttonHeight)
                .frame(height: Size.buttonHeight)
        case .primary:
            content
                .padding(.leading, 10)
                .padding(.trailing, 12)
                .frame(height: Size.buttonHeight)
        case .navPill:
            content.frame(width: Size.navPillWidth, height: Size.buttonHeight)
        case .logo:
            // The glyph sits inset 20% (24 pt in a 40 pt button).
            content
                .frame(width: Size.logoButton * 0.6, height: Size.logoButton * 0.6)
                .frame(width: Size.logoButton, height: Size.logoButton)
        }
    }
}

/// Button style for every Margin button. Hover eases in over 120 ms, press over 60 ms, and both
/// revert on mouse-out or release (spec § Keyboard, motion & states).
///
///     Button("Lists") { … }.buttonStyle(.margin(.navPill(selected: true)))
public struct MarginButtonStyle: ButtonStyle {
    let kind: MarginButtonKind

    public init(_ kind: MarginButtonKind) {
        self.kind = kind
    }

    public func makeBody(configuration: Configuration) -> some View {
        HoverTrackingButton(kind: kind, configuration: configuration)
    }
}

public extension ButtonStyle where Self == MarginButtonStyle {
    static func margin(_ kind: MarginButtonKind) -> MarginButtonStyle {
        MarginButtonStyle(kind)
    }
}

private struct HoverTrackingButton: View {
    let kind: MarginButtonKind
    let configuration: ButtonStyleConfiguration
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    private var state: InteractionState {
        guard isEnabled else { return .default }
        if configuration.isPressed {
            return .pressed
        }
        return isHovered ? .hover : .default
    }

    var body: some View {
        MarginButtonChrome(kind: kind, state: state) { configuration.label }
            .opacity(isEnabled ? 1 : 0.4)
            .animation(configuration.isPressed ? Motion.press : Motion.hover, value: state)
            .onHover { isHovered = $0 }
    }
}
