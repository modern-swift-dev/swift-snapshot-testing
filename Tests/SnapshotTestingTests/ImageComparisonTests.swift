#if os(macOS) || os(iOS) || os(tvOS)
    import CoreGraphics
    import SnapshotTesting
    import XCTest
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    /// Compares generated images, whose expected result is known without a reference file.
    final class ImageComparisonTests: XCTestCase {
        /// The expected values are CIE94 differences, computed from the CIE formula outside this package.
        @MainActor func testPerceptualPrecisionMeasuresCIE94Difference() throws {
            let cases: [(old: [CGFloat], new: [CGFloat], deltaE: Float)] = [
                // Light
                ([255, 255, 255], [242, 242, 247], 5.074),
                ([255, 255, 255], [250, 250, 250], 1.728),
                // Mid
                ([128, 128, 128], [138, 138, 138], 3.893),
                ([200, 80, 60], [190, 90, 70], 2.882),
                ([255, 0, 0], [240, 0, 0], 3.217),
                // Dark
                ([0, 0, 0], [5, 5, 5], 1.371),
                ([40, 10, 60], [45, 12, 55], 2.689)
            ]
            for (old, new, deltaE) in cases {
                let old = try image(old)
                let new = try image(new)
                let accepting = ImageSnapshotOptions(perceptualPrecision: 1 - (deltaE + 0.01) / 100)
                let rejecting = ImageSnapshotOptions(perceptualPrecision: 1 - (deltaE - 0.01) / 100)
                XCTAssertNil(message(old, new, accepting), "\(deltaE)")
                XCTAssertNotNil(message(old, new, rejecting), "\(deltaE)")
                XCTAssertNil(message(new, old, accepting), "\(deltaE)")
                XCTAssertNotNil(message(new, old, rejecting), "\(deltaE)")
            }
        }

        @MainActor func testPerceptualPrecisionDetectsChangedOpacity() throws {
            let options = ImageSnapshotOptions(perceptualPrecision: 0.5)
            // Black and transparent look the same on black, and white and transparent on white.
            for color: [CGFloat] in [[0, 0, 0], [255, 255, 255]] {
                XCTAssertNotNil(message(try image(color), try image(color, alpha: 0), options))
            }
        }

        @MainActor func testSingleChangedPixelFailsAtFullPrecision() throws {
            for (width, height) in [(1, 1), (100, 100), (5000, 5000)] {
                let old = try image([255, 255, 255], width: width, height: height)
                let new = try image([255, 255, 255], width: width, height: height, changedPixels: 1)
                XCTAssertNotNil(message(old, new, .init()), "\(width)x\(height)")
                XCTAssertNotNil(message(old, new, .init(perceptualPrecision: 0.98)), "\(width)x\(height)")
            }
        }

        @MainActor func testDifferentDisplayP3ColorsDoNotMatch() throws {
            let red = try image([255, 0, 0], in: CGColorSpace.displayP3)
            XCTAssertNil(message(red, red, .init()))
            XCTAssertNotNil(message(red, try image([250, 0, 0], in: CGColorSpace.displayP3), .init()))
            XCTAssertNotNil(message(red, try image([254, 0, 0], in: CGColorSpace.displayP3), .init()))
            XCTAssertNotNil(message(red, try image([254, 0, 0], in: CGColorSpace.displayP3), .init(precision: 0.99)))

            for color: [CGFloat] in [[255, 0, 0], [0, 255, 0]] {
                let displayP3 = try image(color, in: CGColorSpace.displayP3)
                let sRGB = try image(color)
                for options in [ImageSnapshotOptions(), .init(precision: 0.99), .init(perceptualPrecision: 0.98)] {
                    XCTAssertNotNil(message(displayP3, sRGB, options), "\(color)")
                    XCTAssertNotNil(message(sRGB, displayP3, options), "\(color)")
                }
            }
        }

        @MainActor func testSmallestColorDifferenceInOneColorSpaceIsDetected() throws {
            for colorSpace in [CGColorSpace.sRGB, CGColorSpace.displayP3, CGColorSpace.itur_2020] {
                let old = try image([0, 255, 0], in: colorSpace)
                let new = try image([1, 255, 0], in: colorSpace)
                XCTAssertNotNil(message(old, new, .init()), "\(colorSpace)")
            }
        }

        /// PNG optimizers store an image without colors with one component per pixel.
        @MainActor func testGrayscaleReferenceIsComparedExactly() throws {
            func gradient(in colorSpaceName: CFString, brightenedBy difference: Int = 0) throws -> PlatformImage {
                try drawnImage(in: colorSpaceName, width: 255, height: 1) { context in
                    let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
                    for x in 0 ..< 255 {
                        for component in 0 ..< 3 {
                            bytes[x * 4 + component] = UInt8(x + difference)
                        }
                        bytes[x * 4 + 3] = 255
                    }
                }
            }
            let grayImage = try XCTUnwrap(CGImage(
                width: 255,
                height: 1,
                bitsPerComponent: 8,
                bitsPerPixel: 8,
                bytesPerRow: 255,
                space: XCTUnwrap(CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)),
                bitmapInfo: [],
                provider: XCTUnwrap(CGDataProvider(data: Data(0 ..< 255) as CFData)),
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            ))
            let diffing = Diffing<PlatformImage>.image(options: .init())
            let reference = diffing.fromData(diffing.toData(platformImage(grayImage)))
            for colorSpace in [CGColorSpace.sRGB, CGColorSpace.displayP3] {
                XCTAssertNil(message(reference, try gradient(in: colorSpace), .init()), "\(colorSpace)")
                let brightened = try gradient(in: colorSpace, brightenedBy: 1)
                for options in [ImageSnapshotOptions(), .init(precision: 0.5), .init(perceptualPrecision: 0.9999)] {
                    XCTAssertNotNil(message(reference, brightened, options), "\(colorSpace), \(options)")
                    XCTAssertNotNil(message(brightened, reference, options), "\(colorSpace), \(options)")
                }
            }
        }

        /// PNG files store some profiles, like the ones of many displays, as an equivalent one.
        @MainActor func testMatchingImageIsNotEncoded() throws {
            /// Noise takes long to encode, but not to compare.
            func noise(changing changedComponent: Int? = nil) throws -> PlatformImage {
                try drawnImage(in: CGColorSpace.adobeRGB1998, width: 1000, height: 1000) { context in
                    let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
                    var value: UInt32 = 1
                    for index in 0 ..< 4_000_000 {
                        value = value &* 1_664_525 &+ 1_013_904_223
                        bytes[index] = index % 4 == 3 ? 255 : UInt8(value >> 24)
                    }
                    if let changedComponent {
                        bytes[changedComponent] ^= 1
                    }
                }
            }
            let image = try noise()
            let diffing = Diffing<PlatformImage>.image(options: .init())
            let reference = diffing.fromData(diffing.toData(image))
            // The shortest processor time. Unlike the elapsed time, other processes hardly change it.
            func processorTime(_ body: () -> Void) -> UInt64 {
                (0 ..< 5).map { _ in
                    let start = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
                    autoreleasepool(invoking: body)
                    return clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - start
                }.min() ?? 0
            }
            // NB: The first comparison also decodes the reference.
            XCTAssertNil(diffing.diffV2(reference, image)?.0)
            let compared = processorTime { _ = diffing.diffV2(reference, image) }
            let encoded = processorTime { _ = diffing.toData(image) }
            XCTAssertLessThan(compared, encoded / 2)
            XCTAssertNotNil(diffing.diffV2(reference, try noise(changing: 0)))
        }

        @MainActor func testSameColorsInTwoColorSpacesMatch() throws {
            let levels: [CGFloat] = stride(from: 0, through: 255, by: 17).map { CGFloat($0) / 255 }
            let colors: [[CGFloat]] = levels.flatMap { red in levels.flatMap { green in levels.map { blue in [red, green, blue, 1] } } }
            func colorChart(in colorSpaceName: CFString) throws -> PlatformImage {
                let sRGB = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
                return try drawnImage(in: colorSpaceName, width: colors.count, height: 1) { context in
                    for (index, components) in colors.enumerated() {
                        context.setFillColor(try XCTUnwrap(CGColor(colorSpace: sRGB, components: components)))
                        context.fill(CGRect(x: index, y: 0, width: 1, height: 1))
                    }
                }
            }
            let sRGB = try colorChart(in: CGColorSpace.sRGB)
            let displayP3 = try colorChart(in: CGColorSpace.displayP3)
            for options in [
                ImageSnapshotOptions(), .init(precision: 0.99), .init(perceptualPrecision: 0.98),
                // A lower precision never rejects images that a higher one accepts.
                .init(perceptualPrecision: 0.9999)
            ] {
                XCTAssertNil(message(sRGB, displayP3, options), "\(options)")
                XCTAssertNil(message(displayP3, sRGB, options), "\(options)")
            }
        }

        @MainActor func testExtendedRangeImagesKeepWideColors() throws {
            let displayP3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
            func render(red: CGFloat, green: CGFloat, blue: CGFloat) throws -> CGImage {
                let context = try XCTUnwrap(CGContext(
                    data: nil,
                    width: 4,
                    height: 4,
                    bitsPerComponent: 16,
                    bytesPerRow: 0,
                    space: XCTUnwrap(CGColorSpace(name: CGColorSpace.extendedSRGB)),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
                ))
                context.setFillColor(
                    try XCTUnwrap(CGColor(colorSpace: displayP3, components: [red, green, blue, 1]))
                )
                context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
                return try XCTUnwrap(context.makeImage())
            }
            func assertWideColorsAreKept(
                _ diffing: Diffing<PlatformImage>, _ platformImage: (CGImage) -> PlatformImage
            ) throws {
                let new = platformImage(try render(red: 1, green: 0, blue: 0))
                let reference = diffing.fromData(diffing.toData(new))
                XCTAssertNil(diffing.diffV2(reference, new)?.0)
                let displayP3Red = try image([255, 0, 0], in: CGColorSpace.displayP3, width: 4, height: 4)
                XCTAssertNil(diffing.diffV2(reference, displayP3Red)?.0)
                // The closest sRGB color, and a slightly different color outside sRGB.
                for (red, green, blue) in [(0.918, 0.2, 0.137), (0.98, 0, 0)] {
                    XCTAssertNotNil(
                        diffing.diffV2(reference, platformImage(try render(red: red, green: green, blue: blue)))
                    )
                }
            }
            #if os(macOS)
                try assertWideColorsAreKept(.image) { NSImage(cgImage: $0, size: NSSize(width: 4, height: 4)) }
            #else
                try assertWideColorsAreKept(.image(scale: 1)) { UIImage(cgImage: $0) }
                try assertWideColorsAreKept(.image(scale: 1, orientationComparison: .rendered)) {
                    UIImage(cgImage: $0, scale: 1, orientation: .right)
                }
            #endif
        }

        @MainActor func testImageExactlyAtRequiredPrecisionMatches() throws {
            // The percentage of different pixels, and the precision that accepts just as many.
            let cases: [(percentage: Int, precision: Float)] = [
                (1, 0.99), (2, 0.98), (3, 0.97), (5, 0.95), (10, 0.9), (50, 0.5)
            ]
            for (width, height) in [(10, 10), (100, 30), (1000, 100)] {
                // All four components of a transparent pixel differ from the ones of a white pixel.
                let old = try image([255, 255, 255], width: width, height: height)
                func new(differentPixels: Int) throws -> PlatformImage {
                    try drawnImage(width: width, height: height) { context in
                        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
                        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                        let rows = differentPixels / width
                        context.clear(CGRect(x: 0, y: 0, width: width, height: rows))
                        context.clear(CGRect(x: 0, y: rows, width: differentPixels % width, height: 1))
                    }
                }
                for (percentage, precision) in cases {
                    let atLimit = try new(differentPixels: width * height * percentage / 100)
                    let belowLimit = try new(differentPixels: width * height * percentage / 100 + 1)
                    for perceptualPrecision: Float in [1, 0.98] {
                        let options = ImageSnapshotOptions(
                            precision: precision, perceptualPrecision: perceptualPrecision
                        )
                        let description = "\(width)x\(height), \(options)"
                        XCTAssertNil(message(old, atLimit, options), description)
                        XCTAssertNotNil(message(old, belowLimit, options), description)
                    }
                }
            }
        }

        @MainActor func testPrecisionOfZeroAcceptsAnyColor() throws {
            // The CIE94 difference of blue and yellow is larger than the one of black and white.
            let blue = try image([0, 0, 255])
            for color: [CGFloat] in [[255, 255, 0], [0, 255, 0], [0, 0, 0], [255, 255, 255]] {
                let color = try image(color)
                XCTAssertNil(message(blue, color, .init(perceptualPrecision: 0)))
                XCTAssertNil(message(blue, color, .init(precision: 0)))
            }
            XCTAssertNil(message(blue, try image([0, 0, 0], alpha: 0), .init(perceptualPrecision: 0)))
        }

        @MainActor func testInvalidPrecisionFails() throws {
            let white = try image([255, 255, 255])
            let black = try image([0, 0, 0])
            for (value, description): (Float, String) in [
                (.nan, "nan"), (-0.01, "-0.01"), (1.01, "1.01"), (.infinity, "inf"), (-.infinity, "-inf")
            ] {
                for new in [white, black] {
                    XCTAssertEqual(
                        message(white, new, .init(precision: value)),
                        "The precision must be a number from 0 to 1, but it is \(description)."
                    )
                    XCTAssertEqual(
                        message(white, new, .init(perceptualPrecision: value)),
                        "The perceptual precision must be a number from 0 to 1, but it is \(description)."
                    )
                }
            }
        }

        @MainActor func testSizeMismatchReportsPixelsAndScale() throws {
            let image = try image([255, 255, 255], width: 4, height: 2)
            let largeImage = try self.image([255, 255, 255], width: 8, height: 4)
            #if os(macOS)
                let scaledImage = largeImage
                scaledImage.size = image.size
            #else
                let scaledImage = UIImage(cgImage: try XCTUnwrap(largeImage.cgImage), scale: 2, orientation: .up)
            #endif
            XCTAssertEqual(scaledImage.size, image.size)
            XCTAssertEqual(
                message(image, scaledImage, .init()),
                """
                Newly-taken snapshot (8x4 pixels at scale 2.0) does not match reference (4x2 pixels at scale 1.0).
                """
            )
        }

        @MainActor func testDifferenceImageShowsEveryChangedPixel() throws {
            /// Every image has a row of pixels, and the first one is the same in both images.
            func row(_ pixels: [[CGFloat]]) throws -> PlatformImage {
                try drawnImage(width: pixels.count, height: 1) { context in
                    for (index, pixel) in pixels.enumerated() {
                        context.setFillColor(red: pixel[0] / 255, green: pixel[1] / 255, blue: pixel[2] / 255, alpha: pixel[3])
                        context.fill(CGRect(x: index, y: 0, width: 1, height: 1))
                    }
                }
            }
            let white: [CGFloat] = [255, 255, 255, 1]
            let cases: [(name: String, old: [[CGFloat]], new: [[CGFloat]])] = [
                ("one small change", [white, white], [white, [254, 255, 255, 1]]),
                ("a small and a large change", [white, white, white], [white, [255, 254, 255, 1], [0, 0, 0, 1]]),
                ("only alpha", [white, [0, 0, 0, 1], [0, 0, 0, 1]], [white, [0, 0, 0, 0.5], [0, 0, 0, 0]]),
                ("a larger new image", [white], [white, white, [0, 0, 0, 1]]),
                ("a larger reference", [white, white, [0, 0, 0, 1]], [white])
            ]
            for (name, old, new) in cases {
                for options in [ImageSnapshotOptions(), .init(perceptualPrecision: 0.999)] {
                    let result = try XCTUnwrap(
                        Diffing<PlatformImage>.image(options: options).diffV2(row(old), row(new)), name
                    )
                    let pixels = try differenceImagePixels(result.1)
                    XCTAssertEqual(pixels.count, max(old.count, new.count), name)
                    XCTAssertEqual(pixels.first, 0, name)
                    // A darker gray is hard to tell from black.
                    XCTAssertTrue(pixels.dropFirst().allSatisfy { $0 > 100 }, "\(name): \(pixels)")
                }
            }

            // Images in different color spaces.
            for perceptualPrecision: Float in [1, 0.9999] {
                let result = try XCTUnwrap(
                    Diffing<PlatformImage>.image(options: .init(perceptualPrecision: perceptualPrecision)).diffV2(
                        image([200, 80, 60], width: 2, height: 1),
                        image([190, 90, 70], in: CGColorSpace.displayP3, width: 2, height: 1)
                    )
                )
                XCTAssertTrue(try differenceImagePixels(result.1).allSatisfy { $0 > 100 })
            }

            // All pixels changed by the same amount.
            let result = try XCTUnwrap(
                Diffing<PlatformImage>.image.diffV2(row([white, white]), row([[250, 255, 255, 1], [250, 255, 255, 1]]))
            )
            XCTAssertTrue(try differenceImagePixels(result.1).allSatisfy { $0 > 100 })
        }

        @MainActor func testLowBitDepthImagesCanBeOpaque() throws {
            for bitsPerComponent in [1, 2, 4] {
                // Alternates between black and white pixels.
                let row: UInt8 = [1: 0b0101_0101, 2: 0b0011_0011, 4: 0b0000_1111][bitsPerComponent, default: 0]
                let provider = try XCTUnwrap(CGDataProvider(data: Data([row]) as CFData))
                let lowDepthImage = try XCTUnwrap(CGImage(
                    width: 8 / bitsPerComponent,
                    height: 1,
                    bitsPerComponent: bitsPerComponent,
                    bitsPerPixel: bitsPerComponent,
                    bytesPerRow: 1,
                    space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: [],
                    provider: provider,
                    decode: nil,
                    shouldInterpolate: false,
                    intent: .defaultIntent
                ))
                let expected = try drawnImage(width: 8 / bitsPerComponent, height: 1) { context in
                    for x in 0 ..< context.width {
                        context.setFillColor(gray: CGFloat(x % 2), alpha: 1)
                        context.fill(CGRect(x: x, y: 0, width: 1, height: 1))
                    }
                }
                #if os(macOS)
                    let image = NSImage(cgImage: lowDepthImage, size: NSSize(width: 0.5, height: 0.5))
                #else
                    let image = UIImage(cgImage: lowDepthImage)
                #endif
                let opaqueImage = try snapshotImage(of: image, as: .image(isOpaque: true))
                XCTAssertNil(message(expected, opaqueImage, .init()), "\(bitsPerComponent)")
            }
        }

        #if os(macOS)
            @MainActor func testImageWithoutContentFails() throws {
                let emptyImage = NSImage()
                let image = try image([255, 255, 255])
                XCTAssertEqual(message(image, emptyImage, .init()), "Newly-taken snapshot has no content.")
                XCTAssertEqual(message(emptyImage, image, .init()), "Reference image has no content.")
                for isOpaque in [false, true] {
                    XCTAssertEqual(
                        verifySnapshot(of: emptyImage, as: .image(isOpaque: isOpaque)), "The image has no content."
                    )
                }
            }
        #else
            @MainActor func testCoreImageBackedImageMatchesItsReference() throws {
                func image(_ color: CIColor, scale: CGFloat = 2) -> UIImage {
                    let extent = CGRect(x: 0, y: 0, width: 8, height: 4)
                    return UIImage(ciImage: CIImage(color: color).cropped(to: extent), scale: scale, orientation: .up)
                }
                let diffing = Diffing<UIImage>.image(scale: 2)
                for color in [CIColor.green, CIColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 0.5)] {
                    let new = image(color)
                    XCTAssertNil(new.cgImage)
                    let reference = diffing.fromData(diffing.toData(new))
                    XCTAssertEqual(reference.size, CGSize(width: 4, height: 2))
                    XCTAssertNil(diffing.diffV2(reference, new)?.0)
                    XCTAssertNotNil(diffing.diffV2(reference, image(.red)))
                }
                let green = try self.image([0, 255, 0], width: 8, height: 4)
                XCTAssertNil(message(green, image(.green, scale: 1), .init()))
            }
        #endif

        @MainActor func testMemoryStaysFlatOverManyComparisons() throws {
            let old = try image([255, 255, 255], width: 1000, height: 1000)
            let new = try image([255, 255, 255], width: 1000, height: 1000, changedPixels: 100)
            let passing = ImageSnapshotOptions(precision: 0.9, perceptualPrecision: 0.98)
            XCTAssertNil(message(old, new, passing))
            XCTAssertNotNil(message(old, new, .init()))
            let initialFootprint = try memoryFootprint()
            for _ in 0 ..< 20 {
                XCTAssertNil(message(old, new, passing))
                XCTAssertNotNil(message(old, new, .init()))
            }
            // Every image holds 4 MB of pixels, so keeping one per comparison adds 160 MB.
            XCTAssertLessThan(try memoryFootprint() - initialFootprint, 40_000_000)
        }

        @MainActor private func message(
            _ old: PlatformImage,
            _ new: PlatformImage,
            _ options: ImageSnapshotOptions
        ) -> String? {
            Diffing<PlatformImage>.image(options: options).diffV2(old, new)?.0
        }

        /// Returns the brightness of every pixel in the difference image, from 0 to 255.
        private func differenceImagePixels(_ attachments: [DiffAttachment]) throws -> [UInt8] {
            guard case let .data(data, "difference.png")? = attachments.last else {
                XCTFail("Expected a difference image.")
                return []
            }
            return try pixels(of: XCTUnwrap(PlatformImage(data: data))).joined().map { $0[0] }
        }

        /// An image filled with 8-bit components, whose first pixels in the top row are black.
        private func image(
            _ components: [CGFloat],
            alpha: CGFloat = 1,
            in colorSpaceName: CFString = CGColorSpace.sRGB,
            width: Int = 16,
            height: Int = 16,
            changedPixels: Int = 0
        ) throws -> PlatformImage {
            try drawnImage(in: colorSpaceName, width: width, height: height) { context in
                let color = try XCTUnwrap(CGColor(
                    colorSpace: XCTUnwrap(context.colorSpace),
                    components: components.map { $0 / 255 } + [alpha]
                ))
                context.setFillColor(color)
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
                context.fill(CGRect(x: 0, y: height - 1, width: changedPixels, height: 1))
            }
        }

        private func memoryFootprint() throws -> Int {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(
                MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
            )
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            XCTAssertEqual(status, KERN_SUCCESS)
            return Int(info.phys_footprint)
        }
    }
#endif
