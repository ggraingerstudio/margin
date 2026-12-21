import SwiftUI

/// The black body that grows out of the notch: square top corners flush with the top of the
/// screen, rounded bottom corners. Closed, it matches the hardware notch; open, it is the
/// panel. One shape for both, so open and close are a single spring.
struct PanelShape: Shape {
    var bottomRadius: CGFloat

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = min(bottomRadius, rect.width / 2, rect.height)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        // True arcs, so cards in the corners can sit concentric with them.
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX, y: rect.maxY),
            radius: radius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX, y: rect.minY),
            radius: radius
        )
        path.closeSubpath()
        return path
    }
}

/// The chin under the notch. Its top edge is full width and curves in at both shoulders
/// (concave corners) to a narrower, rounded body, so it reads as part of the notch.
struct ChinShape: Shape {
    /// How far each shoulder curves in from the top edge.
    var shoulder: CGFloat

    var animatableData: CGFloat {
        get { shoulder }
        set { shoulder = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = ChinEdge(shoulder: shoulder).path(in: rect)
        path.closeSubpath()
        return path
    }
}

/// The chin's outline without its top, where it meets the notch.
struct ChinEdge: Shape {
    var shoulder: CGFloat

    var animatableData: CGFloat {
        get { shoulder }
        set { shoulder = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let inset = min(shoulder, rect.width / 4)
        let bottomRadius = min(rect.height / 2, (rect.width - inset * 2) / 2)
        let left = rect.minX + inset
        let right = rect.maxX - inset

        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: right, y: rect.minY + inset), control: CGPoint(x: right, y: rect.minY))
        path.addLine(to: CGPoint(x: right, y: rect.maxY - bottomRadius))
        path.addQuadCurve(to: CGPoint(x: right - bottomRadius, y: rect.maxY), control: CGPoint(x: right, y: rect.maxY))
        path.addLine(to: CGPoint(x: left + bottomRadius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: left, y: rect.maxY - bottomRadius), control: CGPoint(x: left, y: rect.maxY))
        path.addLine(to: CGPoint(x: left, y: rect.minY + inset))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: left, y: rect.minY))
        return path
    }
}
