import AppKit
import MarginDesign
import MarginKit
import Observation
import SwiftUI

/// A dot as it looks right now. The same one draws the notch dot and the dot on Home's row.
struct ShownDot: Identifiable {
    enum Tint: Hashable {
        case ranked(RankedTask.Dot)
        /// Green, before it pops.
        case done
        /// Skipped, on its way out.
        case dimmed
    }

    var item: Item
    var tint: Tint
    /// Place in the row, in dots from the center.
    var slot: CGFloat
    var offset = CGSize.zero
    var scale: CGFloat = 1
    var opacity: Double = 1
    var glow: Double = 0
    var ringScale: CGFloat = 1
    var ringOpacity: Double = 0
    /// Checked off, and turning green or popping.
    var isFinishing = false

    var id: UUID {
        item.id
    }
}

/// Moves the dots from one ranking to the next the way Figma's motion frames A–M do
/// (41:2431). It works from the difference alone and never needs to know what caused it.
///
/// Finished dots start their pop at once. Everything else waits for the pops, so the next task
/// turns yellow only after the last one is gone.
@MainActor
@Observable
final class DotAnimator {
    private(set) var dots: [ShownDot] = []
    /// How many dots the chin is sized for.
    private(set) var slots = 0
    /// The Margin mark is out from under the notch. Only when there are no tasks.
    private(set) var showsMark = true
    /// Fades all the dots when motion is reduced.
    private(set) var groupOpacity: Double = 1

    @ObservationIgnored private var target = DotState()
    /// What the dots showed when they last came to rest.
    @ObservationIgnored private var settled = DotState()
    @ObservationIgnored private var pops: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var settling: Task<Void, Never>?

