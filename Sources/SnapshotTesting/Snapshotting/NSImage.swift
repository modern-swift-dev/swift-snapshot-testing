#if os(macOS)
    import Cocoa
    import XCTest

    @MainActor public extension Diffing where Value == NSImage {
        /// A pixel-diffing strategy for NSImage's which requires a 100% match.
        static let image = Diffing.image()

        /// A pixel-diffing strategy for NSImage that allows customizing how precise the matching must be.
        ///
        /// - Parameters:
        ///   - options: The image comparison options.
        /// - Returns: A new diffing strategy.
        static func image(options: ImageSnapshotOptions = .init()) -> Diffing {
            .init(
                toData: { pngData($0) },
                fromDataOptional: { NSImage(data: $0) },
                // NB: A test can compare many images before its own pool drains.
                diffV2: { old, new in autoreleasepool { diffImages(old, new, options: options) } }
            )
        }

        /// The image comparison with precision given as separate arguments. It behaves like
        /// `image(options:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:) instead") static func image(precision: Float = 1, perceptualPrecision: Float = 1) -> Diffing {
            .image(options: .init(precision: precision, perceptualPrecision: perceptualPrecision))
        }
    }

    @MainActor public extension Snapshotting where Value == NSImage, Format == NSImage {
        /// A snapshot strategy for comparing images based on pixel equality.
        static var image: Snapshotting {
            .image()
        }

        /// A snapshot strategy for comparing images based on pixel equality.
        ///
        /// - Parameters:
        ///   - options: The image comparison options.
        ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
        static func image(
            options: ImageSnapshotOptions = .init(),
            isOpaque: Bool = false
        ) -> Snapshotting {
            Snapshotting(pathExtension: "png", diffing: .image(options: options))
                .throwingPullback { image in
                    guard image.size.width > 0, image.size.height > 0 else {
                        throw SnapshotError("The image has no content.")
                    }
                    let pixelSize = CGSize(width: image.size.width * 2, height: image.size.height * 2)
                    let snapshot: NSImage =
                        if let cgImage = image.cgImage,
                        CGFloat(cgImage.width) >= pixelSize.width,
                        CGFloat(cgImage.height) >= pixelSize.height {
                            image
                        } else {
                            try snapshotImage(size: image.size) {
                                image.draw(in: NSRect(origin: .zero, size: image.size))
                            }
                        }
                    guard let cgImage = snapshot.cgImage else {
                        throw SnapshotError("Could not render an image of size \(image.size).")
                    }
                    return isOpaque
                        ? NSImage(cgImage: try opaqueImage(cgImage), size: snapshot.size)
                        : snapshot
                }
        }

        /// The image strategy with precision given as separate arguments. It behaves like
        /// `image(options:isOpaque:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:isOpaque:) instead") static func image(
            precision: Float = 1,
            perceptualPrecision: Float = 1,
            isOpaque: Bool = false
        ) -> Snapshotting {
            .image(
                options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                isOpaque: isOpaque
            )
        }
    }

    extension NSImage {
        var cgImage: CGImage? {
            cgImage(forProposedRect: nil, context: nil, hints: nil)
        }

        /// The number of pixels per point.
        var scale: CGFloat {
            cgImage.map { CGFloat($0.width) / size.width } ?? 1
        }
    }

    /// Creates an image for the difference of two images.
    func platformImage(_ difference: CGImage, comparing old: NSImage, with new: NSImage) -> NSImage {
        NSImage(
            cgImage: difference,
            size: NSSize(
                width: max(old.size.width, new.size.width), height: max(old.size.height, new.size.height)
            )
        )
    }

    func pngData(_ image: NSImage) -> Data {
        let data = image.cgImage.flatMap { cgImage in
            let rep = NSBitmapImageRep(cgImage: pngEncodableImage(cgImage))
            rep.size = image.size
            return rep.representation(using: .png, properties: [:])
        }
        // NB: The image strategies check that an image has content, so this only happens for other ones.
        guard let data, !data.isEmpty else {
            fatalError("Could not encode image as PNG.")
        }
        return data
    }
#endif
