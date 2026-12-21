import Foundation

/// A gap in an outline that a line can go into: under `parentID`, right after `previousID`, or
/// first when there is no previous line.
public struct OutlineSpot: Hashable, Sendable {
    public var parentID: UUID?
    public var previousID: UUID?

    public init(parentID: UUID? = nil, previousID: UUID? = nil) {
        self.parentID = parentID
        self.previousID = previousID
    }
}

/// Working out where lines go. `rows` are always the ones on screen, in reading order.
public extension Outline {
    /// Leaves out everything under a folded section.
    static func unfolded(_ rows: [OutlineRow]) -> [OutlineRow] {
        var foldedDepth: Int?
        return rows.filter { row in
            if let depth = foldedDepth, row.depth > depth {
                return false
            }
            foldedDepth = row.item.isFolded ? row.depth : nil
            return true
        }
    }

    /// The row at `index` and everything nested under it.
    static func subtree(at index: Int, in rows: [OutlineRow]) -> Range<Int> {
        let end = rows[(index + 1)...].firstIndex { $0.depth <= rows[index].depth }
        return index ..< (end ?? rows.count)
    }

    /// How deep a line right after the row at `index` can sit; nil is above the first row. It
    /// can't be so shallow that it takes over the rows below, or deeper than one level in.
    static func depths(after index: Int?, in rows: [OutlineRow]) -> ClosedRange<Int> {
        guard let index else { return 0 ... 0 }
        let row = rows[index]
        let below = index + 1 < rows.count ? rows[index + 1].depth : 0
        let deepest = row.item.isFolded ? row.depth : min(row.depth + 1, maxDepth - 1)
        return min(below, deepest) ... deepest
    }

    /// The gap at `depth` after the row at `index`. If rows deeper than `depth` follow, it comes
    /// after them.
    static func spot(after index: Int?, depth: Int, in rows: [OutlineRow]) -> OutlineSpot {
        guard let index else { return OutlineSpot() }
        for row in rows[...index].reversed() {
            if row.depth == depth {
                return OutlineSpot(parentID: row.item.parentID, previousID: row.id)
            }
            if row.depth < depth {
                return OutlineSpot(parentID: row.id)
            }
        }
        return OutlineSpot()
    }

    /// Where Tab puts a row: last under the row above it at its level. Nil if there is none, or
    /// for a section.
    static func nesting(_ id: UUID, in rows: [OutlineRow]) -> UUID? {
        guard let index = rows.firstIndex(where: { $0.id == id }), rows[index].item.kind == .task else { return nil }
        let above = rows[..<index].last { $0.depth <= rows[index].depth }
        return above?.depth == rows[index].depth ? above?.id : nil
    }

    /// Where ⌥↑ or ⌥↓ puts a row: past its neighbor under the same parent. Nil at the ends.
    static func shifting(_ id: UUID, down: Bool, in rows: [OutlineRow]) -> OutlineSpot? {
        guard let row = rows.first(where: { $0.id == id }) else { return nil }
        let siblings = rows.filter { $0.depth == row.depth && $0.item.parentID == row.item.parentID }
        guard let place = siblings.firstIndex(where: { $0.id == id }) else { return nil }
        if down {
            guard place + 1 < siblings.count else { return nil }
            return OutlineSpot(parentID: row.item.parentID, previousID: siblings[place + 1].id)
        }
        guard place > 0 else { return nil }
        return OutlineSpot(parentID: row.item.parentID, previousID: place > 1 ? siblings[place - 2].id : nil)
    }
}
