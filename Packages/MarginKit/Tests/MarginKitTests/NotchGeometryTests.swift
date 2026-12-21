import Foundation
import Testing
@testable import MarginKit
#if canImport(CoreGraphics)
    import CoreGraphics
#endif

struct NotchGeometryTests {
    static let metrics = NotchGeometry.Metrics(
        chinWidthLogo: 54,
        chinWidthMax: 82,
        chinHeight: 14,
        panelWidth: 520,
        panelRadius: 24,
        notchRadius: 8
    )

    /// Default-resolution screens. Auxiliary widths are illustrative: what matters is that the
    /// notch is whatever the two menu bar areas leave in the middle.
    struct Screen: CustomTestStringConvertible, Sendable {
        let name: String
        let frame: CGRect
        let safeAreaTop: CGFloat
        let left: CGFloat
        let right: CGFloat
        var testDescription: String {
            name
        }
    }

    static let notched: [Screen] = [
        Screen(
            name: "14-inch MacBook Pro",
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 32,
            left: 662,
            right: 662
        ),
        Screen(
            name: "16-inch MacBook Pro",
            frame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
            safeAreaTop: 32,
            left: 771,
            right: 771
        ),
        Screen(
            name: "13-inch MacBook Air",
            frame: CGRect(x: 0, y: 0, width: 1470, height: 956),
            safeAreaTop: 33,
            left: 642,
            right: 642
        ),
        Screen(
            name: "Notched screen right of the main one",
            frame: CGRect(x: 1920, y: 0, width: 1512, height: 982),
            safeAreaTop: 32,
            left: 662,
            right: 662
        ),
    ]

    static func geometry(_ screen: Screen) -> NotchGeometry {
        NotchGeometry(
            screenFrame: screen.frame,
            safeAreaTop: screen.safeAreaTop,
            auxiliaryTopLeftWidth: screen.left,
            auxiliaryTopRightWidth: screen.right,
            metrics: metrics
        )
    }

    @Test(arguments: notched)
    func notchIsTheGapBetweenTheMenuBarAreas(_ screen: Screen) {
        let geometry = Self.geometry(screen)
        #expect(geometry.hasNotch)
        #expect(geometry.notch.minX == screen.frame.minX + screen.left)
        #expect(geometry.notch.maxX == screen.frame.maxX - screen.right)
        #expect(geometry.notch.maxY == screen.frame.maxY)
        #expect(geometry.notch.height == screen.safeAreaTop)
    }

    @Test(arguments: notched)
    func chinIsCenteredUnderTheNotchAndNarrowerThanIt(_ screen: Screen) {
        let geometry = Self.geometry(screen)
        for width in [Self.metrics.chinWidthLogo, Self.metrics.chinWidthMax] {
            let chin = geometry.chin(width: width)
            #expect(chin.midX == geometry.notch.midX)
            #expect(chin.maxY == geometry.notch.minY)
            #expect(chin.width < geometry.notch.width)
        }
    }

    @Test(arguments: notched)
    func closedFrameIsNoWiderThanTheNotch(_ screen: Screen) {
        let geometry = Self.geometry(screen)
        let closed = geometry.closedFrame
        #expect(closed.width == geometry.notch.width)
        #expect(closed.maxY == screen.frame.maxY)
        #expect(closed.height == screen.safeAreaTop + Self.metrics.chinHeight)
    }

    @Test(arguments: notched)
    func openFrameGrowsDownFromTheTopCenter(_ screen: Screen) {
        let geometry = Self.geometry(screen)
        let open = geometry.openFrame(height: 480)
        #expect(open.width == 520)
        #expect(open.height == 480)
        #expect(open.midX == geometry.notch.midX)
        #expect(open.maxY == screen.frame.maxY)
    }

    @Test(arguments: notched)
    func quickActionsSitUnderTheChin(_ screen: Screen) {
        let geometry = Self.geometry(screen)
        let size = CGSize(width: 228, height: 40)
        let row = geometry.quickActionsRow(size: size, gap: 18)
        let chin = geometry.chin(width: Self.metrics.chinWidthMax)
        #expect(row.midX == geometry.notch.midX)
        #expect(row.maxY == chin.minY - 18)
        let frame = geometry.quickActionsFrame(rowSize: size, gap: 18)
        #expect(frame.contains(row))
        #expect(frame.contains(geometry.closedFrame))
        #expect(geometry.openFrame(height: 320).contains(frame))

        let padded = geometry.quickActionsFrame(rowSize: size, gap: 18, margin: 16)
        #expect(padded.contains(row.insetBy(dx: -16, dy: -16)))
        #expect(padded.maxY == screen.frame.maxY)
    }

    @Test func openFrameNeverShrinksBelowTheClosedShape() {
        let geometry = Self.geometry(Self.notched[0])
        let open = geometry.openFrame(height: 10)
        #expect(open.height == 32 + Self.metrics.chinHeight)
    }

    @Test func openFrameIsClampedToTheScreen() {
        let small = Screen(
            name: "Tiny",
            frame: CGRect(x: 0, y: 0, width: 400, height: 300),
            safeAreaTop: 0,
            left: 0,
            right: 0
        )
        let open = Self.geometry(small).openFrame(height: 900)
        #expect(open.width == 400)
        #expect(open.height == 300)
    }

    @Test func screenWithoutNotchHangsTheChinFromTheTopCenter() {
        let external = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            safeAreaTop: 0,
            auxiliaryTopLeftWidth: nil,
            auxiliaryTopRightWidth: nil,
            metrics: Self.metrics
        )
        #expect(!external.hasNotch)
        #expect(external.notch.width == 0)
        let chin = external.chin(width: 82)
        #expect(chin.midX == 1280)
        #expect(chin.maxY == 1440)
        #expect(external.closedFrame.width == 82)
    }

    @Test func safeAreaWithoutAuxiliaryAreasIsTreatedAsNoNotch() {
        let geometry = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 32,
            auxiliaryTopLeftWidth: nil,
            auxiliaryTopRightWidth: nil,
            metrics: Self.metrics
        )
        #expect(!geometry.hasNotch)
    }
}
