import MarginDesign
import MarginKit
import SwiftUI

/// The top five tasks, the same ones as the notch dots, in the same order and colors.
struct UpNextCard: View {
    let dots: [ShownDot]
    /// The tickets they point to, by task.
    let links: [UUID: ItemLink]
    let refusals: RefusalModel
    /// Every task in Up next, including the ones past the top five.
    let total: Int
    /// The tracked list, which they come from.
    let list: TaskList?
    let onComplete: (Item) -> Void
    /// Opens the list a task is in.
    let onOpen: (Item) -> Void
    let onOpenList: () -> Void

    private var emptyHint: String {
        guard let list, list.id != TaskList.todayID else {
            return "Type anything above and press ↵. That's a todo."
        }
        return "Nothing left in \(list.title)."
    }

    var body: some View {
        HomeCard(title: "Up next", detail: total > 0 ? "\(min(total, UpNext.dotLimit)) of \(total)" : nil) {
            Button("\(list?.displayTitle ?? "Today") →", action: onOpenList)
                .buttonStyle(TextLinkStyle())
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .keyTarget(.trackedList, action: onOpenList)
                .padding(.horizontal, -6)
                .padding(.vertical, -3)
                .accessibilityLabel("Open \(list?.title ?? "Today")")
        } content: {
            if dots.isEmpty {
                HomeHint(text: emptyHint)
            }
            ForEach(dots) { dot in
                TodoRow(
                    dot: dot,
                    link: links[dot.id],
                    isBlocking: refusals.blockers.contains(dot.id),
                    onComplete: { onComplete(dot.item) },
                    onOpen: { onOpen(dot.item) }
                )
                    .keyTarget(.task(dot.id)) { onOpen(dot.item) }
                    .shakes(refusals.counts[dot.id] ?? 0)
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
    let link: ItemLink?
    /// In the way of the task above it, which was just refused.
    let isBlocking: Bool
    let onComplete: () -> Void
    /// Goes to it in its list.
    let onOpen: () -> Void
    @Environment(KeySelection.self) private var keys: KeySelection?

    private var item: Item {
        dot.item
    }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Button(action: onComplete) {
                    CheckboxIcon(name: dot.isFinishing ? "icon-checkbox-done" : "icon-checkbox", isBlocking: isBlocking)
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
                    .tip(item.text)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, onOpen)
                    .accessibilityHint("Opens it in its list")
            }
            Spacer(minLength: 0)
            if case let .mcp(app) = item.source {
                SourceBadge(app: app)
            }
            if let noteID = item.noteLine?.noteID {
                NoteBadge(noteID: noteID)
            }
            if let link {
                TicketChip(link: link)
            }
            if dot.tint == .ranked(.overdue) {
                Text("overdue")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.statusOverdue)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .contentShape(Rectangle())
        .onTapGesture { keys?.select(.task(dot.id)) }
        .accessibilityElement(children: .contain)
    }
}

/// Marks a task that a connected AI app added (Figma "Source Badge").
struct SourceBadge: View {
    let app: String

    var body: some View {
        HStack(spacing: 6) {
            Image(decorative: "icon-spark")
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

/// A checkbox, red-orange while it's what keeps another task from being done.
struct CheckboxIcon: View {
    let name: String
    let isBlocking: Bool

    var body: some View {
        Image(name)
            .overlay {
                Image(name)
                    .foregroundStyle(Color.Margin.statusOverdue)
                    .opacity(isBlocking ? 1 : 0)
            }
    }
}

struct CheckboxStyle: ButtonStyle {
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
