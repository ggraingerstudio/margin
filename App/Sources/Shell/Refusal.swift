import MarginDesign
import Observation
import SwiftUI

/// Tasks that were just refused because others under them aren't done.
@MainActor
@Observable
final class RefusalModel {
    /// How many times each task has been refused. A row shakes when its number goes up.
    private(set) var counts: [UUID: Int] = [:]
    /// The unfinished tasks in the way, which light up for a moment.
    private(set) var blockers: Set<UUID> = []
    @ObservationIgnored private var fade: Task<Void, Never>?

    func refuse(_ id: UUID, blockers open: [UUID]) {
        counts[id, default: 0] += 1
        withAnimation(Motion.hover) { blockers = Set(open) }
        fade?.cancel()
        fade = Task {
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.4)) { blockers = [] }
        }
    }

    static func message(blockers count: Int) -> String {
        count == 1 ? "Finish the task under it first" : "Finish the \(count) tasks under it first"
    }
}

extension View {
    /// A quick side-to-side "no" each time `count` changes. Still when motion is reduced; the
    /// message and the lit-up tasks say it then.
    func shakes(_ count: Int) -> some View {
        modifier(Shake(count: count))
    }
}

private struct Shake: ViewModifier {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isStill = reduceMotion
        return content.keyframeAnimator(initialValue: CGFloat.zero, trigger: count) { view, x in
            view.offset(x: isStill ? 0 : x)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-6, duration: 0.06)
                CubicKeyframe(6, duration: 0.09)
                CubicKeyframe(-4, duration: 0.08)
                CubicKeyframe(3, duration: 0.08)
                CubicKeyframe(0, duration: 0.08)
            }
        }
    }
}
