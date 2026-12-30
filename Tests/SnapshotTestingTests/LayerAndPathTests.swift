#if os(macOS) || os(iOS) || os(tvOS)
    import QuartzCore
    import SnapshotTesting
    import XCTest
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    final class LayerAndPathTests: XCTestCase {
        // MARK: Descriptions

        @MainActor func testPathDescriptionsMatchAcrossTypes() throws {
            let expected = """
            MoveTo (0.0, 0.0)
            QuadCurveTo (5.0, 9.0) (10.0, 0.0)
            CurveTo (11.0, 1.0) (12.0, 2.0) (13.0, 3.5)
            LineTo (0.0, -1234.568)
            Close\u{20}
            LineTo (1.0, 1.0)

            MoveTo (20.0, 20.0)
            LineTo (30.0, 20.0)
            Close\u{20}

            """
            let cgPath = CGMutablePath()
            cgPath.move(to: .zero)
            cgPath.addQuadCurve(to: CGPoint(x: 10, y: 0), control: CGPoint(x: 5, y: 9))
            cgPath.addCurve(
                to: CGPoint(x: 13, y: 3.5), control1: CGPoint(x: 11, y: 1), control2: CGPoint(x: 12, y: 2)
            )
            cgPath.addLine(to: CGPoint(x: -0.0001, y: -1234.5678))
            cgPath.closeSubpath()
            cgPath.addLine(to: CGPoint(x: 1, y: 1))
            cgPath.move(to: CGPoint(x: 20, y: 20))
            cgPath.addLine(to: CGPoint(x: 30, y: 20))
            cgPath.closeSubpath()
            XCTAssertEqual(try snapshotText(of: cgPath, as: .elementsDescription), expected)

            #if os(macOS)
                guard #available(macOS 14, *) else {
                    throw XCTSkip("NSBezierPath has no quadratic curves.")
                }
                let path = NSBezierPath()
                path.move(to: .zero)
                path.curve(to: NSPoint(x: 10, y: 0), controlPoint: NSPoint(x: 5, y: 9))
                path.curve(
                    to: NSPoint(x: 13, y: 3.5),
                    controlPoint1: NSPoint(x: 11, y: 1),
                    controlPoint2: NSPoint(x: 12, y: 2)
                )
                path.line(to: NSPoint(x: -0.0001, y: -1234.5678))
                path.close()
                path.line(to: NSPoint(x: 1, y: 1))
                path.move(to: NSPoint(x: 20, y: 20))
                path.line(to: NSPoint(x: 30, y: 20))
                path.close()
            #else
                let path = UIBezierPath()
                path.move(to: .zero)
                path.addQuadCurve(to: CGPoint(x: 10, y: 0), controlPoint: CGPoint(x: 5, y: 9))
                path.addCurve(
                    to: CGPoint(x: 13, y: 3.5),
                    controlPoint1: CGPoint(x: 11, y: 1),
                    controlPoint2: CGPoint(x: 12, y: 2)
                )
                path.addLine(to: CGPoint(x: -0.0001, y: -1234.5678))
                path.close()
                path.addLine(to: CGPoint(x: 1, y: 1))
                path.move(to: CGPoint(x: 20, y: 20))
                path.addLine(to: CGPoint(x: 30, y: 20))
                path.close()
            #endif
            XCTAssertEqual(try snapshotText(of: path, as: .elementsDescription), expected)
        }

        @MainActor func testClosingAPathTwiceIsDescribedOnce() throws {
            let expected = """
            MoveTo (1.0, 1.0)
            LineTo (2.0, 2.0)
            Close\u{20}
            LineTo (3.0, 3.0)

            """
            let cgPath = CGMutablePath()
            #if os(macOS)
                let path = NSBezierPath()
                path.move(to: NSPoint(x: 1, y: 1))
                path.line(to: NSPoint(x: 2, y: 2))
            #else
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 1, y: 1))
                path.addLine(to: CGPoint(x: 2, y: 2))
            #endif
            cgPath.move(to: CGPoint(x: 1, y: 1))
            cgPath.addLine(to: CGPoint(x: 2, y: 2))
            for _ in 0 ..< 2 {
                cgPath.closeSubpath()
                path.close()
            }
            cgPath.addLine(to: CGPoint(x: 3, y: 3))
            #if os(macOS)
                path.line(to: NSPoint(x: 3, y: 3))
            #else
                path.addLine(to: CGPoint(x: 3, y: 3))
            #endif
            XCTAssertEqual(try snapshotText(of: cgPath, as: .elementsDescription), expected)
            XCTAssertEqual(try snapshotText(of: path, as: .elementsDescription), expected)
        }

        /// Only `NSBezierPath` adds this move by itself. In other paths, it is part of the path.
        @MainActor func testMoveToTheStartOfAClosedSubpathIsDescribed() throws {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 1, y: 1))
            path.addLine(to: CGPoint(x: 2, y: 2))
            path.closeSubpath()
            path.move(to: CGPoint(x: 1, y: 1))
            path.addLine(to: CGPoint(x: 3, y: 3))
            let expected = """
            MoveTo (1.0, 1.0)
            LineTo (2.0, 2.0)
            Close\u{20}

            MoveTo (1.0, 1.0)
            LineTo (3.0, 3.0)

            """
            XCTAssertEqual(try snapshotText(of: path, as: .elementsDescription), expected)
            #if !os(macOS)
                XCTAssertEqual(
                    try snapshotText(of: UIBezierPath(cgPath: path), as: .elementsDescription), expected
                )
            #endif
        }

        #if os(macOS)
            /// The language of a process cannot change, so run the test above in one that uses Arabic digits.
            @MainActor func testPathDescriptionsDoNotDependOnTheLanguage() throws {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
                process.arguments = [
                    "xctest",
                    "-AppleLocale", "ar_EG",
                    "-AppleLanguages", "(ar)",
                    "-XCTest", "SnapshotTestingTests.LayerAndPathTests/testPathDescriptionsMatchAcrossTypes",
                    Bundle(for: Self.self).bundlePath
                ]
                let output = Pipe()
                process.standardOutput = output
                process.standardError = output
                try process.run()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let text = try XCTUnwrap(String(bytes: data, encoding: .utf8))
                XCTAssertEqual(process.terminationStatus, 0, text)
                XCTAssertTrue(text.contains("Executed 1 test"), text)
            }
        #endif

        // MARK: Layers

        @MainActor func testLayerImageIncludesBoundsOrigin() throws {
            func layer(boundsOrigin: CGPoint) -> CALayer {
                let layer = CALayer()
                layer.bounds = CGRect(origin: boundsOrigin, size: CGSize(width: 10, height: 10))
                layer.backgroundColor = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
                let sublayer = CALayer()
                sublayer.frame = CGRect(x: boundsOrigin.x, y: boundsOrigin.y, width: 5, height: 10)
                sublayer.backgroundColor = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
                layer.addSublayer(sublayer)
                return layer
            }
            for origin in [CGPoint.zero, CGPoint(x: 100, y: 200), CGPoint(x: -30, y: -40)] {
                let pixels = try pixels(of: snapshotImage(of: layer(boundsOrigin: origin), as: .image))
                XCTAssertEqual(pixels.first?.first, [255, 0, 0, 255], "\(origin)")
                XCTAssertEqual(pixels.last?.last, [0, 0, 255, 255], "\(origin)")
            }
        }

        #if os(macOS)
            @MainActor func testLayerImageDoesNotDependOnTheDisplay() throws {
                let layer = CALayer()
                layer.bounds = CGRect(x: 0, y: 0, width: 10, height: 6)
                layer.backgroundColor = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
                let image = try snapshotImage(of: layer, as: .image)
                let cgImage = try XCTUnwrap(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
                XCTAssertEqual(image.size, CGSize(width: 10, height: 6))
                XCTAssertEqual(cgImage.width, 20)
                XCTAssertEqual(cgImage.height, 12)
                XCTAssertEqual(cgImage.colorSpace?.name, CGColorSpace.sRGB)
            }

            @MainActor func testLayersCanDrawWithAppKit() throws {
                let size = CGSize(width: 20, height: 20)
                let red: [UInt8] = [255, 0, 0, 255]
                let layer = AppKitLayer()
                layer.bounds.size = size
                layer.setNeedsDisplay()
                XCTAssertTrue(try pixels(of: snapshotImage(of: layer, as: .image)).joined().allSatisfy { $0 == red })

                let superlayer = CALayer()
                superlayer.bounds.size = size
                let sublayer = AppKitLayer()
                sublayer.frame.size = size
                sublayer.setNeedsDisplay()
                superlayer.addSublayer(sublayer)
                XCTAssertTrue(
                    try pixels(of: snapshotImage(of: superlayer, as: .image)).joined().allSatisfy { $0 == red }
                )

                let textLayer = CALayer()
                textLayer.bounds.size = size
                let delegate = TextDrawingDelegate()
                textLayer.delegate = delegate
                textLayer.setNeedsDisplay()
                let text = try pixels(of: snapshotImage(of: textLayer, as: .image))
                XCTAssertTrue(text.joined().contains(red))
                // The text is upright if only the vertical line of the L is in the top row.
                let rows = text.map { row in row.filter { $0[3] > 127 }.count }.filter { $0 > 0 }
                XCTAssertLessThan(try XCTUnwrap(rows.first), try XCTUnwrap(rows.last))
                XCTAssertNil(NSGraphicsContext.current)
            }

            @MainActor func testBezierPathImageDoesNotMovePath() throws {
                let path = NSBezierPath(rect: NSRect(x: 30, y: 40, width: 10, height: 10))
                _ = try snapshotImage(of: path, as: .image)
                XCTAssertEqual(path.bounds, NSRect(x: 30, y: 40, width: 10, height: 10))
            }
        #endif

        // MARK: Strokes

        @MainActor func testStrokesAreDrawnInFull() throws {
            func line(to point: CGPoint) -> CGPath {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: 20, y: 30))
                path.addLine(to: CGPoint(x: 20 + point.x, y: 30 + point.y))
                return path
            }
            let square = CGPath(rect: CGRect(x: 0, y: 0, width: 10, height: 10), transform: nil)
            // The line is 1 point wide, and half of it is outside the path.
            let cases: [(name: String, path: CGPath, width: Int, height: Int)] = [
                ("horizontal", line(to: CGPoint(x: 10, y: 0)), 10, 1),
                ("vertical", line(to: CGPoint(x: 0, y: 10)), 1, 10),
                ("square", square, 11, 11)
            ]
            // NB: Antialiasing can round the opacity of a corner to 254.
            for (name, path, width, height) in cases {
                let pixels = try pixels(of: snapshotImage(of: path, as: .image(drawingMode: .stroke)))
                XCTAssertEqual(pixels.count, height * scale, name)
                XCTAssertEqual(pixels.first?.count, width * scale, name)
                XCTAssertTrue(pixels[0].allSatisfy { $0[3] >= 254 }, name)
                XCTAssertTrue(pixels[pixels.count - 1].allSatisfy { $0[3] >= 254 }, name)
                XCTAssertTrue(pixels.allSatisfy { $0[0][3] >= 254 && $0[$0.count - 1][3] >= 254 }, name)
            }
            let filled = try pixels(of: snapshotImage(of: square, as: .image(drawingMode: .fill)))
            XCTAssertEqual(filled.count, 10 * scale)
            let both = try pixels(of: snapshotImage(of: square, as: .image(drawingMode: .fillStroke)))
            XCTAssertEqual(both.count, 11 * scale)
            XCTAssertTrue(both.joined().allSatisfy { $0[3] >= 254 })
        }

        // MARK: Sizes

        @MainActor func testEmptyAndInfiniteSizesFail() {
            func message(_ value: String, _ size: String) -> String {
                "Could not render a \(value) of size \(size). Its width and height must be positive and finite."
            }
            let layer = CALayer()
            XCTAssertEqual(verifySnapshot(of: layer, as: .image), message("layer", "(0.0, 0.0)"))
            layer.bounds.size = CGSize(width: CGFloat.infinity, height: 10)
            XCTAssertEqual(verifySnapshot(of: layer, as: .image), message("layer", "(inf, 10.0)"))

            let line = CGMutablePath()
            line.move(to: .zero)
            line.addLine(to: CGPoint(x: 10, y: 0))
            let infinite = CGPath(
                rect: CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 10), transform: nil
            )
            XCTAssertEqual(verifySnapshot(of: CGMutablePath() as CGPath, as: .image), message("path", "(0.0, 0.0)"))
            XCTAssertEqual(
                verifySnapshot(of: CGMutablePath() as CGPath, as: .image(drawingMode: .stroke)),
                message("path", "(0.0, 0.0)")
            )
            XCTAssertEqual(verifySnapshot(of: line as CGPath, as: .image), message("path", "(10.0, 0.0)"))
            XCTAssertEqual(verifySnapshot(of: infinite, as: .image), message("path", "(inf, 10.0)"))

            // This size is valid, but no image can be this large.
            let hugeSize = CGSize(width: 1e300, height: 10)
            layer.bounds.size = hugeSize
            let huge = CGPath(rect: CGRect(origin: .zero, size: hugeSize), transform: nil)
            #if os(macOS)
                let hugeBezierPath = NSBezierPath(rect: CGRect(origin: .zero, size: hugeSize))
            #else
                let hugeBezierPath = UIBezierPath(rect: CGRect(origin: .zero, size: hugeSize))
            #endif
            XCTAssertEqual(
                verifySnapshot(of: layer, as: .image), "Could not render a layer of size (1e+300, 10.0)."
            )
            XCTAssertEqual(
                verifySnapshot(of: huge, as: .image), "Could not render a path of size (1e+300, 10.0)."
            )
            XCTAssertEqual(
                verifySnapshot(of: hugeBezierPath, as: .image), "Could not render a path of size (1e+300, 10.0)."
            )

            #if os(macOS)
                XCTAssertEqual(verifySnapshot(of: NSBezierPath(), as: .image), message("path", "(0.0, 0.0)"))
            #else
                XCTAssertEqual(verifySnapshot(of: UIBezierPath(), as: .image), message("path", "(0.0, 0.0)"))
            #endif
        }

        // MARK: Leaks

        @MainActor func testDescriptionsAreReleased() throws {
            weak var description: NSMutableString?
            try autoreleasepool {
                let view = DescribedView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
                description = view.text
                XCTAssertEqual(try snapshotText(of: view, as: .recursiveDescription), "Text")
            }
            XCTAssertNil(description)

            #if !os(macOS)
                for strategy in [Snapshotting<DescribedViewController, String>.hierarchy, .recursiveDescription] {
                    weak var hierarchy: NSMutableString?
                    weak var description: NSMutableString?
                    try autoreleasepool {
                        let viewController = DescribedViewController()
                        hierarchy = viewController.text
                        description = (viewController.view as? DescribedView)?.text
                        XCTAssertEqual(try snapshotText(of: viewController, as: strategy), "Text")
                    }
                    XCTAssertNil(hierarchy)
                    XCTAssertNil(description)
                }
            #endif
        }

        // MARK: Helpers

        #if os(macOS)
            private let scale = 2
        #else
            private let scale = 1
        #endif
    }

    #if os(macOS)
        private final class AppKitLayer: CALayer {
            override func draw(in _: CGContext) {
                NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
                NSBezierPath(rect: bounds).fill()
            }
        }

        private final class TextDrawingDelegate: NSObject, CALayerDelegate {
            func draw(_: CALayer, in _: CGContext) {
                NSString(string: "L").draw(at: .zero, withAttributes: [
                    .font: NSFont.boldSystemFont(ofSize: 16),
                    .foregroundColor: NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
                ])
            }
        }
    #endif

    // Describes itself with a string that a test can observe.
    #if os(macOS)
        private final class DescribedView: NSView {
            let text = NSMutableString(string: "Text")

            @objc(_subtreeDescription) func snapshotDescription() -> NSString {
                text
            }
        }
    #else
        private final class DescribedView: UIView {
            let text = NSMutableString(string: "Text")

            @objc(recursiveDescription) func snapshotDescription() -> NSString {
                text
            }
        }

        private final class DescribedViewController: UIViewController {
            let text = NSMutableString(string: "Text")

            override func loadView() {
                view = DescribedView()
            }

            @objc(_printHierarchy) func snapshotHierarchy() -> NSString {
                text
            }
        }
    #endif
#endif
