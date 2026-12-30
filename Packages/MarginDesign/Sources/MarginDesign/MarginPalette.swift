import SwiftUI

/// The accent colors Settings offers (spec: Settings → Appearance). Yellow, "Highlighter", is
/// the Figma token and the default; the others are picked to read as well on the black panel.
public enum MarginAccent: String, CaseIterable, Identifiable, Sendable {
    case yellow
    case orange
    case pink
    case purple
    case blue
    case green

    public var id: String {
        rawValue
    }

    public var title: String {
        rawValue.capitalized
    }

    /// Default, hover and pressed, as 0xRRGGBB.
    var hexes: (UInt32, UInt32, UInt32) { // swiftlint:disable:this large_tuple
        switch self {
        case .yellow: (ColorToken.accentHighlighter.hex, ColorToken.accentHover.hex, ColorToken.accentPressed.hex)
        case .orange: (0xFFA24A, 0xFFBA75, 0xE58B33)
        case .pink: (0xFF7EB6, 0xFF9FC9, 0xE5679F)
        case .purple: (0xB592FF, 0xC9AEFF, 0x9B78E6)
        case .blue: (0x62B4FF, 0x88C7FF, 0x4C9BE3)
        case .green: (0x63E2A4, 0x8AEBBB, 0x4CC98C)
        }
    }
}

/// The colors that Settings can change: the accent, and Colorless, which turns every color
/// into greys. Views read it from the environment (`@Environment(\.marginPalette)`), so a
/// change in Settings repaints everything at once.
public struct MarginPalette: Equatable, Sendable {
    public var accent: MarginAccent
    /// Everything in greys, dots included; the dots then tell apart by line weight.
    public var isColorless: Bool
    /// Settings → Notch → Dot color: Line. The dots tell apart by line weight instead of color
    /// (Figma 410:3174): overdue solid, next a thick ring, later a thin ring.
    public var prefersLineDots: Bool

    public init(accent: MarginAccent = .yellow, isColorless: Bool = false, prefersLineDots: Bool = false) {
        self.accent = accent
        self.isColorless = isColorless
        self.prefersLineDots = prefersLineDots
    }

    /// Colorless always draws the dots as lines.
    public var drawsLineDots: Bool {
        isColorless || prefersLineDots
    }

    public static let standard = MarginPalette()

    /// Buttons, focus rings, progress, the next dot.
    public var accentColor: Color {
        isColorless ? Color.Margin.textPrimary : Color(hex: accent.hexes.0)
    }

    public var accentHover: Color {
        isColorless ? Color.Margin.stateSelectedHover : Color(hex: accent.hexes.1)
    }

    public var accentPressed: Color {
        isColorless ? Color.Margin.stateSelectedPressed : Color(hex: accent.hexes.2)
    }

    /// Red pen for overdue; white in Colorless, where the word "overdue" carries it.
    public var overdue: Color {
        isColorless ? Color.Margin.textPrimary : Color.Margin.statusOverdue
    }

    /// Green for done and "connected".
    public var done: Color {
        isColorless ? Color.Margin.textSecondary : Color.Margin.statusOnline
    }
}

public extension EnvironmentValues {
    @Entry var marginPalette: MarginPalette = .standard
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
