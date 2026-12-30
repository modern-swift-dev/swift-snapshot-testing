#if os(macOS) || os(iOS) || os(tvOS)
    import CoreGraphics

    /// A value whose image is as large as the value itself.
    enum RenderedValue: String {
        case layer
        case path

        /// Returns the image that `render` creates.
        ///
        /// - Throws: An error if there is no area to draw, or if it is infinite or too large for an image.
        @MainActor func image(size: CGSize, render: () throws -> Image) throws -> Image {
            guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else {
                throw SnapshotError(
                    """
                    Could not render a \(rawValue) of size \(size). Its width and height must be positive and finite.
                    """
                )
            }
            let image = try render()
            guard image.cgImage != nil else {
                throw SnapshotError("Could not render a \(rawValue) of size \(size).")
            }
            return image
        }
    }
#endif
