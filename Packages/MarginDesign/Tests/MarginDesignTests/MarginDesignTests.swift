import CoreText
import SwiftUI
import Testing
@testable import MarginDesign

struct MarginDesignTests {
    @Test func everyFigmaColorIsGenerated() {
        #expect(ColorToken.allCases.count == 18)
        #expect(ColorToken.accentHighlighter.hex == 0xF2E94E)
        #expect(ColorToken.statusOverdue.hexString == "#FF6B4A")
    }

    @Test func bundledFontsRegister() {
        #expect(MarginFonts.register())
    }

    @Test(arguments: [MarginFontFamily.display, .body, .mono])
    func familyResolvesToBundledFont(family: MarginFontFamily) {
        let font = MarginFonts.ctFont(family, weight: 500, size: 14)
        #expect(CTFontCopyFamilyName(font) as String == family.name)
    }

    @Test func textStylesMatchFigma() {
        #expect(MarginTextStyle.display.size == 76)
        #expect(MarginTextStyle.display.tracking == -3.5)
        #expect(MarginTextStyle.monoLabel.tracking == 1)
        #expect(MarginTextStyle.bodyStrong.weight == 500)
    }

    @Test func buttonStatesMatchFigma() {
        #expect(MarginButtonKind.primary.appearance(.hover).background == .accentHover)
        #expect(MarginButtonKind.icon.appearance(.pressed).border == .borderRule)
        #expect(MarginButtonKind.navPill(context: .panel, selected: true).appearance(.default)
            .background == .textPrimary)
        #expect(MarginButtonKind.logo(context: .panel, selected: true).appearance(.default).borderWidth == 1.5)
    }

    @Test func keycapsHaveSpokenNames() {
        #expect(Keycap.spokenName(for: "⌥") == "Option")
        #expect(Keycap.spokenName(for: "Space") == "Space")
    }
}
