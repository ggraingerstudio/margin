import Foundation
#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// The "Show on" setting: which display Margin lives on.
public enum DisplayChoice: String, CaseIterable, Sendable {
    /// The display that has the menu bar.
    case main
    /// The display the pointer is on.
    case pointer

    /// Index of the display to use.
    ///
    /// - Parameters:
    ///   - frames: `NSScreen.screens` frames, main display first.
    ///   - pointer: `NSEvent.mouseLocation`.
    /// - Returns: nil when there are no displays, which happens briefly while they reconfigure.
    ///   Falls back to the main display when the pointer is on none of them.
    public func index(in frames: [CGRect], pointer: CGPoint) -> Int? {
        guard !frames.isEmpty else { return nil }
        switch self {
        case .main:
            return 0
        case .pointer:
            // The pointer's y runs from just above minY up to and including maxY.
            return frames.firstIndex {
                pointer.x >= $0.minX && pointer.x < $0.maxX && pointer.y > $0.minY && pointer.y <= $0.maxY
            } ?? 0
        }
    }
}
