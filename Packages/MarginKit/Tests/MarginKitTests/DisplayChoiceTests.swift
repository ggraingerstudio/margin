import Foundation
import Testing
@testable import MarginKit
#if canImport(CoreGraphics)
    import CoreGraphics
#endif

struct DisplayChoiceTests {
    /// A MacBook with an external display on its right.
    private let frames = [
        CGRect(x: 0, y: 0, width: 1512, height: 982),
        CGRect(x: 1512, y: -200, width: 2560, height: 1440),
    ]

    @Test func mainIgnoresThePointer() {
        #expect(DisplayChoice.main.index(in: frames, pointer: CGPoint(x: 2000, y: 100)) == 0)
    }

    @Test(arguments: [
        (CGPoint(x: 100, y: 100), 0),
        (CGPoint(x: 2000, y: 100), 1),
        // Top edge, where the pill is.
        (CGPoint(x: 700, y: 982), 0),
        (CGPoint(x: 2700, y: 1240), 1),
        // The shared edge belongs to the display on the right.
        (CGPoint(x: 1512, y: 100), 1),
        // On no display.
        (CGPoint(x: -500, y: 5000), 0),
    ])
    func pointerPicksItsDisplay(pointer: CGPoint, index: Int) {
        #expect(DisplayChoice.pointer.index(in: frames, pointer: pointer) == index)
    }

    @Test(arguments: DisplayChoice.allCases)
    func noDisplays(choice: DisplayChoice) {
        #expect(choice.index(in: [], pointer: .zero) == nil)
    }
}
