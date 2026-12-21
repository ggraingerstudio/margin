import MarginDesign
import MarginKit
import SwiftUI

/// One dot per task in the top five of Up next, centered in the chin (Figma "Notch / Dot").
struct ChinDots: View {
    let dots: [ShownDot]
    /// False before launch finishes and while quitting.
    let isOut: Bool

    var body: some View {
        ZStack {
            ForEach(Array(dots.enumerated()), id: \.element.id) { index, dot in
                DotView(dot: dot)
                    .scaleEffect(dot.scale)
                    .opacity(dot.opacity)
                    .background { DotRing(dot: dot) }
                    .scaleEffect(isOut ? 1 : 0)
                    // One at a time at launch; all together on the way out.
                    .transaction(value: isOut) { transaction in
                        if isOut {
                            transaction.animation = transaction.animation?.delay(Double(index) * DotMotion.stagger)
                        }
                    }
                    .offset(x: dot.slot * ChinDotMetrics.pitch + dot.offset.width, y: dot.offset.height)
                    // The animator fades dots in and out itself.
                    .transition(.identity)
            }
        }
    }

    /// The chin for `count` dots: the logo's width up to 3 dots, then wider for 4 and 5.
    static func chinWidth(dots count: Int) -> CGFloat {
        let extra = CGFloat(min(max(count - 3, 0), 2)) / 2
        return Size.chinWidthLogo + (Size.chinWidthMax - Size.chinWidthLogo) * extra
    }

    /// "3 tasks, 1 overdue", for VoiceOver.
    static func summary(_ tasks: [RankedTask], total: Int) -> String {
        guard total > 0 else { return "No tasks" }
        let overdue = tasks.count { $0.dot == .overdue }
        return (total == 1 ? "1 task" : "\(total) tasks") + (overdue > 0 ? ", \(overdue) overdue" : "")
    }
}

/// The dot beside a task's row: the same color as its notch dot, and it pops with it.
struct RowDot: View {
    let dot: ShownDot

    var body: some View {
        DotView(dot: dot)
            .scaleEffect(dot.isFinishing ? dot.scale : 1)
            .opacity(dot.isFinishing ? dot.opacity : 1)
            .background { DotRing(dot: dot) }
            .accessibilityHidden(true)
    }
}

private struct DotView: View {
    let dot: ShownDot

    var body: some View {
        Circle()
            .fill(dot.tint.color.opacity(dot.tint.isHollow ? 0 : 1))
            .overlay {
                Circle()
                    .strokeBorder(dot.tint.color, lineWidth: ChinDotMetrics.hollowLine)
                    .opacity(dot.tint.isHollow ? 1 : 0)
            }
            .frame(width: ChinDotMetrics.size, height: ChinDotMetrics.size)
            .shadow(
                color: Color.Margin.statusOnline.opacity(dot.glow * 0.9),
                radius: DotMotion.glowRadius / 2
            )
    }
}

/// The ring that spreads from a finished dot as it pops.
private struct DotRing: View {
    let dot: ShownDot

    var body: some View {
        Circle()
            .stroke(Color.Margin.statusOnline, lineWidth: 1)
            .frame(width: ChinDotMetrics.size, height: ChinDotMetrics.size)
            .scaleEffect(dot.ringScale)
            .opacity(dot.ringOpacity)
    }
}

private extension ShownDot.Tint {
    var color: Color {
        switch self {
        case .ranked(.overdue): Color.Margin.statusOverdue
        case .ranked(.next), .ranked(.nextSubtask): Color.Margin.accentHighlighter
        case .ranked(.later): Color.Margin.textDim
        case .done: Color.Margin.statusOnline
        case .dimmed: Color.Margin.borderRule
        }
    }

    var isHollow: Bool {
        self == .ranked(.nextSubtask)
    }
}

/// Taken from the motion frames (Figma 33:2425), which draw the chin at 1.7× our size.
enum ChinDotMetrics {
    static let size: CGFloat = 6
    static let hollowLine: CGFloat = 1.25
    /// Center to center.
    static let pitch: CGFloat = 10.5
}
