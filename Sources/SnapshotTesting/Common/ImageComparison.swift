#if os(iOS) || os(tvOS) || os(watchOS) || os(macOS)
    import Accelerate
    import CoreGraphics
    import Foundation
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    /// Compares two images of any size.
    ///
    /// - Returns: A failure message and the images to attach to it, or `nil` if the images match.
    @MainActor func diffImages(
        _ old: Image, _ new: Image, options: ImageSnapshotOptions
    ) -> (String, [DiffAttachment])? {
        if let message = options.invalidPrecisionMessage {
            return (message, [])
        }
        guard let oldCGImage = old.cgImage else {
            return ("Reference image has no content.", [])
        }
        guard let newCGImage = new.cgImage else {
            return ("Newly-taken snapshot has no content.", [])
        }
        // NB: Encode the new image at most once; comparison and failure artifacts share it.
        lazy var newPNGData = pngData(new)
        func reloadedNew() -> CGImage? {
            Image(data: newPNGData)?.cgImage
        }
        let message: String? = if (oldCGImage.width, oldCGImage.height) != (newCGImage.width, newCGImage.height) {
            """
            Newly-taken snapshot (\(newCGImage.width)x\(newCGImage.height) pixels at scale \(new.scale)) \
            does not match reference (\(oldCGImage.width)x\(oldCGImage.height) pixels at scale \(old.scale)).
            """
        } else {
            compare(oldCGImage, newCGImage, reloadedNew: reloadedNew, options: options)
        }
        guard let message else {
            return nil
        }
        var attachments = [
            DiffAttachment.data(pngData(old), name: "reference.png"),
            DiffAttachment.data(newPNGData, name: "failure.png")
        ]
        if let difference = differenceImage(oldCGImage, reloadedNew() ?? newCGImage) {
            attachments.append(
                .data(pngData(platformImage(difference, comparing: old, with: new)), name: "difference.png")
            )
        }
        return (message, attachments)
    }

    /// Compares two images of the same size.
    ///
    /// - Parameter reloadedNew: Returns the new image after encoding it as PNG and decoding it again.
    ///   This changes some translucent pixels, just like it changed them in the reference.
    /// - Returns: A failure message, or `nil` if the images match.
    @MainActor private func compare(
        _ old: CGImage,
        _ new: CGImage,
        reloadedNew: () -> CGImage?,
        options: ImageSnapshotOptions
    ) -> String? {
        var space = ComparisonColorSpace(old, new)
        if let oldContext = context(for: old, in: space.colorSpace),
           let newContext = context(for: new, in: space.colorSpace),
           hasSamePixels(oldContext, newContext) {
            return nil
        }
        guard let new = reloadedNew() else {
            return "Newly-taken snapshot's data could not be loaded."
        }
        if space.tolerance != 0 {
            space = ComparisonColorSpace(old, new)
        }
        guard let oldContext = context(for: old, in: space.colorSpace) else {
            return "Reference image's data could not be loaded."
        }
        guard let newContext = context(for: new, in: space.colorSpace) else {
            return "Newly-taken snapshot's data could not be loaded."
        }
        if hasSamePixels(oldContext, newContext) {
            return nil
        }
        #if !os(watchOS)
            if options.perceptualPrecision < 1 {
                let perceptualSpace = PerceptualColorSpace(space.colorSpace)
                let isAlreadyConverted = space.colorSpace == perceptualSpace.colorSpace
                guard let oldContext = isAlreadyConverted ? oldContext : context(for: old, in: perceptualSpace.colorSpace),
                      let newContext = isAlreadyConverted ? newContext : context(for: new, in: perceptualSpace.colorSpace) else {
                    return "Image data could not be normalized."
                }
                return perceptuallyCompare(
                    oldContext, newContext, in: perceptualSpace, tolerance: space.tolerance, options: options
                )
            }
        #endif
        if options.precision == 1, space.tolerance == 0 {
            return "Newly-taken snapshot does not match reference."
        }
        let componentCount = oldContext.width * oldContext.height * 4
        let differentCount = differentComponentCount(oldContext, newContext, tolerance: space.tolerance)
        guard !isPrecise(options.precision, differentCount: differentCount, of: componentCount) else {
            return nil
        }
        if options.precision == 1 {
            return "Newly-taken snapshot does not match reference."
        }
        let actualPrecision = 1 - Double(differentCount) / Double(componentCount)
        return "Actual image precision \(actualPrecision) is less than required \(options.precision)"
    }

    /// Returns whether at least the `precision` share of all elements is the same.
    ///
    /// The actual share is rounded to a `Float`, just like the required one. 99 of 100 elements therefore
    /// have a precision of exactly 0.99. One different element among millions has a precision of 1, so it
    /// needs its own check.
    private func isPrecise(_ precision: Float, differentCount: Int, of count: Int) -> Bool {
        differentCount == 0
            || (precision < 1 && Float(Double(count - differentCount) / Double(count)) >= precision)
    }

    /// The color space that the pixels of two images are converted to before they are compared.
    struct ComparisonColorSpace {
        let colorSpace: CGColorSpace
        /// The largest difference between two 8-bit components of the same color.
        let tolerance: Int

        /// Images are compared exactly in the color space of one of them if the other one keeps all of its
        /// components there. Any other conversion can round different colors to the same value.
        ///
        /// Otherwise the images are compared in Display P3. Each image was rounded to the 8-bit
        /// components of its own color space, so the components of the same color can differ by 1.
        init(_ old: CGImage, _ new: CGImage) {
            let oldColorSpace = Self.colorSpace(of: old)
            let newColorSpace = Self.colorSpace(of: new)
            if Self.converts(newColorSpace, exactlyTo: oldColorSpace) {
                colorSpace = oldColorSpace
                tolerance = 0
            } else if Self.converts(oldColorSpace, exactlyTo: newColorSpace) {
                colorSpace = newColorSpace
                tolerance = 0
            } else {
                colorSpace = .named(CGColorSpace.displayP3)
                tolerance = oldColorSpace == newColorSpace ? 0 : 1
            }
        }

        private static func colorSpace(of image: CGImage) -> CGColorSpace {
            let colorSpace = image.colorSpace.map { $0.baseColorSpace ?? $0 }
            // NB: PNG files have no device color space. It is saved as sRGB.
            guard let colorSpace, colorSpace != CGColorSpaceCreateDeviceRGB() else {
                return .named(CGColorSpace.sRGB)
            }
            return colorSpace
        }

        /// Returns whether 8-bit components stay the same in another color space. They do for gray in sRGB
        /// and Display P3, and for the profiles that PNG files replace with an equivalent one, such as the
        /// ones of many displays.
        private static func converts(_ source: CGColorSpace, exactlyTo destination: CGColorSpace) -> Bool {
            guard destination.model == .rgb, destination.supportsOutput,
                  !CGColorSpaceUsesExtendedRange(destination), !CGColorSpaceUsesExtendedRange(source) else {
                return false
            }
            if source == destination {
                return true
            }
            let samples: ColorSamples
            switch source.model {
                case .rgb: samples = .rgb
                case .monochrome: samples = .gray
                default: return false
            }
            return samples.keepComponents(from: source, to: destination)
        }
    }

    /// Opaque colors that show whether a conversion between two color spaces changes components.
    private struct ColorSamples {
        /// The components of every color in the source color space.
        let components: [UInt8]
        let componentsPerColor: Int
        /// The RGBA components of every color.
        let pixels: [UInt8]

        static let gray = ColorSamples(
            components: Array(0 ... 255),
            componentsPerColor: 1,
            pixels: (0 ... 255).flatMap { [$0, $0, $0, 255] }
        )

        static let rgb: ColorSamples = {
            let levels = Array(stride(from: UInt8(0), through: 255, by: 17))
            let pixels: [UInt8] = levels.flatMap { red -> [UInt8] in
                levels.flatMap { green -> [UInt8] in
                    levels.flatMap { blue -> [UInt8] in [red, green, blue, 255] }
                }
            }
            return ColorSamples(components: pixels, componentsPerColor: 4, pixels: pixels)
        }()

        func keepComponents(from source: CGColorSpace, to destination: CGColorSpace) -> Bool {
            let alphaInfo: CGImageAlphaInfo = componentsPerColor == 1 ? .none : .noneSkipLast
            guard let provider = CGDataProvider(data: Data(components) as CFData),
                  let image = CGImage(
                      width: pixels.count / 4,
                      height: 1,
                      bitsPerComponent: 8,
                      bitsPerPixel: componentsPerColor * 8,
                      bytesPerRow: components.count,
                      space: source,
                      bitmapInfo: CGBitmapInfo(rawValue: alphaInfo.rawValue),
                      provider: provider,
                      decode: nil,
                      shouldInterpolate: false,
                      intent: .defaultIntent
                  ),
                  let context = context(for: image, in: destination),
                  let data = context.data else {
                return false
            }
            return withExtendedLifetime(context) { memcmp(data, pixels, pixels.count) == 0 }
        }
    }

    extension CGColorSpace {
        static func named(_ name: CFString) -> CGColorSpace {
            guard let colorSpace = CGColorSpace(name: name) else {
                preconditionFailure("The system does not have the color space \(name).")
            }
            return colorSpace
        }
    }

    /// Draws an image into a context with 8-bit premultiplied RGBA components and no padding between rows.
    ///
    /// - Parameter size: The size of the context in pixels, or `nil` to use the size of the image. The
    ///   image is drawn at the top left.
    private func context(
        for image: CGImage, in colorSpace: CGColorSpace, size: (width: Int, height: Int)? = nil
    ) -> CGContext? {
        let (width, height) = size ?? (image.width, image.height)
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(
            image, in: CGRect(x: 0, y: height - image.height, width: image.width, height: image.height)
        )
        return context
    }

    /// Returns a gray image of the pixels that differ. Pixels that are the same are black.
    ///
    /// Every other pixel is clearly brighter, also if it differs only a little or only in its opacity.
    /// If the images have different sizes, the pixels that only one of them has differ in their opacity.
    private func differenceImage(_ old: CGImage, _ new: CGImage) -> CGImage? {
        let space = ComparisonColorSpace(old, new)
        let size = (width: max(old.width, new.width), height: max(old.height, new.height))
        guard let oldContext = context(for: old, in: space.colorSpace, size: size),
              let newContext = context(for: new, in: space.colorSpace, size: size),
              let differenceContext = CGContext(
                  data: nil,
                  width: size.width,
                  height: size.height,
                  bitsPerComponent: 8,
                  bytesPerRow: size.width,
                  space: .named(CGColorSpace.linearGray),
                  bitmapInfo: CGImageAlphaInfo.none.rawValue
              ),
              let oldBytes = oldContext.data?.assumingMemoryBound(to: UInt8.self),
              let newBytes = newContext.data?.assumingMemoryBound(to: UInt8.self),
              let differences = differenceContext.data?.assumingMemoryBound(to: UInt8.self) else {
            return nil
        }
        return withExtendedLifetime((oldContext, newContext)) {
            let pixelCount = size.width * size.height
            // NB: Work in chunks that fit in the processor's cache. Most chunks are the same in both images.
            let chunkSize = 16384
            for start in stride(from: 0, to: pixelCount, by: chunkSize) {
                let count = min(chunkSize, pixelCount - start)
                let oldChunk = oldBytes + start * 4
                let newChunk = newBytes + start * 4
                guard memcmp(oldChunk, newChunk, count * 4) != 0 else {
                    (differences + start).update(repeating: 0, count: count)
                    continue
                }
                let largest = largestDifferences(oldChunk, newChunk, count: count, tolerance: space.tolerance)
                // A difference of 0 stays black, and all other ones are scaled to 64 ... 255.
                let brightness = vDSP.threshold(
                    vDSP.add(64, vDSP.multiply(191 / 255, largest)), to: 64.5, with: .zeroFill
                )
                vDSP_vfixu8(brightness, 1, differences + start, 1, vDSP_Length(count))
            }
            return differenceContext.makeImage()
        }
    }

    /// Converts an extended-range image to 16-bit Display P3. Encoding it as PNG clips its colors to sRGB.
    func pngEncodableImage(_ image: CGImage) -> CGImage {
        guard let colorSpace = image.colorSpace,
              CGColorSpaceUsesExtendedRange(colorSpace),
              let context = CGContext(
                  data: nil,
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 16,
                  bytesPerRow: 0,
                  space: .named(CGColorSpace.displayP3),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return image
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    /// Blends an image with white, and removes its alpha channel.
    func opaqueImage(_ image: CGImage) throws -> CGImage {
        let colorSpace = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
            ?? CGColorSpaceCreateDeviceRGB()
        // NB: Contexts do not support RGB colors with fewer than 8 bits per component.
        let hasLowBitDepth = image.bitsPerComponent < 8
        let bitmapInfo = CGBitmapInfo(
            rawValue: (hasLowBitDepth ? 0 : image.bitmapInfo.rawValue & ~CGBitmapInfo.alphaInfoMask.rawValue)
                | CGImageAlphaInfo.noneSkipLast.rawValue
        )
        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: hasLowBitDepth ? 8 : image.bitsPerComponent,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            throw SnapshotError("Could not create an opaque image context.")
        }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let opaqueImage = context.makeImage() else {
            throw SnapshotError("Could not create an opaque image.")
        }
        return opaqueImage
    }

    /// Returns the largest difference between two components of every pixel. Differences up to
    /// `tolerance` count as 0, except for the ones of alpha.
    private func largestDifferences(
        _ old: UnsafePointer<UInt8>, _ new: UnsafePointer<UInt8>, count: Int, tolerance: Int
    ) -> [Float] {
        let oldComponents: [Float] = array(count: count * 4) {
            vDSP_vfltu8(old, 1, $0, 1, vDSP_Length(count * 4))
        }
        let newComponents: [Float] = array(count: count * 4) {
            vDSP_vfltu8(new, 1, $0, 1, vDSP_Length(count * 4))
        }
        let differences = vDSP.subtract(oldComponents, newComponents)
        return array(count: count) { result in
            differences.withUnsafeBufferPointer { buffer in
                guard let red = buffer.baseAddress else {
                    return
                }
                var minimum = Float(tolerance) + 0.5
                vDSP_vmaxmg(red, 4, red + 1, 4, result, 1, vDSP_Length(count))
                vDSP_vmaxmg(red + 2, 4, result, 1, result, 1, vDSP_Length(count))
                vDSP_vthres(result, 1, &minimum, result, 1, vDSP_Length(count))
                vDSP_vmaxmg(red + 3, 4, result, 1, result, 1, vDSP_Length(count))
            }
        }
    }

    private func hasSamePixels(_ old: CGContext, _ new: CGContext) -> Bool {
        guard let oldData = old.data, let newData = new.data else {
            return false
        }
        return memcmp(oldData, newData, old.height * old.bytesPerRow) == 0
    }

    /// Counts the 8-bit components that differ by more than `tolerance`, or at all for alpha.
    private func differentComponentCount(_ old: CGContext, _ new: CGContext, tolerance: Int) -> Int {
        let pixelCount = old.width * old.height
        guard let oldBytes = old.data?.assumingMemoryBound(to: UInt8.self),
              let newBytes = new.data?.assumingMemoryBound(to: UInt8.self) else {
            return pixelCount * 4
        }
        return withExtendedLifetime((old, new)) {
            var count = 0
            // NB: We are purposely using a verbose 'while' loop over raw pointers instead of a 'for in'
            //     loop over arrays. When the compiler doesn't have optimizations enabled, like in test
            //     targets, this is significantly faster for iterating through the elements of a memory
            //     buffer. Details can be found in [SR-6983](https://github.com/apple/swift/issues/49531)
            var index = 0
            while index < pixelCount * 4 {
                defer { index += 1 }
                let oldByte = oldBytes[index]
                let newByte = newBytes[index]
                if oldByte != newByte, index % 4 == 3 || abs(Int(oldByte) - Int(newByte)) > tolerance {
                    count += 1
                }
            }
            return count
        }
    }

    /// Creates an array without filling it first, which is slow when this package is not optimized.
    ///
    /// - Parameter initialize: A closure that must set every element.
    private func array<Element>(
        count: Int, initialize: (UnsafeMutablePointer<Element>) -> Void
    ) -> [Element] {
        [Element](unsafeUninitializedCapacity: count) { buffer, initializedCount in
            guard let start = buffer.baseAddress else {
                return
            }
            initialize(start)
            initializedCount = count
        }
    }
#endif

#if os(iOS) || os(tvOS) || os(macOS)
    /// The color spaces that ``perceptuallyCompare(_:_:in:tolerance:options:)`` supports.
    /// They encode components with the same transfer function.
    private enum PerceptualColorSpace {
        case sRGB
        case displayP3

        init(_ colorSpace: CGColorSpace) {
            self = colorSpace.name == CGColorSpace.sRGB ? .sRGB : .displayP3
        }

        var colorSpace: CGColorSpace {
            switch self {
                case .sRGB: .named(CGColorSpace.sRGB)
                case .displayP3: .named(CGColorSpace.displayP3)
            }
        }

        /// The transposed matrix from linear RGBA to CIE XYZ, relative to the D65 white point.
        var xyzMatrix: [Float] {
            switch self {
                case .sRGB: [
                        0.433950, 0.212673, 0.017757,
                        0.376210, 0.715152, 0.109468,
                        0.189840, 0.072175, 0.872775,
                        0, 0, 0
                    ]
                case .displayP3: [
                        0.511934, 0.228975, 0,
                        0.279516, 0.691739, 0.041424,
                        0.208550, 0.079287, 0.958576,
                        0, 0, 0
                    ]
            }
        }
    }

    /// Compares the colors of two images of the same size.
    ///
    /// Both contexts have 8-bit premultiplied RGBA components, and no padding between rows.
    ///
    /// - Parameter tolerance: The largest difference between two components of the same color.
    /// - Returns: A failure message, or `nil` if enough pixels are similar.
    private func perceptuallyCompare(
        _ old: CGContext,
        _ new: CGContext,
        in space: PerceptualColorSpace,
        tolerance: Int,
        options: ImageSnapshotOptions
    ) -> String? {
        guard let oldData = old.data, let newData = new.data else {
            return "Newly-taken snapshot's data could not be processed."
        }
        // NB: The difference of two saturated colors can be larger than 100.
        let threshold = options.perceptualPrecision == 0 ? .infinity : (1 - options.perceptualPrecision) * 100
        let pixelCount = old.width * old.height
        // NB: Work in chunks that fit in the processor's cache. Most chunks are the same in both images.
        let chunkSize = 16384
        let chunkCount = (pixelCount + chunkSize - 1) / chunkSize
        let result = LockIsolated((differentPixelCount: 0, maximumDeltaE: Float(0)))
        // NB: Every iteration only reads its own part of the pixels.
        nonisolated(unsafe) let oldPixels = oldData
        nonisolated(unsafe) let newPixels = newData
        DispatchQueue.concurrentPerform(iterations: chunkCount) { chunk in
            let start = chunk * chunkSize
            let count = min(chunkSize, pixelCount - start)
            let oldPixels = oldPixels + start * 4
            let newPixels = newPixels + start * 4
            guard memcmp(oldPixels, newPixels, count * 4) != 0 else {
                return
            }
            var differences = deltaE(oldPixels, newPixels, count: count, in: space)
            if tolerance > 0 {
                // Is 0 for every pixel that is the same, and 1 for every other one.
                let isDifferent = vDSP.clip(
                    largestDifferences(
                        oldPixels.assumingMemoryBound(to: UInt8.self),
                        newPixels.assumingMemoryBound(to: UInt8.self),
                        count: count,
                        tolerance: tolerance
                    ),
                    to: 0 ... 1
                )
                differences = vDSP.multiply(differences, isDifferent)
            }
            let maximumDeltaE = vDSP.maximum(differences)
            // Replaces every value above the threshold with 1, and every other value with -1.
            let signs = vDSP.limit(differences, limit: threshold.nextUp, withOutputConstant: 1)
            let differentPixelCount = (count + Int(vDSP.sum(signs))) / 2
            result.withLock {
                $0.differentPixelCount += differentPixelCount
                $0.maximumDeltaE = max($0.maximumDeltaE, maximumDeltaE)
            }
        }
        let (differentPixelCount, maximumDeltaE) = result.withLock { $0 }

        guard !isPrecise(options.precision, differentCount: differentPixelCount, of: pixelCount) else {
            return nil
        }
        let actualPixelPrecision = 1 - Double(differentPixelCount) / Double(pixelCount)
        // The actual perceptual precision is the perceptual precision of the pixel with the highest delta E.
        let minimumPerceptualPrecision = 1 - min(maximumDeltaE / 100, 1)
        return """
        The percentage of pixels that match \(actualPixelPrecision) is less than required \(options.precision)
        The lowest perceptual color precision \(minimumPerceptualPrecision) is less than required \(options.perceptualPrecision)
        """
    }

    /// Returns the difference between the two colors of every pixel.
    ///
    /// 0 means no difference, and 100 is the difference between black and white. Translucent colors
    /// are compared on black and on white, and the larger difference counts.
    private func deltaE(
        _ old: UnsafeMutableRawPointer,
        _ new: UnsafeMutableRawPointer,
        count: Int,
        in space: PerceptualColorSpace
    ) -> [Float] {
        // NB: Premultiplied components are the color on black.
        let oldColors = linearColors(old, count: count)
        let newColors = linearColors(new, count: count)
        let differencesOnBlack = deltaE94(labColors(oldColors, in: space), labColors(newColors, in: space))
        guard !isOpaque(oldColors) || !isOpaque(newColors) else {
            return differencesOnBlack
        }
        let differencesOnWhite = deltaE94(
            labColors(linearColors(onWhite(old, count: count)), in: space),
            labColors(linearColors(onWhite(new, count: count)), in: space)
        )
        return vDSP.maximum(differencesOnBlack, differencesOnWhite)
    }

    /// Blends premultiplied pixels with white.
    private func onWhite(_ pixels: UnsafeMutableRawPointer, count: Int) -> [UInt8] {
        array(count: count * 4) { result in
            var source = vImage_Buffer(
                data: pixels, height: 1, width: vImagePixelCount(count), rowBytes: count * 4
            )
            var destination = vImage_Buffer(
                data: result, height: 1, width: vImagePixelCount(count), rowBytes: count * 4
            )
            vImageFlatten_RGBA8888(
                &source, &destination, [255, 255, 255, 255], true, vImage_Flags(kvImageDoNotTile)
            )
        }
    }

    /// The linear value of every 8-bit component of an sRGB or Display P3 color.
    private let linearValues: [Float] = (0 ... 255).map { component in
        let value = Double(component) / 255
        return Float(value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
    }

    private func linearColors(_ pixels: UnsafeMutableRawPointer, count: Int) -> [Float] {
        array(count: count * 4) { result in
            var source = vImage_Buffer(
                data: pixels, height: 1, width: vImagePixelCount(count * 4), rowBytes: count * 4
            )
            var destination = vImage_Buffer(
                data: result, height: 1, width: vImagePixelCount(count * 4), rowBytes: count * 16
            )
            vImageLookupTable_Planar8toPlanarF(
                &source, &destination, linearValues, vImage_Flags(kvImageDoNotTile)
            )
        }
    }

    private func linearColors(_ pixels: [UInt8]) -> [Float] {
        var pixels = pixels
        return pixels.withUnsafeMutableBytes { bytes in
            bytes.baseAddress.map { linearColors($0, count: bytes.count / 4) } ?? []
        }
    }

    private func isOpaque(_ colors: [Float]) -> Bool {
        var minimumAlpha: Float = 1
        colors.withUnsafeBufferPointer { buffer in
            guard let start = buffer.baseAddress else {
                return
            }
            vDSP_minv(start + 3, 4, &minimumAlpha, vDSP_Length(buffer.count / 4))
        }
        return minimumAlpha == 1
    }

    /// Converts linear colors to CIELAB for the D65 white point, ignoring alpha.
    ///
    /// - Returns: The L* components of all pixels, then their a* and then their b* components.
    private func labColors(_ colors: [Float], in space: PerceptualColorSpace) -> [Float] {
        let count = colors.count / 4
        let xyz: [Float] = array(count: count * 3) {
            vDSP_mmul(colors, 1, space.xyzMatrix, 1, $0, 1, vDSP_Length(count), 3, 4)
        }

        // CIELAB uses the cube root above this limit, and its tangent below.
        let limit: Float = 216 / 24389
        var cubeRoots = vDSP.threshold(xyz, to: limit, with: .clampToThreshold)
        var length = Int32(cubeRoots.count)
        vvcbrtf(&cubeRoots, cubeRoots, &length)
        let tangents = vDSP.clip(xyz, to: -Float.greatestFiniteMagnitude ... limit)
        let values = vDSP.add(-2 / 29, vDSP.add(multiplication: (tangents, 841 / 108), cubeRoots))

        let labMatrix: [Float] = [
            0, 500, 0,
            116, -500, 200,
            0, 0, -200
        ]
        let lab: [Float] = array(count: count * 3) {
            vDSP_mmul(values, 1, labMatrix, 1, $0, 1, vDSP_Length(count), 3, 3)
        }
        return array(count: count * 3) {
            vDSP_mtrans(lab, 1, $0, 1, 3, vDSP_Length(count))
        }
    }

    /// Returns the CIE94 color difference of every pixel.
    ///
    /// Neither color is a standard to measure the other against, so the weights use the geometric mean
    /// of the two chromas, as CIE 116-1995 recommends. The result does not depend on the order.
    private func deltaE94(_ old: [Float], _ new: [Float]) -> [Float] {
        let count = old.count / 3
        let oldChroma = vDSP.hypot(old[count ..< count * 2], old[(count * 2)...])
        let newChroma = vDSP.hypot(new[count ..< count * 2], new[(count * 2)...])
        let squaredDifference = vDSP.square(vDSP.subtract(old, new))
        let squaredChromaDifference = vDSP.square(vDSP.subtract(oldChroma, newChroma))
        let squaredHueDifference = vDSP.threshold(
            vDSP.subtract(
                vDSP.add(squaredDifference[count ..< count * 2], squaredDifference[(count * 2)...]),
                squaredChromaDifference
            ),
            to: 0,
            with: .clampToThreshold
        )
        let meanChroma = vForce.sqrt(vDSP.multiply(oldChroma, newChroma))
        let chromaWeight = vDSP.square(vDSP.add(1, vDSP.multiply(0.045, meanChroma)))
        let hueWeight = vDSP.square(vDSP.add(1, vDSP.multiply(0.015, meanChroma)))
        return vForce.sqrt(
            vDSP.add(
                squaredDifference[..<count],
                vDSP.add(
                    vDSP.divide(squaredChromaDifference, chromaWeight),
                    vDSP.divide(squaredHueDifference, hueWeight)
                )
            )
        )
    }
#endif
