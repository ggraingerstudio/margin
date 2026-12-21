import MarginDesign
import MarginKit
import SwiftUI

/// The top five tasks, the same ones as the notch dots, in the same order and colors.
struct UpNextCard: View {
    let dots: [ShownDot]
    /// Every task in Up next, including the ones past the top five.
    let total: Int
    let onComplete: (Item) -> Void
    let onOpenToday: () -> Void

    var body: some View {
        HomeCard(title: "Up next", detail: total > 0 ? "\(min(total, UpNext.dotLimit)) of \(total)" : nil) {
            Button("Today →", action: onOpenToday)
                .buttonStyle(TextLinkStyle())
                .accessibilityLabel("Open Today")
        } content: {
            if dots.isEmpty {
                HomeHint(text: "Type anything above and press ↵. That's a todo.")
            }
            ForEach(dots) { dot in
                TodoRow(dot: dot) { onComplete(dot.item) }
                    // Gone before the row below slides over it.
                    .transition(.asymmetric(
                        insertion: .opacity,
                        removal: .opacity.animation(.easeOut(duration: 0.1))
                    ))
            }
        }
    }
}

/// One task: checkbox, dot, text, and who added it or that it's late (Figma "Todo Row").
/// Checked off, it's struck through until its dot has popped.
struct TodoRow: View {
    let dot: ShownDot
    let onComplete: () -> Void

    private var item: Item {
        dot.item
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Button(action: onComplete) {
                    if dot.isFinishing {
                        CheckedBox()
                    } else {
                        Image("icon-checkbox")
                    }
                }
                .buttonStyle(CheckboxStyle())
                .allowsHitTesting(!dot.isFinishing)
                .accessibilityLabel("Complete \(item.text)")
                RowDot(dot: dot)
                Text(item.text)
                    .marginText(.body)
                    .strikethrough(dot.isFinishing)
                    .foregroundStyle(dot.isFinishing ? Color.Margin.textDim : Color.Margin.textPrimary)
                    .lineLimit(1)
                    .help(item.text)
            }
            Spacer(minLength: 0)
            if case let .mcp(app) = item.source {
                SourceBadge(app: app)
            }
            if dot.tint == .ranked(.overdue) {
                Text("overdue")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.statusOverdue)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .accessibilityElement(children: .contain)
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

/// A checked checkbox (Figma "Checkbox", done).
private struct CheckedBox: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.Margin.accentHighlighter)
            .frame(width: 14, height: 14)
            .overlay {
                Image("icon-check")
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: 12, height: 12)
                    .foregroundStyle(Color.Margin.bgNotch)
            }
            .frame(width: 16, height: 16)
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
