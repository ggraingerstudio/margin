import AppKit
import MarginDesign
import MarginKit
import MarginStore
import Observation
import SwiftUI

/// A short message under the open panel: "Added to Personal · Tomorrow 9:00 · Undo".
struct Toast: Identifiable, Equatable {
    enum Icon {
        case check
        case undo
        case none
    }

    /// A button for something other than undoing a command.
    struct Action {
        let title: String
        let perform: @MainActor () -> Void
    }

    let id = UUID()
    var message: String
    /// The command its Undo button takes back. Nil hides the button.
    var undoes: CommandLog.Entry.ID?
    var icon = Icon.check
    /// Where a click on the toast goes: what was just made or added to. Nil when there's
    /// nothing to go to.
    var opens: PanelRoute?
    var action: Action?

    static func == (one: Toast, other: Toast) -> Bool {
        one.id == other.id
    }
}

/// Shows one toast at a time; a new one replaces the last.
@MainActor
@Observable
final class ToastModel {
    private(set) var current: Toast?
    @ObservationIgnored private var timer: Task<Void, Never>?

    func show(
        _ message: String,
        undoes entry: CommandLog.Entry.ID? = nil,
        icon: Toast.Icon = .check,
        opens route: PanelRoute? = nil,
        action: Toast.Action? = nil
    ) {
        withAnimation(ToastMotion.enter) {
            current = Toast(message: message, undoes: entry, icon: icon, opens: route, action: action)
        }
        let button = entry == nil ? action?.title : "Undo"
        VoiceOver.say(button.map { "\(message). \($0) is available" } ?? message)
        timer?.cancel()
        timer = Task { [weak self] in
            // Reaching Undo with VoiceOver takes longer than a glance and a click.
            try? await Task.sleep(for: .seconds(Motion.toastVisible * (VoiceOver.isOn ? 4 : 1)))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        timer?.cancel()
        withAnimation(ToastMotion.exit) { current = nil }
    }
}

/// The Figma "Toast" (52:7634).
struct ToastView: View {
    let toast: Toast
    let onUndo: (CommandLog.Entry.ID) -> Void
    let onOpen: (PanelRoute) -> Void
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ToastMetrics.radius, style: .continuous)
        HStack(spacing: 10) {
            switch toast.icon {
            case .check:
                Image(decorative: "icon-check")
                    .foregroundStyle(Color.Margin.statusOnline)
                    .accessibilityHidden(true)
            case .undo:
                Image(decorative: "icon-undo")
                    .foregroundStyle(Color.Margin.textMuted)
                    .accessibilityHidden(true)
            case .none:
                EmptyView()
            }
            Text(toast.message)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textPrimary)
                .lineLimit(1)
            if let entry = toast.undoes {
                Button("Undo") { onUndo(entry) }
                    .buttonStyle(ToastButtonStyle())
            } else if let action = toast.action {
                Button(action.title, action: action.perform)
                    .buttonStyle(ToastButtonStyle())
            }
        }
        .padding(.horizontal, 15)
        .frame(height: ToastMetrics.height)
        .background(shape.fill(Color.Margin.bgRaised))
        .background(shape.fill(Color.Margin.stateHover).opacity(isHovered ? 1 : 0))
        .overlay(shape.strokeBorder(Color.Margin.borderRule, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 16)
        .contentShape(shape)
        // A click anywhere but Undo goes to what the toast is about.
        .onTapGesture { toast.opens.map(onOpen) }
        .onHover { inside in
            guard toast.opens != nil else { return }
            withAnimation(Motion.hover) { isHovered = inside }
            if inside {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .onDisappear {
            if isHovered {
                NSCursor.pop()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Show") { toast.opens.map(onOpen) }
    }
}

private struct ToastButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration)
    }

    private struct Label: View {
        @Environment(\.marginPalette) private var palette
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        private var color: Color {
            if configuration.isPressed {
                return palette.accentPressed
            }
            return isHovered ? palette.accentHover : palette.accentColor
        }

        var body: some View {
            configuration.label
                .marginText(.bodyStrong)
                .foregroundStyle(color)
                // A taller target than the word, without moving anything.
                .frame(height: ToastMetrics.height)
                .contentShape(Rectangle())
                .animation(configuration.isPressed ? Motion.press : Motion.hover, value: color)
                .onHover { isHovered = $0 }
        }
    }
}

/// Rises 30 pt and grows from 85% while fading in; only fades on the way out
/// (docs/walkthrough, "Toast").
struct ToastTransition: Transition {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content, phase: TransitionPhase) -> some View {
        let isEntering = phase == .willAppear && !reduceMotion
        content
            .scaleEffect(isEntering ? 0.85 : 1)
            .offset(y: isEntering ? 30 : 0)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

enum ToastMotion {
    static let enter = Motion.pop
    static let exit = Animation.easeOut(duration: 0.18)
}

enum ToastMetrics {
    static let height: CGFloat = 40
    static let radius: CGFloat = 12
    /// Space between the panel and the toast (Figma 52:7420).
    static let gap: CGFloat = 18
    /// Clear window space kept under the open panel for the toast and its shadow.
    static let windowSpace: CGFloat = gap + height + 56
}
