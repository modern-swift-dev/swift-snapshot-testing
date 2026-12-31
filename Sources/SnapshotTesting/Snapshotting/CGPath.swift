#if os(macOS)
    import AppKit
    import Cocoa
    import CoreGraphics

    @MainActor public extension Snapshotting where Value == CGPath, Format == NSImage {
        /// A snapshot strategy for comparing bezier paths based on pixel equality.
        static var image: Snapshotting {
            .image()
        }

        /// A snapshot strategy for comparing bezier paths based on pixel equality.
        ///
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
        ///   - drawingMode: Whether to fill the path, stroke it, or both, and which rule decides what is
        ///     inside. Strokes are 1 point wide.
        static func image(
            options: ImageSnapshotOptions = .init(),
            drawingMode: CGPathDrawingMode = .eoFill
        ) -> Snapshotting {
            SimplySnapshotting.image(
                options: options
            ).throwingPullback { path in
                let bounds = path.bounds(drawnUsing: drawingMode)
                return try RenderedValue.path.image(size: bounds.size) {
                    var transform = CGAffineTransform(translationX: -bounds.origin.x, y: -bounds.origin.y)
                    guard let path = path.copy(using: &transform) else {
                        throw SnapshotError("Could not copy path.")
                    }

                    return try snapshotImage(size: bounds.size) {
                        guard let context = NSGraphicsContext.current?.cgContext else {
                            preconditionFailure("Expected a graphics context while drawing a path")
                        }
                        context.addPath(path)
                        context.drawPath(using: drawingMode)
                    }
                }
            }
        }

        /// The image strategy with precision given as separate arguments. It behaves like
        /// `image(options:drawingMode:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:drawingMode:) instead") static func image(
            precision: Float = 1,
            perceptualPrecision: Float = 1,
            drawingMode: CGPathDrawingMode = .eoFill
        ) -> Snapshotting {
            .image(
                options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                drawingMode: drawingMode
            )
        }
    }

#elseif os(iOS) || os(tvOS)
    import UIKit

    @MainActor public extension Snapshotting where Value == CGPath, Format == UIImage {
        /// A snapshot strategy for comparing bezier paths based on pixel equality.
        static var image: Snapshotting {
            .image()
        }

        /// A snapshot strategy for comparing bezier paths based on pixel equality.
        ///
        /// - Parameters:
        ///   - options: The image comparison options.
        ///   - scale: The number of pixels per point of the image.
        ///   - drawingMode: Whether to fill the path, stroke it, or both, and which rule decides what is
        ///     inside. Strokes are 1 point wide.
        static func image(
            options: ImageSnapshotOptions = .init(), scale: CGFloat = 1,
            drawingMode: CGPathDrawingMode = .eoFill
        ) -> Snapshotting {
            SimplySnapshotting.image(
                options: options, scale: scale
            ).throwingPullback { path in
                let bounds = path.bounds(drawnUsing: drawingMode)
                return try RenderedValue.path.image(size: bounds.size) {
                    let format = UIGraphicsImageRendererFormat.preferred()
                    format.scale = scale
                    return UIGraphicsImageRenderer(bounds: bounds, format: format).image { ctx in
                        let cgContext = ctx.cgContext
                        cgContext.addPath(path)
                        cgContext.drawPath(using: drawingMode)
                    }
                }
            }
        }

        /// The image strategy with precision given as separate arguments. It behaves like
        /// `image(options:scale:drawingMode:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:scale:drawingMode:) instead") static func image(
            precision: Float = 1, perceptualPrecision: Float = 1, scale: CGFloat = 1,
            drawingMode: CGPathDrawingMode = .eoFill
        ) -> Snapshotting {
            .image(
                options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                scale: scale,
                drawingMode: drawingMode
            )
        }
    }
#endif

#if os(macOS) || os(iOS) || os(tvOS)
    @available(iOS 11.0, OSX 10.13, tvOS 11.0, *) @MainActor public extension Snapshotting where Value == CGPath, Format == String {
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

    /// An element of a path, whatever type the path has.
    enum PathElement {
        case moveTo(CGPoint)
        case lineTo(CGPoint)
        case quadCurveTo(CGPoint, CGPoint)
        case curveTo(CGPoint, CGPoint, CGPoint)
        case close
        /// A type of element that this package does not know, because a newer system added it.
        case unknown
    }

    /// Describes every element of a path on its own line.
    func pathDescription(_ elements: [PathElement], numberFormatter: NumberFormatter) -> String {
        func format(_ value: CGFloat) -> String {
            guard let string = numberFormatter.string(from: value as NSNumber),
                  let zero = numberFormatter.string(from: 0),
                  let negativeZero = numberFormatter.string(from: -0.0) else {
                preconditionFailure("Could not format path point")
            }
            return string == negativeZero ? zero : string
        }

        var string = ""
        for element in elements {
            let (name, points): (String, [CGPoint]) = switch element {
                case let .moveTo(point): ("MoveTo", [point])
                case let .lineTo(point): ("LineTo", [point])
                case let .quadCurveTo(control, end): ("QuadCurveTo", [control, end])
                case let .curveTo(control1, control2, end): ("CurveTo", [control1, control2, end])
                case .close: ("Close", [])
                case .unknown: ("Unknown", [])
            }
            if case .moveTo = element, !string.isEmpty {
                string += "\n"
            }
            string += name + " "
            string += points.map { "(\(format($0.x)), \(format($0.y)))" }.joined(separator: " ")
            string += "\n"
        }
        return string
    }

    fileprivate extension CGPath {
        var elements: [PathElement] {
            var elements: [PathElement] = []
            applyWithBlock { element in
                let points = element.pointee.points
                let pathElement: PathElement = switch element.pointee.type {
                    case .moveToPoint: .moveTo(points[0])
                    case .addLineToPoint: .lineTo(points[0])
                    case .addQuadCurveToPoint: .quadCurveTo(points[0], points[1])
                    case .addCurveToPoint: .curveTo(points[0], points[1], points[2])
                    case .closeSubpath: .close
                    @unknown default: .unknown
                }
                elements.append(pathElement)
            }
            return elements
        }

        /// Returns the smallest rectangle that contains everything drawn with a line width of 1.
        func bounds(drawnUsing drawingMode: CGPathDrawingMode) -> CGRect {
            guard !boundingBoxOfPath.isNull else {
                return .zero
            }
            let strokedPath = copy(strokingWithWidth: 1, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
            let strokeBounds = strokedPath.isEmpty ? boundingBoxOfPath : strokedPath.boundingBoxOfPath
            return switch drawingMode {
                case .stroke: strokeBounds
                case .fillStroke,
                     .eoFillStroke: strokeBounds.union(boundingBoxOfPath)
                case .fill,
                     .eoFill: boundingBoxOfPath
                @unknown default: boundingBoxOfPath
            }
        }
    }

    let defaultPathNumberFormatter: NumberFormatter = {
        let numberFormatter = NumberFormatter()
        numberFormatter.locale = Locale(identifier: "en_US_POSIX")
        numberFormatter.decimalSeparator = "."
        numberFormatter.minimumFractionDigits = 1
        numberFormatter.maximumFractionDigits = 3
        return numberFormatter
    }()
#endif
