import Foundation

/// Where an arrow key goes on a screen: to the nearest thing in that direction.
public enum ArrowNavigation {
    public enum Direction: Sendable {
        case up, down, left, right
    }

    /// The nearest of `frames` from `start`, or nil if there's nothing that way.
    ///
    /// Up and down go to things fully above or below, and prefer ones lined up with `start`.
    /// Left and right stay on about the same line, and can go in and out of a button that sits
    /// inside something bigger, like a row's •••.
    public static func next<ID: Hashable>(
        _ direction: Direction,
        from start: CGRect,
        among frames: [ID: CGRect]
    ) -> ID? {
        let scored = frames.compactMap { id, frame in
            score(direction, from: start, to: frame).map { (id: id, frame: frame, score: $0) }
        }
        // Ties go to the one on the left, then the top.
        return scored.min { ($0.score, $0.frame.minX, $0.frame.minY) < ($1.score, $1.frame.minX, $1.frame.minY) }?.id
    }

    /// The one closest to `start`, for when the selected thing has gone.
    public static func nearest<ID: Hashable>(to start: CGRect, among frames: [ID: CGRect]) -> ID? {
        frames.min { distance(start, $0.value) < distance(start, $1.value) }?.key
    }

    private static func score(_ direction: Direction, from start: CGRect, to frame: CGRect) -> CGFloat? {
        // Rounding can make neighbors overlap a little.
        let slack: CGFloat = 1
        switch direction {
        case .up, .down:
            let gap = direction == .down ? frame.minY - start.maxY : start.minY - frame.maxY
            guard gap >= -slack else { return nil }
            return gap + abs(frame.midX - start.midX) / 2
        case .left, .right:
            let step = direction == .right ? frame.midX - start.midX : start.midX - frame.midX
            let offLine = max(frame.minY - start.maxY, start.minY - frame.maxY)
            guard step > slack, offLine <= sameLine else { return nil }
            let gap = direction == .right ? frame.minX - start.maxX : start.minX - frame.maxX
            return max(0, gap) + abs(frame.midY - start.midY) * 2
        }
    }

    private static func distance(_ one: CGRect, _ other: CGRect) -> CGFloat {
        abs(one.midX - other.midX) + abs(one.midY - other.midY)
    }

    /// How far above or below still counts as beside it.
    private static let sameLine: CGFloat = 24
}
