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
