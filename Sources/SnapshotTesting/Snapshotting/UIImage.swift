#if os(iOS) || os(tvOS) || os(watchOS)
    #if canImport(CoreImage)
        import CoreImage
    #endif
    import UIKit

    public extension UIImage {
        /// How image orientation affects snapshot comparison.
        enum OrientationComparison: Sendable {
            /// Compare backing pixels and ignore orientation metadata.
            case ignored
            /// Independently render each image upright before comparing its visible pixels.
            case rendered
        }
    }

    @MainActor public extension Diffing where Value == UIImage {
        /// A pixel-diffing strategy for UIImage's which requires a 100% match.
        static let image = Diffing.image(options: .init())

        #if os(watchOS)
            /// A pixel-diffing strategy for `UIImage` that allows customizing how precise matching must be.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - scale: The scale used when loading the reference image from disk. Defaults to `1`.
            static func image(options: ImageSnapshotOptions = .init(), scale: CGFloat? = nil) -> Diffing {
                imageDiffing(
                    options: options,
                    scale: scale,
                    orientationComparison: .ignored
                )
            }

            @available(*, deprecated, message: "Use image(options:scale:) instead")
            @_disfavoredOverload static func image(precision: Float = 1, scale: CGFloat? = nil) -> Diffing {
                .image(options: .init(precision: precision), scale: scale)
            }
        #else
            /// A pixel-diffing strategy for UIImage that allows customizing how precise the matching must be.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - scale: Scale to use when loading the reference image from disk. If `nil` or the
            ///     `UITraitCollection`s default value of `0.0`, the screens scale is used.
            ///   - orientationComparison: How image orientation affects comparison.
            /// - Returns: A new diffing strategy.
            static func image(
                options: ImageSnapshotOptions = .init(),
                scale: CGFloat? = nil,
                orientationComparison: UIImage.OrientationComparison = .ignored
            ) -> Diffing {
                imageDiffing(
                    options: options,
                    scale: scale,
                    orientationComparison: orientationComparison
                )
            }

            @available(*, deprecated, message: "Use image(options:scale:orientationComparison:) instead") static func image(
                precision: Float = 1,
                perceptualPrecision: Float = 1,
                scale: CGFloat? = nil,
                orientationComparison: UIImage.OrientationComparison = .ignored
            ) -> Diffing {
                .image(
                    options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                    scale: scale,
                    orientationComparison: orientationComparison
                )
            }
        #endif

        private static func imageDiffing(
            options: ImageSnapshotOptions,
            scale: CGFloat?,
            orientationComparison: UIImage.OrientationComparison
        ) -> Diffing {
            let imageScale: CGFloat = if let scale, scale != 0.0 {
                scale
            } else {
                #if os(watchOS)
                    1
                #else
                    UIScreen.main.scale
                #endif
            }
            let toData: @MainActor @Sendable (UIImage) -> Data = {
                var image = bitmapBackedImage($0)
                #if !os(watchOS)
                    if case .rendered = orientationComparison {
                        image = renderedUp(image)
                    }
                #endif
                return pngData(image)
            }
            return .init(
                toData: toData,
                fromDataOptional: { UIImage(data: $0, scale: imageScale) },
                diffV2: { old, new in
                    // NB: A test can compare many images before its own pool drains.
                    autoreleasepool {
                        var old = bitmapBackedImage(old)
                        var new = new.size == .zero ? emptyImage() : bitmapBackedImage(new)
                        switch orientationComparison {
                            case .ignored:
                                old = old.cgImage.map {
                                    UIImage(cgImage: $0, scale: old.scale, orientation: new.imageOrientation)
                                } ?? old
                            case .rendered:
                                #if !os(watchOS)
                                    old = renderedUp(old)
                                    new = renderedUp(new)
                                #endif
                        }
                        return diffImages(old, new, options: options)
                    }
                }
            )
        }

        /// Used when the image size has no width or no height to generated the default empty image
        fileprivate static func emptyImage() -> UIImage {
            #if os(watchOS)
                let colorSpace = CGColorSpaceCreateDeviceRGB()
                guard let context = CGContext(
                    data: nil,
                    width: 1,
                    height: 1,
                    bitsPerComponent: 8,
                    bytesPerRow: 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ), let image = context.makeImage() else {
                    preconditionFailure("Could not create an empty image placeholder.")
                }
                return UIImage(cgImage: image)
            #else
                let label = UILabel(frame: CGRect(x: 0, y: 0, width: 400, height: 80))
                label.backgroundColor = .red
                label.text =
                    "Error: No image could be generated for this view as its size was zero. Please set an explicit size in the test."
                label.textAlignment = .center
                label.numberOfLines = 3
                return label.asImage()
            #endif
        }
    }

    @MainActor public extension Snapshotting where Value == UIImage, Format == UIImage {
        /// A snapshot strategy for comparing images based on pixel equality.
        static var image: Snapshotting {
            .image(options: .init())
        }

        #if os(watchOS)
            /// A snapshot strategy for comparing images based on pixel equality.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - scale: The scale of the reference image stored on disk. Defaults to `1`.
            ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
            static func image(
                options: ImageSnapshotOptions = .init(),
                scale: CGFloat? = nil,
                isOpaque: Bool = false
            ) -> Snapshotting {
                Snapshotting(pathExtension: "png", diffing: .image(options: options, scale: scale))
                    .throwingPullback { isOpaque ? try opaqueUIImage($0) : $0 }
            }

            @available(*, deprecated, message: "Use image(options:scale:isOpaque:) instead")
            @_disfavoredOverload static func image(
                precision: Float = 1,
                scale: CGFloat? = nil,
                isOpaque: Bool = false
            ) -> Snapshotting {
                .image(options: .init(precision: precision), scale: scale, isOpaque: isOpaque)
            }
        #else
            /// A snapshot strategy for comparing images based on pixel equality.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - scale: The scale of the reference image stored on disk.
            ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
            ///   - orientationComparison: How image orientation affects comparison.
            static func image(
                options: ImageSnapshotOptions = .init(),
                scale: CGFloat? = nil,
                isOpaque: Bool = false,
                orientationComparison: UIImage.OrientationComparison = .ignored
            ) -> Snapshotting {
                Snapshotting(
                    pathExtension: "png",
                    diffing: .image(
                        options: options,
                        scale: scale,
                        orientationComparison: orientationComparison
                    )
                )
                .throwingPullback { isOpaque ? try opaqueUIImage($0) : $0 }
            }

            @available(*, deprecated, message: "Use image(options:scale:isOpaque:orientationComparison:) instead") static func image(
                precision: Float = 1,
                perceptualPrecision: Float = 1,
                scale: CGFloat? = nil,
                isOpaque: Bool = false,
                orientationComparison: UIImage.OrientationComparison = .ignored
            ) -> Snapshotting {
                .image(
                    options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                    scale: scale,
                    isOpaque: isOpaque,
                    orientationComparison: orientationComparison
                )
            }
        #endif
    }

    #if !os(watchOS)
        @MainActor private func renderedUp(_ image: UIImage) -> UIImage {
            guard image.imageOrientation != .up else {
                return image
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            let isWide = image.cgImage?.colorSpace?.isWideGamutRGB ?? false
            format.preferredRange = isWide ? .extended : .standard
            return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: image.size))
            }
        }
    #endif

    /// Renders an image that is backed by a `CIImage`, which has no pixels to compare.
    private func bitmapBackedImage(_ image: UIImage) -> UIImage {
        #if canImport(CoreImage)
            guard image.cgImage == nil,
                  let ciImage = image.ciImage,
                  !ciImage.extent.isInfinite,
                  let cgImage = CIContext().createCGImage(
                      ciImage,
                      from: ciImage.extent,
                      format: .RGBA16,
                      colorSpace: CGColorSpace(name: CGColorSpace.displayP3)
                  ) else {
                return image
            }
            return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        #else
            return image
        #endif
    }

    /// Creates an image for the difference of two images.
    func platformImage(_ difference: CGImage, comparing old: UIImage, with new: UIImage) -> UIImage {
        UIImage(cgImage: difference, scale: old.scale, orientation: new.imageOrientation)
    }

    @MainActor func pngData(_ image: UIImage) -> Data {
        let encodableImage = image.cgImage.map {
            UIImage(cgImage: pngEncodableImage($0), scale: image.scale, orientation: image.imageOrientation)
        } ?? image
        guard let data = encodableImage.pngData() ?? Diffing<UIImage>.emptyImage().pngData() else {
            fatalError("Could not encode image as PNG.")
        }
        return data
    }

    private func opaqueUIImage(_ image: UIImage) throws -> UIImage {
        guard let cgImage = bitmapBackedImage(image).cgImage else {
            throw SnapshotError("Could not create an opaque image.")
        }
        return UIImage(
            cgImage: try opaqueImage(cgImage), scale: image.scale, orientation: image.imageOrientation
        )
    }
#endif
