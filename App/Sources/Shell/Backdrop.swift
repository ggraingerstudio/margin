import AppKit
import ImageIO

/// The wallpaper behind the chin: black on black, the chin would disappear.
///
/// Only the wallpaper, because looking at other apps' windows needs the Screen Recording
/// permission, which Margin never asks for.
struct Backdrop: Equatable, Sendable {
    enum Scaling: Sendable {
        case fill
        case fit
        case stretch
        case center
    }

    var image: URL
    /// When the file last changed, to notice a new picture at the same path.
    var modified: Date?
    var scaling: Scaling
    /// Shows around, or through, the picture: red, green and blue from 0 to 1.
    var fill: [CGFloat]
    var screen: CGRect
    /// The part that matters, in the same coordinates as `screen`.
    var area: CGRect

    @MainActor
    init?(on screen: NSScreen, behind area: CGRect) {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        let options = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
        let scaling = (options[.imageScaling] as? UInt).flatMap(NSImageScaling.init)
        let isClipped = options[.allowClipping] as? Bool ?? true
        let color = (options[.fillColor] as? NSColor)?.usingColorSpace(.sRGB)
        let placement: Scaling = switch scaling {
        case .scaleAxesIndependently: .stretch
        case .scaleNone: .center
        default: isClipped ? .fill : .fit
        }
        self.init(
            image: url,
            modified: try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
            scaling: placement,
            fill: color.map { [$0.redComponent, $0.greenComponent, $0.blueComponent] } ?? [0, 0, 0],
            screen: screen.frame,
            area: area
        )
    }

    init(image: URL, modified: Date? = nil, scaling: Scaling, fill: [CGFloat], screen: CGRect, area: CGRect) {
        self.image = image
        self.modified = modified
        self.scaling = scaling
        self.fill = fill
        self.screen = screen
        self.area = area
    }

    /// Too dark to tell the chin from. False if the picture can't be read, as with some video
    /// wallpapers. One that changes through the day counts if any of its pictures is.
    func isNearlyBlack() -> Bool {
        guard let source = CGImageSourceCreateWithURL(image as CFURL, nil) else { return false }
        return (0 ..< min(CGImageSourceGetCount(source), 8)).contains { index in
            let options = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1024,
            ] as CFDictionary
            guard let picture = CGImageSourceCreateThumbnailAtIndex(source, index, options),
                  let luminance = luminance(of: picture)
            else { return false }
            return luminance < Self.threshold
        }
    }

    /// Black has a contrast of 1.25 to 1 against this, which is about #1C1C1C.
    private static let threshold = 0.0125

    /// Average relative luminance (WCAG) of `area`.
    private func luminance(of picture: CGImage) -> Double? {
        let width = 32
        let height = 16
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.setFillColor(red: fill[0], green: fill[1], blue: fill[2], alpha: 1)
        context.fill([CGRect(x: 0, y: 0, width: width, height: height)])
        context.scaleBy(x: CGFloat(width) / area.width, y: CGFloat(height) / area.height)
        context.translateBy(x: -area.minX, y: -area.minY)
        context.draw(picture, in: frame(of: CGSize(width: picture.width, height: picture.height)))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }

        func linear(_ value: UInt8) -> Double {
            let value = Double(value) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let total = (0 ..< width * height).reduce(0.0) { sum, index in
            let pixel = pixels + index * 4
            return sum + 0.2126 * linear(pixel[0]) + 0.7152 * linear(pixel[1]) + 0.0722 * linear(pixel[2])
        }
        return total / Double(width * height)
    }

    /// Where macOS draws a picture of this shape.
    private func frame(of picture: CGSize) -> CGRect {
        let across = screen.width / picture.width
        let down = screen.height / picture.height
        let scale = switch scaling {
        case .stretch: CGSize(width: across, height: down)
        case .fit: CGSize(width: min(across, down), height: min(across, down))
        // Centered at its own size, which the thumbnail doesn't know; filling is close enough.
        case .fill, .center: CGSize(width: max(across, down), height: max(across, down))
        }
        let size = CGSize(width: picture.width * scale.width, height: picture.height * scale.height)
        return CGRect(
            x: screen.midX - size.width / 2,
            y: screen.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }
}

extension PanelController {
    /// Checks the wallpaper now, and again whenever it might have changed. macOS doesn't say
    /// when it does, so this also looks every half minute; if it's the same, that's all it does.
    func followBackdrop() {
        backdropTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkBackdrop() }
        }
        backdropTimer?.tolerance = 10
        checkBackdrop()
    }

    func checkBackdrop() {
        #if DEBUG
            // `-MarginBlackBackdrop YES` shows the hairline over any wallpaper.
            if UserDefaults.standard.bool(forKey: "MarginBlackBackdrop") {
                model.isBackdropBlack = true
                return
            }
        #endif
        let geometry = model.geometry
        guard let screen = NSScreen.screens.first(where: { $0.frame == geometry.screenFrame }),
              let latest = Backdrop(on: screen, behind: geometry.closedFrame.insetBy(dx: -40, dy: -20)),
              latest != backdrop
        else { return }
        backdrop = latest
        Task {
            let isBlack = await Task.detached(priority: .utility) { latest.isNearlyBlack() }.value
            if backdrop == latest {
                model.isBackdropBlack = isBlack
            }
        }
    }
}
