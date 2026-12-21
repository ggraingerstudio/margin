import MarginDesign
import MarginKit
import SwiftUI

/// A task in a list: checkbox, its notch dot if it has one, text, and when it's due.
struct ListTaskRow: View {
    let item: Item
    /// Nil when the task isn't in the top five.
    let dot: ShownDot?
    let onToggle: () -> Void
    @State private var isHovered = false

    private var isFinishing: Bool {
        dot?.isFinishing ?? false
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Button(action: onToggle) { Image(checkbox) }
                    .buttonStyle(CheckboxStyle())
                    .accessibilityLabel(item.state == .open ? "Complete \(item.text)" : "Reopen \(item.text)")
                if let dot {
                    RowDot(dot: dot)
                }
                Text(item.text)
                    .marginText(.body)
                    .strikethrough(isFinishing)
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .help(item.text)
            }
            Spacer(minLength: 0)
            if case let .mcp(app) = item.source, item.state == .open {
                SourceBadge(app: app)
            }
            meta
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(
            isHovered ? Color.Margin.bgPanel : .clear,
            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        )
        .animation(Motion.hover, value: isHovered)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
    }

    private var checkbox: String {
        switch item.state {
        case .open: "icon-checkbox"
        case .done: "icon-checkbox-done"
        case .skipped: "icon-checkbox-skipped"
        }
    }

    private var textColor: Color {
        switch item.state {
        case .open: Color.Margin.textPrimary
        case .done: Color.Margin.textDim
        case .skipped: Color.Margin.textMuted
        }
    }

    @ViewBuilder
    private var meta: some View {
        if item.state == .skipped {
            Text("skipped")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
        } else if item.state == .open, let due = item.due {
            let isOverdue = due.isOverdue(now: Date(), calendar: .autoupdatingCurrent)
            Text(isOverdue ? "overdue" : DateLabels.due(
                due,
                now: Date(),
                calendar: .autoupdatingCurrent,
                locale: .autoupdatingCurrent
            ))
            .marginText(.monoMeta)
            .foregroundStyle(isOverdue ? Color.Margin.statusOverdue : Color.Margin.textDim)
        }
    }
}

/// A `##` heading with how much under it is done. Folding comes with GGS-112.
struct SectionRow: View {
    let title: String
    let count: (done: Int, total: Int)

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .marginText(.bodyStrong)
                .foregroundStyle(Color.Margin.textPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Text("\(count.done)/\(count.total)")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
        }
        .padding(.horizontal, 8)
        .frame(height: 36)
    }
}

/// The thin lines that show which lines belong together.
struct NestLines: View {
    let depth: Int

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(0 ..< depth, id: \.self) { level in
                Rectangle()
                    .fill(Color.Margin.borderRule)
                    .frame(width: 1)
                    .offset(x: CGFloat(level) * ListMetrics.indent + ListMetrics.nestLine)
            }
        }
        .frame(maxHeight: .infinity)
    }
}
