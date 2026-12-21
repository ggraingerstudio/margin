import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Every list with its progress, Today first (Figma 25:1842). Templates join it with GGS-124.
struct ListsView: View {
    let lists: [ListProgress]
    let onOpen: (UUID) -> Void
    let onNewList: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                PageTitle(title: "Lists", detail: lists.count == 1 ? "1 list" : "\(lists.count) lists")
                Button(action: onNewList) {
                    HStack(spacing: 6) {
                        Image("icon-plus")
                        Text("New list")
                    }
                }
                .buttonStyle(.margin(.primary))
                .help("New list (⌘N)")
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("YOUR LISTS")
                    .marginText(.monoLabel)
                    .foregroundStyle(Color.Margin.textMuted)
                    .accessibilityLabel("Your lists")
                    .accessibilityAddTraits(.isHeader)
                    .frame(height: 13)
                    .padding(.top, 4)
                    .padding(.horizontal, 8)
                VStack(spacing: 8) {
                    ForEach(lists) { list in
                        Button { onOpen(list.id) } label: { ListCard(list: list) }
                            .buttonStyle(ListCardStyle())
                    }
                }
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .padding(.bottom, NotchMetrics.panelPadding)
    }
}

/// A page's heading with a line under it, filling the space between the buttons.
struct PageTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
                .frame(height: 19)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(height: 16)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ListCard: View {
    let list: ListProgress

    var body: some View {
        HStack(spacing: 12) {
            ProgressRing(value: list.fraction)
            VStack(alignment: .leading, spacing: 2) {
                Text(list.list.displayTitle)
                    .marginText(.bodyStrong)
                    .foregroundStyle(Color.Margin.textPrimary)
                    .frame(height: 18)
                Text(detail)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .frame(height: 16)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if list.overdue > 0 {
                Text("\(list.overdue) overdue")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.statusOverdue)
            }
            Text("\(list.done)/\(list.total)")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textSecondary)
                .accessibilityLabel("\(list.done) of \(list.total) done")
        }
        .padding(12)
        .accessibilityElement(children: .combine)
    }

    /// "Due Fri, Dec 4 · 4 open", "No dates · 14 open", "All done".
    private var detail: String {
        let open = list.total - list.done
        let count = list.total == 0 ? "Nothing here yet" : open == 0 ? "All done" : "\(open) open"
        if let due = list.list.dueLabel {
            return "\(due) · \(count)"
        }
        let isUndated = open > 0 && !list.hasDates && list.id != TaskList.todayID
        return isUndated ? "No dates · \(count)" : count
    }
}

/// How much of a list is done (Figma "Progress ring" 26:2176).
struct ProgressRing: View {
    let value: Double

    var body: some View {
        ZStack {
            Circle()
                .inset(by: 1.75)
                .stroke(Color.Margin.borderRule, lineWidth: 3.5)
            Circle()
                .inset(by: 1.75)
                .trim(from: 0, to: value)
                .stroke(Color.Margin.accentHighlighter, lineWidth: 3.5)
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

private struct ListCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Card(configuration: configuration)
    }

    private struct Card: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        private var background: Color {
            if configuration.isPressed {
                return Color.Margin.statePressed
            }
            return isHovered ? Color.Margin.bgRaised : Color.Margin.bgPanel
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
            configuration.label
                .background(background, in: shape)
                .contentShape(shape)
                .animation(configuration.isPressed ? Motion.press : Motion.hover, value: background)
                .onHover { isHovered = $0 }
        }
    }
}

extension ListProgress {
    var fraction: Double {
        total > 0 ? Double(done) / Double(total) : 0
    }
}

extension TaskList {
    /// The title with the emoji in front, if it has one.
    var displayTitle: String {
        [emoji, title].compactMap(\.self).joined(separator: " ")
    }

    /// "Due Fri, Dec 4".
    var dueLabel: String? {
        dueAt.map { "Due " + $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
    }
}
