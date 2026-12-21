import CoreText
import SwiftUI

/// A bundled font family. The instances (`.display`, `.body`, `.mono`) are generated from design/tokens.json.
public struct MarginFontFamily: Hashable, Sendable {
    public let name: String

    public init(name: String) {
        self.name = name
    }
}

/// Registers Margin's bundled fonts and builds fonts at exact weights.
///
/// The fonts are variable fonts (one file per family with a `wght` axis), so weights are set
/// through the variation axis rather than by picking a named style.
public enum MarginFonts {
    /// Bundled font files, in `Fonts/`. Each ships with its SIL OFL license beside it.
    static let fileNames = ["FunnelDisplay[wght]", "FunnelSans[wght]", "SometypeMono[wght]"]

    /// OpenType tag for the weight axis: 'wght'.
    private static let weightAxis = NSNumber(value: 0x7767_6874)

    private static let registration: Bool = {
        var allRegistered = true
        for name in fileNames {
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts") else {
                allRegistered = false
                continue
            }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                // Already registered (for example by a second call path) is fine.
                let code = (error?.takeRetainedValue()).map { CFErrorGetCode($0) } ?? 0
                if code != CTFontManagerError.alreadyRegistered.rawValue {
                    allRegistered = false
                }
            }
        }
        return allRegistered
    }()

    /// Registers the bundled fonts for this process. Safe to call more than once; call it at launch.
    @discardableResult
    public static func register() -> Bool {
        registration
    }

    /// A Core Text font for `family` at an exact `weight` (100–900).
    public static func ctFont(_ family: MarginFontFamily, weight: Double, size: CGFloat) -> CTFont {
        register()
        let attributes: [CFString: Any] = [
            kCTFontFamilyNameAttribute: family.name,
            kCTFontVariationAttribute: [weightAxis: weight],
        ]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    /// A SwiftUI font for `family` at an exact `weight`.
    public static func font(_ family: MarginFontFamily, weight: Double, size: CGFloat) -> Font {
        Font(ctFont(family, weight: weight, size: size))
    }
}
