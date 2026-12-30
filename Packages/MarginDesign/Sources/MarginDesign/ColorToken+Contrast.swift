import AppKit
import SwiftUI

public extension ColorToken {
    /// The color, which changes by itself while Increase Contrast is on in System Settings.
    var color: Color {
        guard let highContrastHex else { return Color(hex: hex) }
        let normal = NSColor(Color(hex: hex))
        let high = NSColor(Color(hex: highContrastHex))
        return Color(nsColor: NSColor(name: nil) { appearance in
            Self.isHighContrast(appearance) ? high : normal
        })
    }

    /// What the quieter colors turn into with Increase Contrast. Text gets at least 7 to 1 on
    /// every background it sits on, and lines at least 3 to 1. Nil keeps the color.
    ///
    /// Not in Figma, which only has the normal set.
    var highContrastHex: UInt32? {
        switch self {
        case .textPrimary: 0xFFFFFF
        case .textSecondary: 0xE6E6EB
        case .textMuted: 0xD0D0D6
        case .textDim: 0xBEBEC6
        case .borderRule: 0x7C7C88
        case .statusOverdue: 0xFF9A82
        default: nil
        }
    }

    private static func isHighContrast(_ appearance: NSAppearance) -> Bool {
        let high: [NSAppearance.Name] = [.accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]
        return appearance.bestMatch(from: [.aqua, .darkAqua] + high).map(high.contains) ?? false
    }
}

public extension ColorToken {
    /// WCAG contrast between two colors, from 1 to 21.
    static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let lights = [luminance(first), luminance(second)].sorted()
        return (lights[1] + 0.05) / (lights[0] + 0.05)
    }

    private static func luminance(_ hex: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
}
