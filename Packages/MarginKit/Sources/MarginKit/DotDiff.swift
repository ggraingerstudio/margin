import Foundation

/// What the dots show, and enough about the tasks behind them to tell why one left or arrived.
public struct DotState: Hashable, Sendable {
    /// The tasks with dots, in order.
    public var ranked: [RankedTask]
    /// Every open task in Up next, including the ones past the top five.
    public var open: Set<UUID>
    /// Tasks finished today.
    public var done: Set<UUID>

    public init(ranked: [RankedTask] = [], open: Set<UUID> = [], done: Set<UUID> = []) {
        self.ranked = ranked
        self.open = open
        self.done = done
    }

    public init(upNext: [Item], done: Set<UUID>, now: Date, calendar: Calendar) {
        self.init(
            ranked: UpNext.ranked(upNext, now: now, calendar: calendar),
            open: Set(upNext.map(\.id)),
            done: done
        )
    }
}

/// How the dots get from one ranking to the next. See spec § Notch dots, motion frames A–M.
public struct DotDiff: Equatable, Sendable {
    public enum Exit: Hashable, Sendable {
        /// Finished: turns green and pops.
        case done
        /// Skipped, deleted or moved to another day: dims and drops away.
        case dropped
        /// Still open, but no longer in the top five: pushed out the right side.
        case pushedOut
    }

    public enum Entrance: Hashable, Sendable {
        /// New to Up next: slides out from under the notch.
        case fromNotch
        /// Was waiting past the top five: rolls in from the right.
        case fromRight
    }

    public var exits: [UUID: Exit] = [:]
    public var entrances: [UUID: Entrance] = [:]
    /// Dots that change places by jumping over others.
    public var travelers: Set<UUID> = []
    /// Dots a traveler goes past.
    public var passed: Set<UUID> = []
    /// Dots that stay but change color, with the new color.
    public var recolored: [UUID: RankedTask.Dot] = [:]

    public init(from old: DotState, to new: DotState) {
        let before = Dictionary(uniqueKeysWithValues: old.ranked.map { ($0.id, $0.dot) })
        let after = Dictionary(uniqueKeysWithValues: new.ranked.map { ($0.id, $0.dot) })

        for id in before.keys where after[id] == nil {
            exits[id] = new.open.contains(id) ? .pushedOut : new.done.contains(id) ? .done : .dropped
        }
        for id in after.keys where before[id] == nil {
            entrances[id] = old.open.contains(id) ? .fromRight : .fromNotch
        }
        for (id, dot) in after where before[id] != nil && before[id] != dot {
            recolored[id] = dot
        }

        let oldOrder = old.ranked.map(\.id).filter { after[$0] != nil }
        let newOrder = new.ranked.map(\.id).filter { before[$0] != nil }
        travelers = Self.travelers(from: oldOrder, to: newOrder) { id in
            before[id] != after[id]
        }
        for id in oldOrder where !travelers.contains(id) {
            let jumped = travelers.contains { traveler in
                Self.isBefore(id, traveler, in: oldOrder) != Self.isBefore(id, traveler, in: newOrder)
            }
            if jumped {
                passed.insert(id)
            }
        }
    }

    /// The fewest dots that have to jump to turn one order into the other. When it could be
    /// either of two, prefers the one the change is about.
    private static func travelers(
        from old: [UUID],
        to new: [UUID],
        isSubject: (UUID) -> Bool
    ) -> Set<UUID> {
        guard old != new else { return [] }
        // At most five dots, so trying every combination is 32 cheap checks.
        var best: (travelers: Set<UUID>, subjects: Int) = (Set(old), 0)
        for bits in 1 ..< (1 << old.count) {
            let moving = Set(old.indices.filter { bits & (1 << $0) != 0 }.map { old[$0] })
            guard old.filter({ !moving.contains($0) }) == new.filter({ !moving.contains($0) }) else { continue }
            let subjects = moving.count(where: isSubject)
            if moving.count < best.travelers.count
                || (moving.count == best.travelers.count && subjects > best.subjects)
            {
                best = (moving, subjects)
            }
        }
        return best.travelers
    }

    private static func isBefore(_ id: UUID, _ other: UUID, in order: [UUID]) -> Bool {
        (order.firstIndex(of: id) ?? 0) < (order.firstIndex(of: other) ?? 0)
    }
}
