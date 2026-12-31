#if os(iOS) || os(macOS) || os(tvOS)
    import SpriteKit
    #if os(macOS)
        import Cocoa
    #elseif os(iOS) || os(tvOS)
        import UIKit
    #endif

    #if os(macOS)
        @MainActor public extension Snapshotting where Value == SKScene, Format == NSImage {
            /// A snapshot strategy for comparing SpriteKit scenes based on pixel equality.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - size: The size of the scene.
            static func image(options: ImageSnapshotOptions = .init(), size: CGSize)
                -> Snapshotting {
                .skScene(options: options, size: size)
            }

            /// The image strategy with precision given as separate arguments. It behaves like
            /// `image(options:size:)`.
            ///
            /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
            @available(*, deprecated, message: "Use image(options:size:) instead") static func image(precision: Float = 1, perceptualPrecision: Float = 1, size: CGSize)
                -> Snapshotting {
                .image(
                    options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                    size: size
                )
            }
        }

    #elseif os(iOS) || os(tvOS)
        @MainActor public extension Snapshotting where Value == SKScene, Format == UIImage {
            /// A snapshot strategy for comparing SpriteKit scenes based on pixel equality.
            ///
            /// - Parameters:
            ///   - options: The image comparison options.
            ///   - size: The size of the scene.
            static func image(options: ImageSnapshotOptions = .init(), size: CGSize)
                -> Snapshotting {
                .skScene(options: options, size: size)
            }

            /// The image strategy with precision given as separate arguments. It behaves like
            /// `image(options:size:)`.
            ///
            /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
            @available(*, deprecated, message: "Use image(options:size:) instead") static func image(precision: Float = 1, perceptualPrecision: Float = 1, size: CGSize)
                -> Snapshotting {
                .image(
                    options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                    size: size
                )
            }
        }
    #endif

    /// Shows a scene in a snapshot while another view presents it.
    final class SceneCopyView: SKView {
        var presentedElsewhere: SKScene?
    }

    @MainActor fileprivate extension Snapshotting where Value == SKScene, Format == Image {
        static func skScene(options: ImageSnapshotOptions, size: CGSize)
            -> Snapshotting {
            let strategy = Snapshotting<View, Image>.image(options: options)
            return Snapshotting(pathExtension: strategy.pathExtension, diffing: strategy.diffing) { scene in
                let sceneSize = scene.size
                let frame = CGRect(origin: .zero, size: size)
                guard scene.view == nil else {
                    // NB: Presenting the scene in another view would take it from its own.
                    let view = SceneCopyView(frame: frame)
                    view.presentedElsewhere = scene
                    if scene.scaleMode == .resizeFill {
                        scene.size = size
                    }
                    return strategy.snapshot(view).restoring {
                        if scene.size != sceneSize {
                            scene.size = sceneSize
                        }
                    }
                }
                let view = SKView(frame: frame)
                view.presentScene(scene)
                return strategy.snapshot(view).restoring { scene.size = sceneSize }
            }
        }
    }
#endif
