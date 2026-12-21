import AppKit
import MarginDesign
import MarginStore
import Observation
import SwiftUI

/// A short message under the open panel: "Added to Personal · Tomorrow 9:00 · Undo".
struct Toast: Identifiable, Equatable {
    let id = UUID()
    var message: String
    /// The command its Undo button takes back. Nil hides the button.
    var undoes: CommandLog.Entry.ID?
}

/// Shows one toast at a time; a new one replaces the last.
@MainActor
@Observable
final class ToastModel {
    private(set) var current: Toast?
    @ObservationIgnored private var timer: Task<Void, Never>?

    func show(_ message: String, undoes entry: CommandLog.Entry.ID? = nil) {
        withAnimation(ToastMotion.enter) { current = Toast(message: message, undoes: entry) }
        AccessibilityNotification.Announcement(message).post()
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Motion.toastVisible))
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

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ToastMetrics.radius, style: .continuous)
        HStack(spacing: 10) {
            Image("icon-check")
                .foregroundStyle(Color.Margin.statusOnline)
                .accessibilityHidden(true)
            Text(toast.message)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textPrimary)
                .lineLimit(1)
            if let entry = toast.undoes {
                Button("Undo") { onUndo(entry) }
                    .buttonStyle(ToastButtonStyle())
            }
        }
        .padding(.horizontal, 15)
        .frame(height: ToastMetrics.height)
        .background(shape.fill(Color.Margin.bgRaised))
        .overlay(shape.strokeBorder(Color.Margin.borderRule, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 16)
        .accessibilityElement(children: .contain)
    }
}

private struct ToastButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration)
    }

    private struct Label: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        private var color: Color {
            if configuration.isPressed {
                return Color.Margin.accentPressed
            }
            return isHovered ? Color.Margin.accentHover : Color.Margin.accentHighlighter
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

#if DEBUG
    extension PanelController {
        /// Adds a real task and shows its toast, until capture does this (GGS-109).
        func demoToast() {
            Task {
                try await Task.sleep(for: .seconds(1))
                let entry = try await commands.perform(.add(NewItem(text: "Call dentist"), to: Placement()))
                model.toasts.show("Added to Today · Tomorrow 9:00", undoes: entry?.id)
            }
        }
    }
#endif
