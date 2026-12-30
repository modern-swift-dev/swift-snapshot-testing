@testable import SnapshotTesting
import XCTest

/// The text that a strategy takes of a value, without comparing it to a reference.
@MainActor func snapshotText<Value>(of value: Value, as strategy: Snapshotting<Value, String>) throws -> String {
    var text: String?
    strategy.snapshot(value).run { text = $0 }
    return try XCTUnwrap(text)
}

#if os(iOS)
    let platform = "ios"
#elseif os(tvOS)
    let platform = "tvos"
#elseif os(macOS)
    let platform = "macos"
    extension NSTextField {
        var text: String {
            get { self.stringValue }
            set { self.stringValue = newValue }
        }
    }
#endif

#if os(macOS)
    typealias PlatformImage = NSImage
#elseif os(iOS) || os(tvOS)
    typealias PlatformImage = UIImage
#endif

#if os(macOS) || os(iOS) || os(tvOS)
    /// The image that a strategy takes of a value, without comparing it to a reference.
    @MainActor func snapshotImage<Value>(
        of value: Value, as strategy: Snapshotting<Value, PlatformImage>
    ) throws -> PlatformImage {
        var image: PlatformImage?
        strategy.snapshot(value).run { image = $0 }
        return try XCTUnwrap(image)
    }

    /// Creates an image with one point per pixel, whose origin is at the bottom left.
    func drawnImage(
        in colorSpaceName: CFString = CGColorSpace.sRGB,
        width: Int,
        height: Int,
        draw: (CGContext) throws -> Void
    ) throws -> PlatformImage {
        let context = try bitmapContext(in: colorSpaceName, width: width, height: height)
        try draw(context)
        return platformImage(try XCTUnwrap(context.makeImage()))
    }

    /// Creates an image with one point per pixel.
    func platformImage(_ image: CGImage) -> PlatformImage {
        #if os(macOS)
            NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        #else
            UIImage(cgImage: image)
        #endif
    }

    /// Returns the rows of an image. Every pixel has the sRGB components red, green, blue and alpha.
    func pixels(of image: PlatformImage) throws -> [[[UInt8]]] {
        #if os(macOS)
            let image = try XCTUnwrap(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #else
            let image = try XCTUnwrap(image.cgImage)
        #endif
        let context = try bitmapContext(in: CGColorSpace.sRGB, width: image.width, height: image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return withExtendedLifetime(context) {
            (0 ..< image.height).map { y in
                (0 ..< image.width).map { x in (0 ..< 4).map { bytes[(y * image.width + x) * 4 + $0] } }
            }
        }
    }

    private func bitmapContext(in colorSpaceName: CFString, width: Int, height: Int) throws -> CGContext {
        try XCTUnwrap(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: XCTUnwrap(CGColorSpace(name: colorSpaceName)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
    }

    extension CGPath {
        /// Creates an approximation of a heart at a 45º angle with a circle above, using all available element types:
        static var heart: CGPath {
            let scale: CGFloat = 30.0
            let path = CGMutablePath()

            path.move(to: CGPoint(x: 0.0 * scale, y: 0.0 * scale))
            path.addLine(to: CGPoint(x: 0.0 * scale, y: 2.0 * scale))
            path.addQuadCurve(
                to: CGPoint(x: 1.0 * scale, y: 3.0 * scale),
                control: CGPoint(x: 0.125 * scale, y: 2.875 * scale)
            )
            path.addQuadCurve(
                to: CGPoint(x: 2.0 * scale, y: 2.0 * scale),
                control: CGPoint(x: 1.875 * scale, y: 2.875 * scale)
            )
            path.addCurve(
                to: CGPoint(x: 3.0 * scale, y: 1.0 * scale),
                control1: CGPoint(x: 2.5 * scale, y: 2.0 * scale),
                control2: CGPoint(x: 3.0 * scale, y: 1.5 * scale)
            )
            path.addCurve(
                to: CGPoint(x: 2.0 * scale, y: 0.0 * scale),
                control1: CGPoint(x: 3.0 * scale, y: 0.5 * scale),
                control2: CGPoint(x: 2.5 * scale, y: 0.0 * scale)
            )
            path.addLine(to: CGPoint(x: 0.0 * scale, y: 0.0 * scale))
            path.closeSubpath()

            path.addEllipse(
                in: CGRect(
                    origin: CGPoint(x: 2.0 * scale, y: 2.0 * scale),
                    size: CGSize(width: scale, height: scale)
                )
            )

            return path
        }
    }
#endif

#if os(macOS)
    extension NSBezierPath {
        /// Creates an approximation of a heart at a 45º angle with a circle above, using all available element types:
        static var heart: NSBezierPath {
            let scale: CGFloat = 30.0
            let path = NSBezierPath()

            path.move(to: CGPoint(x: 0.0 * scale, y: 0.0 * scale))
            path.line(to: CGPoint(x: 0.0 * scale, y: 2.0 * scale))
            path.curve(
                to: CGPoint(x: 1.0 * scale, y: 3.0 * scale),
                controlPoint1: CGPoint(x: 0.0 * scale, y: 2.5 * scale),
                controlPoint2: CGPoint(x: 0.5 * scale, y: 3.0 * scale)
            )
            path.curve(
                to: CGPoint(x: 2.0 * scale, y: 2.0 * scale),
                controlPoint1: CGPoint(x: 1.5 * scale, y: 3.0 * scale),
                controlPoint2: CGPoint(x: 2.0 * scale, y: 2.5 * scale)
            )
            path.curve(
                to: CGPoint(x: 3.0 * scale, y: 1.0 * scale),
                controlPoint1: CGPoint(x: 2.5 * scale, y: 2.0 * scale),
                controlPoint2: CGPoint(x: 3.0 * scale, y: 1.5 * scale)
            )
            path.curve(
                to: CGPoint(x: 2.0 * scale, y: 0.0 * scale),
                controlPoint1: CGPoint(x: 3.0 * scale, y: 0.5 * scale),
                controlPoint2: CGPoint(x: 2.5 * scale, y: 0.0 * scale)
            )
            path.line(to: CGPoint(x: 0.0 * scale, y: 0.0 * scale))
            path.close()

            path.appendOval(
                in: CGRect(
                    origin: CGPoint(x: 2.0 * scale, y: 2.0 * scale),
                    size: CGSize(width: scale, height: scale)
                )
            )

            return path
        }
    }
#endif
