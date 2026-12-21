import SwiftUI

/// One of Margin's text styles from Figma ("Margin / Type"). The instances are generated from design/tokens.json.
public struct MarginTextStyle: Hashable, Sendable {
    public let family: MarginFontFamily
    public let weight: Double
    public let size: CGFloat
    /// Letter spacing in points (Figma "letter spacing").
    public let tracking: CGFloat
    /// Line height as a multiple of the font size (Figma 100% = 1.0).
    public let lineHeight: CGFloat

    public init(family: MarginFontFamily, weight: Double, size: CGFloat, tracking: CGFloat, lineHeight: CGFloat) {
        self.family = family
        self.weight = weight
        self.size = size
        self.tracking = tracking
        self.lineHeight = lineHeight
    }

    public var font: Font {
        MarginFonts.font(family, weight: weight, size: size)
    }
}

public extension MarginTextStyle {
    /// Counts, ages and key hints: "5 of 5", "2m". Figma has no named style for it yet.
    static let monoMeta = MarginTextStyle(family: .mono, weight: 500, size: 11, tracking: 0, lineHeight: 1)
    /// The text in a source badge ("from Claude"), not yet a named style either.
    static let badge = MarginTextStyle(family: .body, weight: 400, size: 11, tracking: 0, lineHeight: 1)
}

public extension View {
    /// Applies a Margin text style: font and letter spacing.
    func marginText(_ style: MarginTextStyle) -> some View {
        font(style.font).tracking(style.tracking)
    }
}

public extension ColorToken {
    var color: Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    /// "#RRGGBB"
    var hexString: String {
        String(format: "#%06X", hex)
    }
}
