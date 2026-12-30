#if os(macOS)
    import AppKit
    import Cocoa

    @MainActor public extension Snapshotting where Value == NSBezierPath, Format == NSImage {
        /// A snapshot strategy for comparing bezier paths based on pixel equality.
        static var image: Snapshotting {
            .image()
        }

        /// A snapshot strategy for comparing bezier paths based on pixel equality.
        ///
        /// <!-- sample: macOS -->
        /// ``` swift
        /// // Match reference perfectly.
        /// assertSnapshot(of: path, as: .image)
        ///
        /// // Allow for a 1% pixel difference.
        /// assertSnapshot(of: path, as: .image(options: .init(precision: 0.99)))
        /// ```
        ///
        /// - Parameters:
        ///   - options: The image comparison options.
        static func image(options: ImageSnapshotOptions = .init()) -> Snapshotting {
            SimplySnapshotting.image(
                options: options
            ).throwingPullback { path in
                // NB: The bounds of an empty path raise an exception.
                let bounds = path.isEmpty ? .zero : path.bounds
                return try RenderedValue.path.image(size: bounds.size) {
                    guard let path = path.copy() as? NSBezierPath else {
                        throw SnapshotError("Could not copy path.")
                    }
                    path.transform(using: AffineTransform(translationByX: -bounds.minX, byY: -bounds.minY))

                    return try snapshotImage(size: bounds.size) {
                        path.fill()
                    }
                }
            }
        }

        /// The image strategy with precision given as separate arguments. It behaves like
        /// `image(options:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:) instead") static func image(precision: Float = 1, perceptualPrecision: Float = 1) -> Snapshotting {
            .image(options: .init(precision: precision, perceptualPrecision: perceptualPrecision))
        }
    }

    @available(iOS 11.0, *)
    @available(macOS 11.0, *)
    @MainActor public extension Snapshotting where Value == NSBezierPath, Format == String {
        /// A snapshot strategy for comparing bezier paths based on element descriptions.
        static var elementsDescription: Snapshotting {
            .elementsDescription(numberFormatter: defaultPathNumberFormatter)
        }

        /// A snapshot strategy for comparing bezier paths based on element descriptions.
        ///
        /// - Parameter numberFormatter: The number formatter used for formatting points.
        static func elementsDescription(numberFormatter: NumberFormatter) -> Snapshotting {
            SimplySnapshotting.lines.pullback { path in
                pathDescription(path.elements, numberFormatter: numberFormatter)
            }
        }
    }

    private extension NSBezierPath {
        /// The elements that a `CGPath` has after the same operations.
        ///
        /// Closing a subpath also adds a move to its start, unless the path already moves somewhere else.
        /// Closing it again adds both elements again. A `CGPath` has none of them.
        var elements: [PathElement] {
            var elements: [PathElement] = []
            var points = [CGPoint](repeating: .zero, count: 3)
            var subpathStart = CGPoint.zero
            for index in 0 ..< elementCount {
                let type = element(at: index, associatedPoints: &points)
                let isAfterClose = if case .close = elements.last {
                    true
                } else {
                    false
                }
                switch type {
                    case .moveTo:
                        if !isAfterClose || points[0] != subpathStart {
                            elements.append(.moveTo(points[0]))
                        }
                        subpathStart = points[0]
                    case .lineTo:
                        elements.append(.lineTo(points[0]))
                    case .curveTo,
                         .cubicCurveTo:
                        elements.append(.curveTo(points[0], points[1], points[2]))
                    case .quadraticCurveTo:
                        elements.append(.quadCurveTo(points[0], points[1]))
                    case .closePath:
                        if !isAfterClose {
                            elements.append(.close)
                        }
                    @unknown default:
                        elements.append(.unknown)
                }
            }
            return elements
        }
    }
#endif
