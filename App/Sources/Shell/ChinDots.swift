import MarginDesign
import MarginKit
import SwiftUI

/// One dot per task in the top five of Up next, centered in the chin (Figma "Notch / Dot").
///
/// Each dot belongs to its task, so when the order changes the dots slide to their new places.
/// The full choreography (motion frames A–M) comes with GGS-121.
struct ChinDots: View {
    let tasks: [RankedTask]

    var body: some View {
        ZStack {
            ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                Circle()
                    .fill(task.dot.color)
                    .frame(width: ChinDotMetrics.size, height: ChinDotMetrics.size)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
                    .offset(x: (CGFloat(index) - CGFloat(tasks.count - 1) / 2) * ChinDotMetrics.pitch)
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

extension RankedTask.Dot {
    /// The same color in the notch and beside the task's row.
    var color: Color {
        switch self {
        case .overdue: Color.Margin.statusOverdue
        case .next: Color.Margin.accentHighlighter
        case .later: Color.Margin.textDim
        }
    }
}

/// Taken from the motion frames (Figma 33:2425), which draw the chin at 1.7× our size.
enum ChinDotMetrics {
    static let size: CGFloat = 6
    /// Center to center.
    static let pitch: CGFloat = 10.5
}
