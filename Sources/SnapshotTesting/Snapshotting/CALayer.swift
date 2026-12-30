#if os(macOS)
    import AppKit
    import Cocoa
    import QuartzCore

    @MainActor public extension Snapshotting where Value == CALayer, Format == NSImage {
        /// A snapshot strategy for comparing layers based on pixel equality.
        ///
        /// ``` swift
        /// // Match reference perfectly.
        /// assertSnapshot(of: layer, as: .image)
        ///
        /// // Allow for a 1% pixel difference.
        /// assertSnapshot(of: layer, as: .image(options: .init(precision: 0.99)))
        /// ```
        static var image: Snapshotting {
            .image(options: .init())
        }

        /// A snapshot strategy for comparing layers based on pixel equality.
        ///
        /// Layers are drawn in sRGB at a scale of 2, so the image does not depend on the display. Colors
        /// outside sRGB, such as the brightest ones of Display P3, are drawn as the closest color inside it.
        ///
        /// - Parameters:
        ///   - options: The image comparison options.
        ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
        static func image(
            options: ImageSnapshotOptions = .init(),
            isOpaque: Bool = false
        ) -> Snapshotting {
            SimplySnapshotting.image(
                options: options,
                isOpaque: isOpaque
            ).throwingPullback { layer in
                let bounds = layer.bounds
                return try RenderedValue.layer.image(size: bounds.size) {
                    // NB: The image has a fixed scale and color space, so it does not depend on the display.
                    let scale: CGFloat = 2
                    guard let width = Int(exactly: (bounds.width * scale).rounded(.up)),
                          let height = Int(exactly: (bounds.height * scale).rounded(.up)),
                          let context = CGContext(
                              data: nil,
                              width: width,
                              height: height,
                              bitsPerComponent: 8,
                              bytesPerRow: 0,
                              space: .named(CGColorSpace.sRGB),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                          ) else {
                        throw SnapshotError("Could not render a layer of size \(bounds.size).")
                    }
                    context.scaleBy(x: scale, y: scale)
                    context.translateBy(x: -bounds.minX, y: -bounds.minY)
                    layer.setNeedsLayout()
                    layer.layoutIfNeeded()
                    // NB: Layers that draw with AppKit use the current context instead of the given one.
                    NSGraphicsContext.saveGraphicsState()
                    defer { NSGraphicsContext.restoreGraphicsState() }
                    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                    layer.render(in: context)
                    guard let image = context.makeImage() else {
                        throw SnapshotError("Could not render a layer of size \(bounds.size).")
                    }
                    return NSImage(cgImage: image, size: bounds.size)
                }
            }
        }

        /// The image strategy with precision given as separate arguments. It behaves like
        /// `image(options:isOpaque:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:isOpaque:) instead") static func image(
            precision: Float,
            perceptualPrecision: Float = 1,
            isOpaque: Bool = false
        ) -> Snapshotting {
            .image(
                options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                isOpaque: isOpaque
            )
        }
    }

#elseif os(iOS) || os(tvOS)
    import UIKit

    @MainActor public extension Snapshotting where Value == CALayer, Format == UIImage {
        /// A snapshot strategy for comparing layers based on pixel equality.
        static var image: Snapshotting {
            .image()
        }

        /// A snapshot strategy for comparing layers based on pixel equality.
        ///
        /// Layers are drawn in sRGB. Colors outside sRGB, such as the brightest ones of Display P3, are drawn
        /// as the closest color inside it.
        ///
        /// - Parameters:
        ///   - options: The image comparison options.
        ///   - traits: A trait collection override.
        ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
        static func image(
            options: ImageSnapshotOptions = .init(),
            traits: UITraitCollection = .init(),
            isOpaque: Bool = false
        )
            -> Snapshotting {
            SimplySnapshotting.image(
                options: options,
                scale: traits.displayScale,
                isOpaque: isOpaque
            ).throwingPullback { layer in
                try RenderedValue.layer.image(size: layer.bounds.size) {
                    renderer(bounds: layer.bounds, for: traits).image { ctx in
                        layer.setNeedsLayout()
                        layer.layoutIfNeeded()
                        layer.render(in: ctx.cgContext)
                    }
                }
            }
        }

        /// The image strategy with precision given as separate arguments. It behaves like
        /// `image(options:traits:isOpaque:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:traits:isOpaque:) instead") static func image(
            precision: Float = 1,
            perceptualPrecision: Float = 1,
            traits: UITraitCollection = .init(),
            isOpaque: Bool = false
        ) -> Snapshotting {
            .image(
                options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                traits: traits,
                isOpaque: isOpaque
            )
        }
    }
#endif