    static var isReduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || !ShellPreferences.animatesDots
    }

    /// Shows a ranking right away, with no motion. For the first load.
    func set(_ state: DotState) {
        settling?.cancel()
        settling = nil
        pops.values.forEach { $0.cancel() }
        pops = [:]
        target = state
        jump(to: state)
    }

    /// Moves to a new ranking. If the dots are still moving, they go there next.
    func show(_ state: DotState) {
        target = state
        let ranked = Dictionary(uniqueKeysWithValues: state.ranked.map { ($0.id, $0) })
        for index in dots.indices {
            let id = dots[index].id
            if let task = ranked[id] {
                dots[index].item = task.item
                if dots[index].isFinishing {
                    revive(id)
                }
            } else if !dots[index].isFinishing, !state.open.contains(id), state.done.contains(id) {
                dots[index].isFinishing = true
                pops[id] = Task { await pop(id) }
            }
        }
        guard settling == nil else { return }
        settling = Task {
            while !Task.isCancelled, settled != target || !pops.isEmpty {
                while let pop = pops.first {
                    await pop.value.value
                    pops[pop.key] = nil
                }
                guard !Task.isCancelled else { return }
                let goal = target
                if Self.isReduced {
                    await crossfade(to: goal)
                } else {
                    await settle(to: goal)
                }
            }
            if !Task.isCancelled {
                settling = nil
            }
        }
    }

    // MARK: - Finishing

    /// Green with a glow, then a pop and a ring (frames A, B, C, G and H).
    private func pop(_ id: UUID) async {
        withAnimation(.easeOut(duration: 0.12)) { change(id) { $0.tint = .done } }
        guard !Self.isReduced else {
            await pause(0.4)
            return
        }
        withAnimation(.easeInOut(duration: 0.16)) {
            change(id) {
                $0.scale = 1.25
                $0.glow = 1
            }
        }
        guard await pause(0.16) else { return }
        withAnimation(.easeInOut(duration: 0.14)) {
            change(id) {
                $0.scale = 1
                $0.glow = 0.5
            }
        }
        guard await pause(0.14) else { return }
        change(id) { $0.ringOpacity = 0.9 }
        guard await pause(0.02) else { return }
        withAnimation(.easeOut(duration: 0.16)) {
            change(id) {
                $0.scale = 1.7
                $0.opacity = 0
            }
        }
        withAnimation(.easeOut(duration: 0.2)) {
            change(id) {
                $0.ringScale = 2
                $0.ringOpacity = 0
            }
        }
        await pause(0.16)
    }

    /// Undone before it was gone: back to how it was.
    private func revive(_ id: UUID) {
        pops.removeValue(forKey: id)?.cancel()
        let dot = settled.ranked.first { $0.id == id }?.dot ?? .later
        withAnimation(.easeOut(duration: 0.16)) {
            change(id) {
                $0 = ShownDot(item: $0.item, tint: .ranked(dot), slot: $0.slot)
            }
        }
    }

    // MARK: - Everything else

    private func settle(to goal: DotState) async {
        let diff = DotDiff(from: settled, to: goal)
        settled = goal
        let wasEmpty = dots.isEmpty

        let dropped = diff.exits.filter { $0.value == .dropped }.keys
        if !dropped.isEmpty {
            withAnimation(.easeIn(duration: 0.3)) {
                for id in dropped {
                    change(id) {
                        $0.tint = .dimmed
                        $0.scale = 0.45
                        $0.offset.height = DotMotion.drop
                        $0.opacity = 0
                    }
                }
            }
            await pause(0.3)
        }
        if wasEmpty, !goal.ranked.isEmpty {
            // The mark tucks up under the notch before the first dot comes out (frame I).
            withAnimation(.easeIn(duration: 0.2)) { showsMark = false }
            await pause(0.2)
        }
        await recolorFirst(diff, goal: goal)
        await move(diff, goal: goal)
        await recolorAfter(diff)
        await enter(diff, goal: goal)

        if goal.ranked.isEmpty {
            withAnimation(.easeOut(duration: 0.33)) { showsMark = true }
        }
        let gone = diff.exits.keys.filter { id in !target.ranked.contains { $0.id == id } }
        dots.removeAll { gone.contains($0.id) && !$0.isFinishing }
    }

    /// Red flashes first. A dot that's about to travel takes its new color first too, and so do
    /// the others (frames D, K, L and M).
    private func recolorFirst(_ diff: DotDiff, goal: DotState) async {
        let early = diff.recolored.filter { !diff.travelers.isEmpty || $0.value == .overdue }
        guard !early.isEmpty else { return }
        let flashing = early.filter { $0.value == .overdue }.keys
        withAnimation(.easeOut(duration: 0.12)) { tint(early) }
        guard !flashing.isEmpty else {
            await pause(0.12)
            return
        }
        withAnimation(.easeOut(duration: 0.15)) { flashing.forEach { change($0) { $0.scale = 1.35 } } }
        await pause(0.15)
        withAnimation(.easeInOut(duration: 0.15)) { flashing.forEach { change($0) { $0.scale = 1 } } }
        await pause(0.15)
    }

    /// Slides every dot to its place. A traveler goes straight across, slightly larger, while
    /// the dots in its way shrink back.
    private func move(_ diff: DotDiff, goal: DotState) async {
        let hasTraveler = !diff.travelers.isEmpty
        if hasTraveler {
            withAnimation(.easeOut(duration: 0.13)) {
                diff.travelers.forEach { change($0) { $0.scale = 1.15 } }
                diff.passed.forEach { change($0) { $0.scale = 0.55 } }
            }
            await pause(0.08)
        }

        // Pushed-out dots stay, last, until they have faded.
        let pushedOut = dots.filter { diff.exits[$0.id] == .pushedOut }
        let stayingSlots = Dictionary(uniqueKeysWithValues: dots.map { ($0.id, $0.slot) })
        withAnimation(Motion.move) {
            let shown = Dictionary(uniqueKeysWithValues: dots.map { ($0.id, $0) })
            dots = goal.ranked.enumerated().map { index, task in
                shown[task.id] ?? .entering(task, slot: Self.slot(index, of: goal.ranked.count), diff: diff)
            } + pushedOut
        }
        withAnimation(DotMotion.chin) { slots = goal.ranked.count }
        withAnimation(.easeIn(duration: 0.24)) {
            for dot in pushedOut {
                change(dot.id) {
                    $0.slot += 1
                    $0.scale = 0.3
                    $0.opacity = 0
                }
            }
        }

        var order = 0.0
        for (index, task) in goal.ranked.enumerated() {
            let slot = Self.slot(index, of: goal.ranked.count)
            guard let old = stayingSlots[task.id], old != slot else { continue }
            let slide = diff.travelers.contains(task.id)
                ? Animation.easeInOut(duration: 0.4)
                : (hasTraveler ? DotMotion.makeWay : DotMotion.slide).delay(order * 0.025)
            withAnimation(slide) { change(task.id) { $0.slot = slot } }
            order += 1
        }
        if hasTraveler {
            await pause(0.32)
            withAnimation(.easeOut(duration: 0.15)) {
                diff.travelers.union(diff.passed).forEach { change($0) { $0.scale = 1 } }
            }
            await pause(0.15)
        }
    }

    /// Yellow is handed on once the dots are nearly in place (frames A and K).
    private func recolorAfter(_ diff: DotDiff) async {
        guard diff.travelers.isEmpty else { return }
        let late = diff.recolored.filter { $0.value != .overdue }
        guard !late.isEmpty else { return }
        await pause(0.17)
        withAnimation(.easeOut(duration: 0.16)) { tint(late) }
    }

    /// New dots come in one at a time, left to right.
    private func enter(_ diff: DotDiff, goal: DotState) async {
        guard !diff.entrances.isEmpty else {
            await pause(0.16)
            return
        }
        await pause(0.06)
        let entering = goal.ranked.compactMap { task in diff.entrances[task.id].map { (task.id, $0) } }
        for (index, (id, entrance)) in entering.enumerated() {
            let delay = Double(index) * DotMotion.stagger
            withAnimation(.easeOut(duration: 0.12).delay(delay)) { change(id) { $0.opacity = 1 } }
            switch entrance {
            case .fromNotch:
                withAnimation(.easeOut(duration: 0.32).delay(delay)) { change(id) { $0.offset = .zero } }
            case .fromRight:
                withAnimation(.easeOut(duration: 0.26).delay(delay)) { change(id) { $0.offset = .zero } }
                withAnimation(Motion.pop(duration: 0.26).delay(delay)) { change(id) { $0.scale = 1 } }
            }
        }
        await pause(0.28 + Double(entering.count - 1) * DotMotion.stagger)
    }

    // MARK: - Reduced motion

    private func crossfade(to goal: DotState) async {
        withAnimation(.easeOut(duration: 0.15)) {
            groupOpacity = 0
            showsMark = false
        }
        await pause(0.15)
        jump(to: goal, showsMark: false)
        withAnimation(.easeOut(duration: 0.15)) {
            groupOpacity = 1
            showsMark = goal.ranked.isEmpty
        }
        await pause(0.15)
    }

    // MARK: - Helpers

    private func jump(to state: DotState, showsMark: Bool? = nil) {
        settled = state
        dots = state.ranked.enumerated().map { index, task in
            ShownDot(item: task.item, tint: .ranked(task.dot), slot: Self.slot(index, of: state.ranked.count))
        }
        slots = state.ranked.count
        self.showsMark = showsMark ?? state.ranked.isEmpty
    }

    private func tint(_ colors: [UUID: RankedTask.Dot]) {
        for (id, dot) in colors {
            // Checked off since: leave it green.
            change(id) { $0.tint = $0.isFinishing ? $0.tint : .ranked(dot) }
        }
    }

    private func change(_ id: UUID, _ body: (inout ShownDot) -> Void) {
        guard let index = dots.firstIndex(where: { $0.id == id }) else { return }
        body(&dots[index])
    }

    /// False if the task was canceled meanwhile.
    @discardableResult
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    private static func slot(_ index: Int, of count: Int) -> CGFloat {
        CGFloat(index) - CGFloat(count - 1) / 2
    }
}

private extension ShownDot {
    /// A dot in its place but not visible yet, ready to come in.
    static func entering(_ task: RankedTask, slot: CGFloat, diff: DotDiff) -> ShownDot {
        var dot = ShownDot(item: task.item, tint: .ranked(task.dot), slot: slot, opacity: 0)
        if diff.entrances[task.id] == .fromRight {
            dot.offset.width = DotMotion.rollIn
            dot.scale = 0.2
        } else {
            dot.offset.height = -DotMotion.underNotch
        }
        return dot
    }
}

/// Curves and distances from the motion frames, which draw the chin at 1.7× our size.
enum DotMotion {
    static let slide = Animation.spring(duration: 0.135, bounce: 0)
    static let makeWay = Animation.spring(duration: 0.18, bounce: 0)
    static let chin = Animation.spring(duration: 0.17, bounce: 0)
    /// How far under the notch new dots and the mark start.
    static let underNotch: CGFloat = 9
    /// Between one new dot and the next.
    static let stagger = 0.08
    static let rollIn: CGFloat = 9.5
    static let drop: CGFloat = 5
    static let glowRadius: CGFloat = 8
}
