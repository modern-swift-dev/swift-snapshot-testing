/// Options controlling image snapshot comparison.
public struct ImageSnapshotOptions: Sendable {
    /// The fraction of matching components required, from `0` to `1`.
    ///
    /// Exact color comparison counts matching 8-bit RGBA components, including alpha.
    /// When perceptual comparison is enabled, this instead counts pixels whose color difference
    /// is within the perceptual threshold.
    public var precision: Float

    #if !os(watchOS)
        /// The perceptual color precision required for each pixel, from `0` to `1`.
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
}
