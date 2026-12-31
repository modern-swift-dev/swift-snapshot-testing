#if os(iOS) || os(tvOS)
    import UIKit

    @MainActor public extension Snapshotting where Value: UIView, Format == UIImage {
        /// A snapshot strategy for comparing views based on pixel equality.
        static var image: Snapshotting {
            .image()
        }

        /// A snapshot strategy for comparing views based on pixel equality.
        ///
        /// If your tests run in a host application, use `.image(drawHierarchyInKeyWindow: true)` to
        /// capture the most accurate image. Rendering without the host window can produce incorrect
        /// unselected tab-bar colors, rounded corners on every list row instead of only the first and
        /// last, and artifacts around SwiftUI rounded rectangles.
        ///
        /// Framework and package test targets do not have a host application and must leave
        /// `drawHierarchyInKeyWindow` set to `false`.
        ///
        /// - Parameters:
        ///   - drawHierarchyInKeyWindow: Render in a window of the host application, which includes
        ///     `UIAppearance` and `UIVisualEffect`s. The window covers the application while the
        ///     snapshot is taken, and is never the key window. This option requires a host application
        ///     for your tests and will not work for framework or package test targets.
        ///   - options: The image comparison options.
        ///   - size: A view size override.
        ///   - traits: A trait collection override.
        ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
        ///   - prepare: A closure to run after layout and before rendering.
        static func image(
            options: ImageSnapshotOptions = .init(),
            drawHierarchyInKeyWindow: Bool = false,
            size: CGSize? = nil,
            traits: UITraitCollection = .init(),
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil
        )
            -> Snapshotting {

            SimplySnapshotting.image(
                options: options,
                scale: traits.displayScale,
                isOpaque: isOpaque
            ).asyncPullback { view in
                snapshotView(
                    config: .init(safeArea: .zero, size: size ?? view.frame.size, traits: .init()),
                    drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                    traits: traits,
                    view: view,
                    viewController: .init(),
                    prepare: prepare
                )
            }
        }

        @available(*, deprecated, message: "Use image(options:drawHierarchyInKeyWindow:size:traits:isOpaque:prepare:) instead") static func image(
            drawHierarchyInKeyWindow: Bool = false,
            precision: Float = 1,
            perceptualPrecision: Float = 1,
            size: CGSize? = nil,
            traits: UITraitCollection = .init(),
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil
        ) -> Snapshotting {
            .image(
                options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                size: size,
                traits: traits,
                isOpaque: isOpaque,
                prepare: prepare
            )
        }
    }

    @MainActor public extension Snapshotting where Value: UIView, Format == String {
        /// A snapshot strategy for comparing views based on a recursive description of their properties
        /// and hierarchies.
        ///
        /// ``` swift
        /// // Layout on the current device.
        /// assertSnapshot(of: view, as: .recursiveDescription)
        ///
        /// // Layout with a certain size.
        /// assertSnapshot(of: view, as: .recursiveDescription(size: .init(width: 22, height: 22)))
        ///
        /// // Layout with a certain trait collection.
        /// assertSnapshot(of: view, as: .recursiveDescription(traits: .init(horizontalSizeClass: .regular)))
        /// ```
        ///
        /// Records:
        ///
        /// ```
        /// <UIButton; frame = (0 0; 25.6667 25.6667); opaque = NO; gestureRecognizers = <NSArray>; layer = <CALayer>>
        ///    | <UIImageView; frame = (0 0; 25.6667 25.6667); clipsToBounds = YES; opaque = NO; userInteractionEnabled = NO; image = <UIImage symbol "plus.circle"; (26 26)@3{2}>; layer = <CALayer>>
        /// ```
        static var recursiveDescription: Snapshotting {
            Snapshotting.recursiveDescription()
        }

        /// A snapshot strategy for comparing views based on a recursive description of their properties
        /// and hierarchies.
        static func recursiveDescription(
            size: CGSize? = nil,
            traits: UITraitCollection = .init()
        )
            -> Snapshotting {
            SimplySnapshotting.lines.throwingPullback { view in
                let dispose = try prepareView(
                    config: .init(safeArea: .zero, size: size ?? view.frame.size, traits: traits),
                    drawHierarchyInKeyWindow: false,
                    traits: .init(),
                    view: view,
                    viewController: .init()
                )
                defer { dispose() }
                let description = view.perform(Selector(("recursiveDescription"))).takeUnretainedValue()
                guard let description = description as? String else {
                    throw SnapshotError("Expected recursiveDescription to return a string.")
                }
                return purgePointers(description)
            }
        }
    }
#endif
