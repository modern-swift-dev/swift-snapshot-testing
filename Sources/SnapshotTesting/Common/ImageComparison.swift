#if os(iOS) || os(tvOS) || os(macOS)
    import Accelerate
    import CoreGraphics

    /// Compares the colors of two images of the same size.
    ///
    /// Both contexts have 8-bit premultiplied RGBA components in sRGB, and no padding between rows.
    ///
    /// - Returns: A failure message, or `nil` if enough pixels are similar.
    func perceptuallyCompare(
        _ old: CGContext, _ new: CGContext, pixelPrecision: Float, perceptualPrecision: Float
    ) -> String? {
        guard let oldData = old.data, let newData = new.data else {
            return "Newly-taken snapshot's data could not be processed."
        }
        let threshold = (1 - perceptualPrecision) * 100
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
            let differences = deltaE(oldPixels, newPixels, count: count)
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

        let actualPixelPrecision = 1 - Double(differentPixelCount) / Double(pixelCount)
        guard actualPixelPrecision < Double(pixelPrecision) else {
            return nil
        }
        // The actual perceptual precision is the perceptual precision of the pixel with the highest delta E.
        let minimumPerceptualPrecision = 1 - min(maximumDeltaE / 100, 1)
        return """
        The percentage of pixels that match \(actualPixelPrecision) is less than required \(pixelPrecision)
        The lowest perceptual color precision \(minimumPerceptualPrecision) is less than required \(perceptualPrecision)
        """
    }

    /// Returns the difference between the two colors of every pixel.
    ///
    /// 0 means no difference, and 100 is the difference between black and white. Translucent colors
    /// are compared on black and on white, and the larger difference counts.
    private func deltaE(
        _ old: UnsafeMutableRawPointer, _ new: UnsafeMutableRawPointer, count: Int
    ) -> [Float] {
        // NB: Premultiplied components are the color on black.
        let oldColors = linearColors(old, count: count)
        let newColors = linearColors(new, count: count)
        let differencesOnBlack = deltaE94(labColors(oldColors), labColors(newColors))
        guard !isOpaque(oldColors) || !isOpaque(newColors) else {
            return differencesOnBlack
        }
        let differencesOnWhite = deltaE94(
            labColors(linearColors(onWhite(old, count: count))),
            labColors(linearColors(onWhite(new, count: count)))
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

    /// The linear value of every 8-bit component of an sRGB color.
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

    /// Converts linear sRGB colors to CIELAB for the D65 white point, ignoring alpha.
    ///
    /// - Returns: The L* components of all pixels, then their a* and then their b* components.
    private func labColors(_ colors: [Float]) -> [Float] {
        let count = colors.count / 4
        // The sRGB to XYZ matrix of IEC 61966-2-1, divided by its white point and transposed.
        let xyzMatrix: [Float] = [
            0.433950, 0.212673, 0.017757,
            0.376210, 0.715152, 0.109468,
            0.189840, 0.072175, 0.872775,
            0, 0, 0
        ]
        let xyz: [Float] = array(count: count * 3) {
            vDSP_mmul(colors, 1, xyzMatrix, 1, $0, 1, vDSP_Length(count), 3, 4)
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
