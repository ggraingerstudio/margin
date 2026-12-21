import SwiftUI

/// The Margin mark, from the Figma component "Logo / Glyph" (12 × 12 pt artboard).
/// Fill it with a foreground style; it scales to whatever frame it gets. Converted from the
/// SVG in design/logo-glyph.svg, so update both together.
public struct MarginGlyph: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 12
        let origin = CGPoint(x: rect.midX - 6 * scale, y: rect.midY - 6 * scale)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
        }

        var path = Path()
        path.move(to: pt(3.94372, 1.06467))
        path.addLine(to: pt(3.40387, 1.60453))
        path.addCurve(to: pt(3.13394, 1.71634), control1: pt(3.33228, 1.67612), control2: pt(3.23518, 1.71634))
        path.addCurve(to: pt(2.86401, 1.60453), control1: pt(3.0327, 1.71634), control2: pt(2.9356, 1.67612))
        path.addLine(to: pt(2.68406, 1.78448))
        path.addLine(to: pt(8.26259, 7.36301))
        path.addLine(to: pt(8.44254, 7.18306))
        path.addCurve(to: pt(8.33073, 6.91313), control1: pt(8.37095, 7.11147), control2: pt(8.33073, 7.01437))
        path.addCurve(to: pt(8.44254, 6.6432), control1: pt(8.33073, 6.81189), control2: pt(8.37095, 6.71479))
        path.addLine(to: pt(8.9824, 6.10334))
        path.addCurve(to: pt(9.31782, 5.29356), control1: pt(9.19716, 5.88857), control2: pt(9.31782, 5.59729))
        path.addCurve(to: pt(8.9824, 4.48377), control1: pt(9.31782, 4.98983), control2: pt(9.19716, 4.69854))
        path.addLine(to: pt(5.5633, 1.06467))
        path.addCurve(to: pt(4.75351, 0.729248), control1: pt(5.34853, 0.849904), control2: pt(5.05724, 0.729248))
        path.addCurve(to: pt(3.94372, 1.06467), control1: pt(4.44978, 0.729248), control2: pt(4.15849, 0.849904))
        path.closeSubpath()

        path.move(to: pt(7.72273, 10.6022))
        path.addLine(to: pt(8.26259, 10.0623))
        path.addCurve(to: pt(8.53251, 9.95049), control1: pt(8.33417, 9.99071), control2: pt(8.43127, 9.95049))
        path.addCurve(to: pt(8.80244, 10.0623), control1: pt(8.63376, 9.95049), control2: pt(8.73085, 9.99071))
        path.addLine(to: pt(8.9824, 9.88235))
        path.addLine(to: pt(3.40387, 4.30382))
        path.addLine(to: pt(3.22391, 4.48377))
        path.addCurve(to: pt(3.33572, 4.7537), control1: pt(3.2955, 4.55536), control2: pt(3.33572, 4.65246))
        path.addCurve(to: pt(3.22391, 5.02363), control1: pt(3.33572, 4.85494), control2: pt(3.2955, 4.95204))
        path.addLine(to: pt(2.68406, 5.56349))
        path.addCurve(to: pt(2.34863, 6.37327), control1: pt(2.46929, 5.77825), control2: pt(2.34863, 6.06954))
        path.addCurve(to: pt(2.68406, 7.18306), control1: pt(2.34863, 6.677), control2: pt(2.46929, 6.96829))
        path.addLine(to: pt(6.10316, 10.6022))
        path.addCurve(to: pt(6.91294, 10.9376), control1: pt(6.31792, 10.8169), control2: pt(6.60921, 10.9376))
        path.addCurve(to: pt(7.72273, 10.6022), control1: pt(7.21667, 10.9376), control2: pt(7.50796, 10.8169))
        path.closeSubpath()
        return path
    }
}
