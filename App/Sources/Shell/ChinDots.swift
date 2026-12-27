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
    @Environment(\.marginPalette) private var palette

    var body: some View {
        shape
            .frame(width: ChinDotMetrics.size, height: ChinDotMetrics.size)
            .shadow(
                color: palette.done.opacity(dot.glow * 0.9),
                radius: DotMotion.glowRadius / 2
            )
    }
}

/// The ring that spreads from a finished dot as it pops.
private struct DotRing: View {
    @Environment(\.marginPalette) private var palette
    let dot: ShownDot

    var body: some View {
        Circle()
            .stroke(palette.done, lineWidth: 1)
            .frame(width: ChinDotMetrics.size, height: ChinDotMetrics.size)
            .scaleEffect(dot.ringScale)
            .opacity(dot.ringOpacity)
    }
}

extension DotView {
    /// Colored, or with Line dots: overdue solid, next a thick ring, later a thin ring, all white.
    @ViewBuilder
    private var shape: some View {
        if palette.drawsLineDots, let ring = dot.tint.ringWidth {
            Circle()
                .strokeBorder(Color.Margin.textPrimary.opacity(dot.tint.isDimmed ? 0.3 : 1), lineWidth: ring)
        } else if palette.drawsLineDots {
            Circle().fill(Color.Margin.textPrimary)
        } else {
            Circle().fill(dot.tint.color(palette))
        }
    }
}

private extension ShownDot.Tint {
    /// Line dots: nil draws a solid dot.
    var ringWidth: CGFloat? {
        switch self {
        case .ranked(.overdue), .done: nil
        case .ranked(.next): 2
        case .ranked(.later), .dimmed: 1
        }
    }

    var isDimmed: Bool {
        if case .dimmed = self {
            return true
        }
        return false
    }

    func color(_ palette: MarginPalette) -> Color {
        switch self {
        case .ranked(.overdue): palette.overdue
        case .ranked(.next): palette.accentColor
        case .ranked(.later): Color.Margin.textDim
        case .done: palette.done
        case .dimmed: Color.Margin.borderRule
        }
    }
}

/// Taken from the motion frames (Figma 33:2425), which draw the chin at 1.7× our size.
enum ChinDotMetrics {
    static let size: CGFloat = 6
    /// Center to center.
    static let pitch: CGFloat = 10.5
}
