import AppKit
import MarginKit
import MarginStore
import SwiftUI

/// A row being dragged by its handle.
struct OutlineDrag: Equatable {
    let id: UUID
    var offset: CGSize = .zero
    /// Where it would land. Nil when that's where it already is.
    var target: Target?

    struct Target: Equatable {
        var spot: OutlineSpot
        var depth: Int
        /// The line that shows it, from the top of the rows.
        var lineY: CGFloat
    }
}

extension OutlineEditor {
    /// Follows the pointer: up and down picks the gap, left and right picks the level.
    func drag(_ id: UUID, by offset: CGSize, pointerY: CGFloat) {
        let rows = rows
        guard let start = rows.firstIndex(where: { $0.id == id }) else { return }
        if drag == nil {
            focus = nil
            if detailsID == id {
                closeDetails()
            }
        }
        drag = OutlineDrag(
            id: id,
            offset: offset,
            target: target(for: Outline.subtree(at: start, in: rows), offset: offset, pointerY: pointerY, in: rows)
        )
    }

    func endDrag() {
        guard let drag else { return }
        step { editor in
            if let target = drag.target, let list = editor.listID {
                await editor.move(drag.id, to: Placement(list: list, target.spot))
            }
            withAnimation(ListsMotion.rows) { editor.drag = nil }
        }
    }

    private func target(
        for moving: Range<Int>,
        offset: CGSize,
        pointerY: CGFloat,
        in rows: [OutlineRow]
    ) -> OutlineDrag.Target? {
        // Where each gap is, gap 0 being above the first row.
        let gaps = rows.reduce(into: [CGFloat(0)]) { gaps, row in
            let details = row.id == detailsID ? detailsHeight : 0
            gaps.append(gaps[gaps.count - 1] + ListMetrics.height(of: row.item) + details)
        }
        var gap = gaps.indices.min { abs(gaps[$0] - pointerY) < abs(gaps[$1] - pointerY) } ?? 0
        if moving.contains(gap) || gap == moving.upperBound {
            gap = moving.lowerBound
        }

        var others = rows
        others.removeSubrange(moving)
        let row = rows[moving.lowerBound]
        let levels = (rows[moving].map(\.depth).max() ?? row.depth) - row.depth
        var above = gap <= moving.lowerBound ? gap - 1 : gap - 1 - moving.count
        var depth = 0
        if row.item.kind == .section {
            // Sections stay at the top level, so go past the rest of the one it's over.
            while above >= 0, above + 1 < others.count, others[above + 1].depth > 0 {
                above += 1
                gap += 1
            }
        } else {
            let allowed = Outline.depths(after: above < 0 ? nil : above, in: others)
            let wanted = row.depth + Int((offset.width / ListMetrics.indent).rounded())
            depth = max(allowed.lowerBound, min(wanted, allowed.upperBound, Outline.maxDepth - 1 - levels))
        }

        let spot = Outline.spot(after: above < 0 ? nil : above, depth: depth, in: others)
        let current = Outline.spot(
            after: moving.lowerBound > 0 ? moving.lowerBound - 1 : nil,
            depth: row.depth,
            in: others
        )
        guard spot != current else { return nil }
        return OutlineDrag.Target(spot: spot, depth: depth, lineY: gaps[min(gap, gaps.count - 1)])
    }
}
