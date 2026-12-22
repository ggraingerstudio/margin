import Foundation
#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// Where Margin draws on one screen: the notch, the chin under it and the open panel.
///
/// Pure math in screen coordinates (origin bottom-left, y up, like `NSScreen.frame`), so it
/// can be tested without AppKit. The app feeds it what `NSScreen` reports; see GGS-91 and
/// spec § Notch shell & global nav.
public struct NotchGeometry: Equatable, Sendable {
    /// Sizes the geometry needs. The app passes values from MarginDesign's `Size` tokens.
    public struct Metrics: Equatable, Sendable {
        /// Chin width when it shows the Margin mark (no tasks).
        public var chinWidthLogo: CGFloat
        /// Chin width at 5 dots.
        public var chinWidthMax: CGFloat
        /// Chin height below the notch line.
        public var chinHeight: CGFloat
        /// Open panel width.
        public var panelWidth: CGFloat
        /// Radius of the open panel's bottom corners.
        public var panelRadius: CGFloat
        /// Radius of the hardware notch's bottom corners, so the closed shape never shows
        /// black pixels outside them.
        public var notchRadius: CGFloat

        public init(
            chinWidthLogo: CGFloat,
            chinWidthMax: CGFloat,
            chinHeight: CGFloat,
            panelWidth: CGFloat,
            panelRadius: CGFloat,
            notchRadius: CGFloat
        ) {
            self.chinWidthLogo = chinWidthLogo
            self.chinWidthMax = chinWidthMax
            self.chinHeight = chinHeight
            self.panelWidth = panelWidth
            self.panelRadius = panelRadius
            self.notchRadius = notchRadius
        }
    }

    /// The screen's full frame.
    public let screenFrame: CGRect
    /// The hardware notch. On a screen without a notch this is a zero-width rect at the
    /// top center, and the chin hangs from the top edge as the fallback pill.
    public let notch: CGRect
    /// True when the screen has a camera housing.
    public let hasNotch: Bool
    public let metrics: Metrics

    /// - Parameters:
    ///   - screenFrame: `NSScreen.frame`.
    ///   - safeAreaTop: `NSScreen.safeAreaInsets.top`; 0 means no notch.
    ///   - auxiliaryTopLeftWidth: width of `NSScreen.auxiliaryTopLeftArea`, if any.
    ///   - auxiliaryTopRightWidth: width of `NSScreen.auxiliaryTopRightArea`, if any.
    public init(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeftWidth: CGFloat?,
        auxiliaryTopRightWidth: CGFloat?,
        metrics: Metrics
    ) {
        self.screenFrame = screenFrame
        self.metrics = metrics

        if safeAreaTop > 0, let left = auxiliaryTopLeftWidth, let right = auxiliaryTopRightWidth,
           left + right < screenFrame.width
        {
            hasNotch = true
            notch = CGRect(
                x: screenFrame.minX + left,
                y: screenFrame.maxY - safeAreaTop,
                width: screenFrame.width - left - right,
                height: safeAreaTop
            )
        } else {
            hasNotch = false
            notch = CGRect(x: screenFrame.midX, y: screenFrame.maxY, width: 0, height: 0)
        }
    }

    /// The chin for a given width, centered under the notch.
    public func chin(width: CGFloat) -> CGRect {
        CGRect(
            x: notch.midX - width / 2,
            y: notch.minY - metrics.chinHeight,
            width: width,
            height: metrics.chinHeight
        )
    }

    /// The window frame while closed: the notch and the widest chin. The panel sits over
    /// the notch so clicking the notch itself opens Margin.
    public var closedFrame: CGRect {
        notch.union(chin(width: metrics.chinWidthMax)).integral
    }

    /// The Quick actions row (Lists · Home · Notes), centered under the widest chin with
    /// `gap` points of space between them. Figma 24:1548.
    public func quickActionsRow(size: CGSize, gap: CGFloat) -> CGRect {
        let chin = chin(width: metrics.chinWidthMax)
        return CGRect(
            x: notch.midX - size.width / 2,
            y: chin.minY - gap - size.height,
            width: size.width,
            height: size.height
        )
    }

    /// The window frame while Quick actions show: the closed frame plus the row under it,
    /// with `margin` points around the row. The margin is the hover hitbox, and room for the
    /// row to scale past its size while it pops in without being cropped.
    public func quickActionsFrame(rowSize: CGSize, gap: CGFloat, margin: CGFloat = 0) -> CGRect {
        let row = quickActionsRow(size: rowSize, gap: gap).insetBy(dx: -margin, dy: -margin)
        return closedFrame.union(row).intersection(screenFrame).integral
    }

    /// The window frame while open with content of the given height, measured from the top
    /// of the screen. `width` is the panel's (the usual width when nil), clamped to the screen
    /// and never narrower than the notch.
    public func openFrame(height: CGFloat, width panelWidth: CGFloat? = nil) -> CGRect {
        let width = min(max(panelWidth ?? metrics.panelWidth, notch.width), screenFrame.width)
        let clampedHeight = min(max(height, notch.height + metrics.chinHeight), screenFrame.height)
        return CGRect(
            x: notch.midX - width / 2,
            y: screenFrame.maxY - clampedHeight,
            width: width,
            height: clampedHeight
        ).integral
    }
}
