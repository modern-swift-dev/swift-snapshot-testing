/// Options controlling image snapshot comparison.
public struct ImageSnapshotOptions: Sendable {
    /// The fraction of matching components required, from `0` to `1`. Any other value fails the comparison.
    ///
    /// Exact color comparison counts matching 8-bit RGBA components, including alpha. When perceptual
    /// comparison is enabled, this instead counts pixels whose color difference is within the
    /// perceptual threshold.
    ///
    /// Images in the same color space are compared exactly, and so is a grayscale image with one in sRGB
    /// or Display P3. Other images are compared in Display P3. The components of the same color can
    /// differ by 1 there, so this difference counts as a match.
    ///
    /// Colors outside Display P3 are compared as the closest color inside it in three cases: the images
    /// are in different color spaces, one of them has extended-range colors, or perceptual comparison is
    /// enabled. The last one also applies to two images in the same color space, such as Rec. 2020.
    public var precision: Float

    #if !os(watchOS)
        /// The perceptual color precision required for each pixel, from `0` to `1`. Any other value fails
        /// the comparison.
        /// Values below `1` enable perceptual comparison; `1` uses exact component comparison.
        ///
        /// The allowed CIE94 color difference is `(1 - perceptualPrecision) * 100`, where `100` is the
        /// difference between black and white. For example, `0.98` allows a difference of 2, which is
        /// just noticeable. Translucent pixels are compared on black and on white.
        public var perceptualPrecision: Float
    #endif

    #if os(watchOS)
        /// Creates image comparison options. The default requires an exact match.
        ///
        /// - Parameter precision: The fraction of components that must match. See ``precision``.
        public init(precision: Float = 1) {
            self.precision = precision
        }
    #else
        /// Creates image comparison options. The defaults require an exact match.
        ///
        /// - Parameters:
        ///   - precision: The fraction of the image that must match. See ``precision``.
        ///   - perceptualPrecision: How closely each pixel must match. See ``perceptualPrecision``.
        public init(precision: Float = 1, perceptualPrecision: Float = 1) {
            self.precision = precision
            self.perceptualPrecision = perceptualPrecision
        }
    #endif

    /// Returns a copy requiring the given matching fraction. See ``precision`` for how matches are counted.
    public func requiringPixelPrecision(_ precision: Float) -> Self {
        var copy = self
        copy.precision = precision
        return copy
    }

    #if !os(watchOS)
        /// Returns a copy requiring the given perceptual precision.
        public func requiringPerceptualPrecision(_ perceptualPrecision: Float) -> Self {
            var copy = self
            copy.perceptualPrecision = perceptualPrecision
            return copy
        }
    #endif

    /// Why an image cannot be compared with these options, or `nil` if it can.
    var invalidPrecisionMessage: String? {
        // NB: This range does not contain NaN either.
        let validPrecisions: ClosedRange<Float> = 0 ... 1
        if !validPrecisions.contains(precision) {
            return "The precision must be a number from 0 to 1, but it is \(precision)."
        }
        #if !os(watchOS)
            if !validPrecisions.contains(perceptualPrecision) {
                return "The perceptual precision must be a number from 0 to 1, but it is \(perceptualPrecision)."
            }
        #endif
        return nil
    }
}
