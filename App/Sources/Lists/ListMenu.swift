import AppKit
import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// What ••• offers for a list: track it in the notch, rename it, and, off on its own, delete it.
///
/// Drawn inside the panel because a macOS menu can't hold a button you press and hold.
struct ListMenu: View {
    let list: TaskList
    let isTracked: Bool
    let onTrack: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    private var isToday: Bool {
        list.id == TaskList.todayID
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ListMenuMetrics.radius, style: .continuous)
        VStack(spacing: 0) {
            Button(action: onTrack) {
                HStack(spacing: 8) {
                    // Something is always tracked, so Today can't be turned off, only replaced.
                    Text(!isTracked ? "Track in notch" : isToday ? "Tracked in notch" : "Stop tracking")
                    Spacer(minLength: 0)
                    if isTracked {
                        TrackedDot()
                    }
                }
            }
            .buttonStyle(ListMenuRowStyle())
            .disabled(isTracked && isToday)
            if !isToday {
                Button("Rename", action: onRename)
                    .buttonStyle(ListMenuRowStyle())
                Rectangle()
                    .fill(Color.Margin.borderRule)
                    .frame(height: 1)
                    .padding(.vertical, ListMenuMetrics.padding)
                    .padding(.horizontal, -ListMenuMetrics.padding)
                HoldToDelete(name: list.title, onDelete: onDelete)
            }
        }
        .padding(ListMenuMetrics.padding)
        .frame(width: ListMenuMetrics.width)
        .background(shape.fill(Color.Margin.bgRaised))
        .overlay(shape.strokeBorder(Color.Margin.borderRule, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(list.title) options")
        .accessibilityAddTraits(.isModal)
    }

    static func height(for list: UUID) -> CGFloat {
        let row = ListMenuMetrics.rowHeight
        let padding = ListMenuMetrics.padding
        return list == TaskList.todayID ? row + padding * 2 : row * 3 + 1 + padding * 4
    }
}

/// Fills up while it's pressed and deletes when it's full. Letting go early lets it drain.
private struct HoldToDelete: View {
    let name: String
    let onDelete: () -> Void
    @State private var progress: CGFloat = 0
    @State private var isPressing = false
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        Text(isPressing ? "Keep holding…" : "Hold to delete")
            .marginText(.body)
            .foregroundStyle(Color.Margin.statusOverdue)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: ListMenuMetrics.rowHeight)
            .background {
                ZStack(alignment: .leading) {
                    isHovered ? Color.Margin.stateHover : .clear
                    Color.Margin.statusOverdue
                        .opacity(0.35)
                        .scaleEffect(x: progress, anchor: .leading)
                }
                .clipShape(shape)
            }
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .animation(Motion.hover, value: isHovered)
            .onLongPressGesture(minimumDuration: ListMenuMetrics.holdTime, maximumDistance: 40) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                onDelete()
            } onPressingChanged: { pressing in
                isPressing = pressing
                withAnimation(pressing ? .linear(duration: ListMenuMetrics.holdTime) : .easeOut(duration: 0.2)) {
                    progress = pressing ? 1 : 0
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Delete \(name)")
            .accessibilityAddTraits(.isButton)
            // Holding is awkward with VoiceOver, and Undo still brings the list back.
            .accessibilityAction(.default, onDelete)
    }
}

private struct ListMenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        private var background: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed {
                return Color.Margin.statePressed
            }
            return isHovered ? Color.Margin.stateHover : .clear
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
            configuration.label
                .marginText(.body)
                .foregroundStyle(isEnabled ? Color.Margin.textPrimary : Color.Margin.textMuted)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: ListMenuMetrics.rowHeight)
                .background(background, in: shape)
                .contentShape(shape)
                .animation(configuration.isPressed ? Motion.press : Motion.hover, value: background)
                .onHover { isHovered = $0 }
        }
    }
}

/// Marks the tracked list, in the color of the next task's dot.
struct TrackedDot: View {
    var body: some View {
        Circle()
            .fill(Color.Margin.accentHighlighter)
            .frame(width: ChinDotMetrics.size, height: ChinDotMetrics.size)
            .accessibilityHidden(true)
    }
}

// MARK: - Where it goes

/// The ••• button whose menu is open.
struct ListMenuAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Opens the list's menu from this button.
    func listMenuAnchor(isOpen: Bool) -> some View {
        anchorPreference(key: ListMenuAnchor.self, value: .bounds) { isOpen ? $0 : nil }
    }
}

/// The open menu, over the whole panel so the screen's scrolling can't crop it. It hangs under
/// its button, or above it near the bottom. A click anywhere else closes it.
struct ListMenuOverlay: View {
    let anchor: Anchor<CGRect>?
    let lists: ListsModel

    var body: some View {
        GeometryReader { proxy in
            if let anchor, let list = lists.menuList {
                let button = proxy[anchor]
                let height = ListMenu.height(for: list.id)
                let fitsBelow = button.maxY + ListMenuMetrics.gap + height + ListMenuMetrics.gap <= proxy.size.height
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { lists.closeMenu() }
                    .accessibilityHidden(true)
                ListMenu(
                    list: list,
                    isTracked: lists.trackedID == list.id,
                    onTrack: { lists.toggleTracking(list) },
                    onRename: { lists.startRenaming(list) },
                    onDelete: { lists.delete(list) }
                )
                .offset(
                    x: button.maxX - ListMenuMetrics.width,
                    y: fitsBelow ? button.maxY + ListMenuMetrics.gap : button.minY - ListMenuMetrics.gap - height
                )
                .transition(.opacity)
            }
        }
    }
}

enum ListMenuMetrics {
    static let width: CGFloat = 184
    static let rowHeight: CGFloat = 32
    static let padding: CGFloat = 5
    static let radius: CGFloat = 12
    static let gap: CGFloat = 6
    /// Long enough not to happen by accident.
    static let holdTime: TimeInterval = 0.9
}
