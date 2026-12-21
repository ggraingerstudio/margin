import MarginDesign
import MarginKit
import SwiftUI

/// The top five tasks, the same ones as the notch dots, in the same order and colors.
struct UpNextCard: View {
    let tasks: [RankedTask]
    /// Every task in Up next, including the ones past the top five.
    let total: Int
    let onComplete: (Item) -> Void
    let onOpenToday: () -> Void

    var body: some View {
        HomeCard(title: "Up next", detail: total > 0 ? "\(tasks.count) of \(total)" : nil) {
            Button("Today →", action: onOpenToday)
                .buttonStyle(TextLinkStyle())
                .accessibilityLabel("Open Today")
        } content: {
            if tasks.isEmpty {
                HomeHint(text: "Type anything above and press ↵. That's a todo.")
            }
            ForEach(tasks) { task in
                TodoRow(task: task) { onComplete(task.item) }
                    .transition(.opacity)
            }
        }
    }
}

/// One task: checkbox, dot, text, and who added it or that it's late (Figma "Todo Row").
struct TodoRow: View {
    let task: RankedTask
    let onComplete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Button(action: onComplete) { Image("icon-checkbox") }
                    .buttonStyle(CheckboxStyle())
                    .accessibilityLabel("Complete \(task.item.text)")
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
                Text(task.item.text)
                    .marginText(.body)
                    .foregroundStyle(Color.Margin.textPrimary)
                    .lineLimit(1)
                    .help(task.item.text)
            }
            Spacer(minLength: 0)
            if case let .mcp(app) = task.item.source {
                SourceBadge(app: app)
            }
            if task.dot == .overdue {
                Text("overdue")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.statusOverdue)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .accessibilityElement(children: .contain)
    }

    private var dotColor: Color {
        switch task.dot {
        case .overdue: Color.Margin.statusOverdue
        case .next: Color.Margin.accentHighlighter
        case .later: Color.Margin.textDim
        }
    }
}

/// Marks a task that a connected AI app added (Figma "Source Badge").
struct SourceBadge: View {
    let app: String

    var body: some View {
        HStack(spacing: 6) {
            Image("icon-spark")
                .accessibilityHidden(true)
            Text("from \(app)")
                .marginText(.badge)
                .lineLimit(1)
        }
        .foregroundStyle(Color.Margin.textMuted)
        .padding(.horizontal, 9)
        .frame(height: 20)
        .overlay(Capsule().strokeBorder(Color.Margin.borderRule))
    }
}

private struct CheckboxStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverColor(rest: Color.Margin.textMuted, configuration: configuration)
            // A bigger target than the 16 pt box, without moving anything.
            .padding(9)
            .contentShape(Rectangle())
            .padding(-9)
    }
}

/// Quiet text that brightens on hover.
struct TextLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverColor(rest: Color.Margin.textMuted, configuration: configuration)
            .marginText(.small)
    }
}

private struct HoverColor: View {
    let rest: Color
    let configuration: ButtonStyleConfiguration
    @State private var isHovered = false

    var body: some View {
        let isLit = isHovered || configuration.isPressed
        configuration.label
            .foregroundStyle(isLit ? Color.Margin.textPrimary : rest)
            .animation(Motion.hover, value: isLit)
            .onHover { isHovered = $0 }
    }
}
