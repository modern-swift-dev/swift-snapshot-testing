#if canImport(SwiftUI)
    import Foundation
    import SwiftUI

    #if os(watchOS)
        import UIKit
    #elseif os(macOS)
        import AppKit
    #endif

    /// The size constraint for a snapshot (similar to `PreviewLayout`).
    public enum SwiftUISnapshotLayout {
        #if os(iOS) || os(tvOS)
            /// Center the view in a device container described by`config`.
            case device(config: ViewImageConfig)
        #endif
        /// Center the view in a fixed size container.
        case fixed(width: CGFloat, height: CGFloat)
        /// Fit the view to the ideal size that fits its content.
        case sizeThatFits
    }

    #if os(iOS) || os(tvOS)
        @available(iOS 13.0, tvOS 13.0, *) @MainActor public extension Snapshotting where Value: SwiftUI.View, Format == UIImage {

            /// A snapshot strategy for comparing SwiftUI Views based on pixel equality.
            static var image: Snapshotting {
                .image()
            }

            /// A snapshot strategy for comparing SwiftUI Views based on pixel equality.
            ///
            /// If your tests run in a host application, use `.image(drawHierarchyInKeyWindow: true)` to
            /// capture the most accurate image. Rendering without the host window can produce incorrect
            /// unselected tab-bar colors, rounded corners on every list row instead of only the first and
            /// last, and artifacts around SwiftUI rounded rectangles.
            ///
            /// Framework and package test targets do not have a host application and must leave
            /// `drawHierarchyInKeyWindow` set to `false`.
            ///
            /// `.preferredColorScheme` has no effect. Use `.environment(\.colorScheme, .dark)` or
            /// `traits: UITraitCollection(userInterfaceStyle: .dark)` instead.
            ///
            /// - Parameters:
            ///   - drawHierarchyInKeyWindow: Render in a window of the host application, which includes
            ///     `UIAppearance` and `UIVisualEffect`s. The window covers the application while the
            ///     snapshot is taken, and is never the key window. This option requires a host application
            ///     for your tests and will not work for framework or package test targets.
            ///   - options: The image comparison options.
            ///   - layout: A view layout override.
            ///   - traits: A trait collection override.
            ///   - settlingDelay: The time to wait after the hosting view appears and before rendering. Keep
            ///     this value shorter than the snapshot assertion's timeout.
            ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
            ///   - prepare: A closure to run after layout and before rendering.
            static func image(
                options: ImageSnapshotOptions = .init(),
                drawHierarchyInKeyWindow: Bool = false,
                layout: SwiftUISnapshotLayout = .sizeThatFits,
                traits: UITraitCollection = .init(),
                settlingDelay: TimeInterval = 0,
                isOpaque: Bool = false,
                prepare: (@MainActor @Sendable () -> Void)? = nil
            )
                -> Snapshotting {
                let config: ViewImageConfig

                switch layout {
                    case .sizeThatFits:
                        config = .init(safeArea: .zero, size: nil, traits: traits)
                    case let .fixed(width: width, height: height):
                        let size = CGSize(width: width, height: height)
                        config = .init(safeArea: .zero, size: size, traits: traits)
                    #if os(iOS) || os(tvOS)
                        case let .device(config: deviceConfig):
                            config = deviceConfig
                    #endif
                }

                let effectiveTraits = UITraitCollection.merging([config.traits, traits])
                return SimplySnapshotting.image(
                    options: options,
                    scale: effectiveTraits.displayScale,
                    isOpaque: isOpaque
                ).asyncPullback { view in
                    var config = config
                    var snapshot: Async<UIImage>?
                    let layoutTraits = effectiveTraits
                    let view = view.snapshotTestingEnvironment()

                    layoutTraits.performAsCurrent {
                        let controller: UIViewController
                        if config.size != nil {
                            controller = UIHostingController(
                                rootView: view
                            )
                        } else {
                            let hostingController = UIHostingController(rootView: view.fixedSize())

                            if config.safeArea == .zero {
                                hostingController.safeAreaRegions = []
                            }

                            config.size = fittingSize(of: hostingController, traits: effectiveTraits)

                            controller = hostingController
                        }

                        snapshot = snapshotView(
                            config: config,
                            drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                            traits: effectiveTraits,
                            view: controller.view,
                            viewController: controller,
                            settlingDelay: settlingDelay,
                            prepare: prepare
                        )
                    }
                    guard let snapshot else {
                        preconditionFailure("Could not prepare a SwiftUI view for snapshotting.")
                    }
                    return snapshot
                }
            }

            /// The image strategy with precision given as separate arguments. It behaves like
            /// `image(options:drawHierarchyInKeyWindow:layout:traits:settlingDelay:isOpaque:prepare:)`.
            ///
            /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
            @available(*, deprecated, message: "Use image(options:drawHierarchyInKeyWindow:layout:traits:settlingDelay:isOpaque:prepare:) instead") static func image(
                drawHierarchyInKeyWindow: Bool = false,
                precision: Float = 1,
                perceptualPrecision: Float = 1,
                layout: SwiftUISnapshotLayout = .sizeThatFits,
                traits: UITraitCollection = .init(),
                settlingDelay: TimeInterval = 0,
                isOpaque: Bool = false,
                prepare: (@MainActor @Sendable () -> Void)? = nil
            ) -> Snapshotting {
                .image(
                    options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                    drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                    layout: layout,
                    traits: traits,
                    settlingDelay: settlingDelay,
                    isOpaque: isOpaque,
                    prepare: prepare
                )
            }
        }
    #endif

    #if os(macOS)
        @available(macOS 13.0, *) @MainActor public extension Snapshotting where Value: SwiftUI.View, Format == NSImage {
            /// A snapshot strategy for comparing SwiftUI views rendered with `ImageRenderer`.
            ///
            /// Views render at a deterministic 2x scale. Compare snapshots on the same OS version to avoid
            /// differences in system rendering.
            static var image: Snapshotting {
                .image()
            }

            /// A snapshot strategy for comparing SwiftUI views rendered with `ImageRenderer`.
            ///
            /// Views render at a deterministic 2x scale. Compare snapshots on the same OS version to avoid
            /// differences in system rendering.
            ///
            /// `ImageRenderer` leaves a `ScrollView` empty, and draws a yellow placeholder for views that
            /// AppKit draws, such as `List`, `TextField`, `TextEditor`, `TabView`, `ProgressView`, and your
            /// own `NSViewRepresentable`s. Different content then gives the same image. Snapshot an
            /// `NSHostingView` instead:
            ///
            /// <!-- sample: macOS -->
            /// ```swift
            /// let view = NSHostingView(rootView: MyView())
            /// view.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
            /// view.appearance = NSAppearance(named: .aqua)
            /// assertSnapshot(of: view, as: .image)
            /// ```
            ///
            /// A `List` also needs a window: make the hosting view the `contentView` of an `NSWindow`, and
            /// set the content size of the window before you take the snapshot. You don't have to show the
            /// window. You can also snapshot the rows of the list.
            ///
            /// Views are drawn in light mode, whatever the setting of the Mac. `.preferredColorScheme` has
            /// no effect. Use `.environment(\.colorScheme, .dark)` instead.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - layout: A view layout override. `sizeThatFits` uses the view's ideal size, while `fixed`
            ///     centers the view in the requested point size.
            ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
            ///   - prepare: A closure to run after layout and before rendering.
            static func image(
                options: ImageSnapshotOptions = .init(),
                layout: SwiftUISnapshotLayout = .sizeThatFits,
                isOpaque: Bool = false,
                prepare: (@MainActor @Sendable () -> Void)? = nil
            ) -> Snapshotting {
                SimplySnapshotting.image(
                    options: options,
                    isOpaque: isOpaque
                ).throwingPullback { view in
                    let renderer = ImageRenderer(
                        content: MacSnapshottingView(layout: layout, content: view)
                            .snapshotTestingEnvironment()
                    )
                    renderer.scale = 2
                    if let prepare {
                        // NB: The closure of `render` runs while SwiftUI updates the view, when models must not change.
                        renderer.render { _, _ in }
                        prepare()
                    }
                    guard let image = renderer.nsImage else {
                        throw SnapshotError("Could not render SwiftUI view as an image. Make sure that its size is not zero.")
                    }
                    return image
                }
            }

            /// The image strategy with precision given as separate arguments. It behaves like
            /// `image(options:layout:isOpaque:prepare:)`.
            ///
            /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
            @available(*, deprecated, message: "Use image(options:layout:isOpaque:prepare:) instead") static func image(
                precision: Float = 1,
                perceptualPrecision: Float = 1,
                layout: SwiftUISnapshotLayout = .sizeThatFits,
                isOpaque: Bool = false,
                prepare: (@MainActor @Sendable () -> Void)? = nil
            ) -> Snapshotting {
                .image(
                    options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                    layout: layout,
                    isOpaque: isOpaque,
                    prepare: prepare
                )
            }
        }

        @available(macOS 13.0, *) private struct MacSnapshottingView<Content: SwiftUI.View>: SwiftUI.View {
            let layout: SwiftUISnapshotLayout
            let content: Content

            var body: some SwiftUI.View {
                switch layout {
                    case let .fixed(width, height):
                        // NB: A modifier applies to each root view, so combine them first.
                        VStack { content }.frame(width: width, height: height)
                    case .sizeThatFits:
                        content
                }
            }
        }
    #endif

    #if os(watchOS)
        @available(watchOS 10.0, *) @MainActor public extension Snapshotting where Value: SwiftUI.View, Format == UIImage {
            /// A snapshot strategy for comparing SwiftUI views rendered with `ImageRenderer`.
            ///
            /// `ImageRenderer` renders SwiftUI-native content. Views backed by native platform frameworks
            /// may render placeholders. Perceptual precision is unavailable on watchOS.
            static var image: Snapshotting {
                .image(options: .init())
            }

            /// A snapshot strategy for comparing SwiftUI views rendered with `ImageRenderer`.
            ///
            /// Perceptual precision is unavailable on watchOS.
            ///
            /// `ImageRenderer` leaves a `ScrollView` empty, and draws a yellow placeholder for views such as
            /// `List`, `Form`, `TextField`, `Toggle`, `Slider`, and `TabView`. Different content then gives
            /// the same image. On watchOS 27, a `NavigationStack` crashes the tests. Snapshot the content of
            /// these views instead.
            ///
            /// Views are drawn in light mode, although watchOS is always dark. `.preferredColorScheme` has no
            /// effect. Use `.environment(\.colorScheme, .dark)` instead.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - layout: A view layout override.
            ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
            static func image(
                options: ImageSnapshotOptions = .init(),
                layout: SwiftUISnapshotLayout = .sizeThatFits,
                isOpaque: Bool = false
            ) -> Snapshotting {
                SimplySnapshotting.image(options: options, scale: 1, isOpaque: isOpaque).throwingPullback { view in
                    let renderer = ImageRenderer(
                        content: WatchSnapshottingView(layout: layout, content: view)
                            .snapshotTestingEnvironment()
                    )
                    renderer.scale = 1
                    guard let image = renderer.uiImage else {
                        throw SnapshotError("Could not render SwiftUI view as an image. Make sure that its size is not zero.")
                    }
                    return image
                }
            }

            /// The image strategy with precision given as separate arguments. It behaves like
            /// `image(options:layout:isOpaque:)`.
            ///
            /// `precision` is stored in ``ImageSnapshotOptions``.
            @available(*, deprecated, message: "Use image(options:layout:isOpaque:) instead")
            @_disfavoredOverload static func image(
                precision: Float = 1,
                layout: SwiftUISnapshotLayout = .sizeThatFits,
                isOpaque: Bool = false
            ) -> Snapshotting {
                .image(options: .init(precision: precision), layout: layout, isOpaque: isOpaque)
            }
        }

        @available(watchOS 10.0, *) private struct WatchSnapshottingView<Content: SwiftUI.View>: SwiftUI.View {
            let layout: SwiftUISnapshotLayout
            let content: Content

            var body: some SwiftUI.View {
                switch layout {
                    case let .fixed(width, height):
                        // NB: A modifier applies to each root view, so combine them first.
                        VStack { content }.frame(width: width, height: height)
                    case .sizeThatFits:
                        content
                }
            }
        }
    #endif

    #if os(iOS) || os(tvOS)
        /// The size that `controller` fits its content to with `traits`.
        @MainActor private func fittingSize(
            of controller: UIHostingController<some Any>,
            traits: UITraitCollection
        ) -> CGSize {
            guard traits != UITraitCollection() else {
                return controller.sizeThatFits(in: .zero)
            }
            // NB: SwiftUI only reads the traits of a view in a window. This one is never shown.
            let window = UIWindow()
            let parent = UIViewController()
            parent.view.addSubview(controller.view)
            addChild(controller, to: parent, traits: traits)
            window.addSubview(parent.view)
            controller.view.layoutIfNeeded()
            let size = controller.sizeThatFits(in: .zero)
            controller.willMove(toParent: nil)
            controller.view.removeFromSuperview()
            controller.removeFromParent()
            return size
        }
    #endif

    private extension SwiftUI.View {
        func snapshotTestingEnvironment() -> some SwiftUI.View {
            // NB: SwiftUI drives its own animations, so disable them instead of freezing them.
            let disablesAnimations = SnapshotTestingConfiguration.resolvedAnimations != .enabled
            return environment(\.locale, SnapshotTestingConfiguration.resolvedLocale)
                .environment(\.timeZone, SnapshotTestingConfiguration.resolvedTimeZone)
                .environment(\.calendar, SnapshotTestingConfiguration.resolvedCalendar)
                .transaction { transaction in
                    guard disablesAnimations else {
                        return
                    }
                    // NB: Removing the animation disables explicit animations, and disabling animations
                    //     disables implicit ones.
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
        }
    }
#endif
