import CoreGraphics
import Foundation
import ImageIO
import MarginKit
import UniformTypeIdentifiers

/// Turns any picture into a JPEG the server takes. Drawing it again also leaves out what a file
/// can carry besides the picture, such as where a photo was taken.
enum ScreenshotEncoder {
    /// Sharp enough to read a full display's text.
    private static let maxSide = 3000

    static func jpeg(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let image = onWhite(picture)
        else { return nil }
        return [0.85, 0.6, 0.3].lazy
            .compactMap { encode(image, quality: $0) }
            .first { $0.count <= FeedbackReport.maxScreenshotBytes }
    }

    /// JPEG has no transparency, and a window's shadow would turn black.
    private static func onWhite(_ image: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(bounds)
        context.draw(image, in: bounds)
        return context.makeImage()
    }

    private static func encode(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(file, image, options as CFDictionary)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
