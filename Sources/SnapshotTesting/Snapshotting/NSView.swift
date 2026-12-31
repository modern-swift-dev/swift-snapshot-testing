#if os(macOS)
    import AppKit
    import Cocoa

    @MainActor public extension Snapshotting where Value: NSView, Format == NSImage {
        /// A snapshot strategy for comparing views based on pixel equality.
        static var image: Snapshotting {
            .image()
        }

        /// A snapshot strategy for comparing views based on pixel equality.
        ///
        /// > Note: Snapshots must be compared on the same OS as the device that originally took the
        /// > reference to avoid discrepancies between images.
        ///
        /// - Parameters:
        ///   - options: The image comparison options.
        ///   - size: A view size override.
        ///   - isOpaque: Whether to composite transparency onto white and omit the alpha channel.
        ///   - prepare: A closure to run after layout and before rendering.
        static func image(
            options: ImageSnapshotOptions = .init(),
            size: CGSize? = nil,
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil
        ) -> Snapshotting {
            SimplySnapshotting.image(
                options: options,
                isOpaque: isOpaque
            ).asyncPullback { view in
                let initialSize = view.frame.size
                let renderedSize = size ?? initialSize
                guard renderedSize.width > 0, renderedSize.height > 0 else {
                    return Async(catching: {
                        throw SnapshotError("View not renderable to image at size \(renderedSize). Set an explicit size in the test.")
                    })
                }
                view.frame.size = renderedSize
                view.layoutSubtreeIfNeeded()
                prepare?()
                return Async(start: { context, completion in
                    context.onCancel { view.frame.size = initialSize }
                    renderedContent(in: view, scale: 2).start(context) { result in
                        guard !context.isCancelled else {
                            return
                        }
                        let image = Result {
                            try RenderedContent.drawing(result.get()) { try snapshotImage(view) }
                        }
                        view.frame.size = initialSize
                        completion(image)
                    }
                })
            }
        }

        /// The image strategy with precision given as separate arguments. It behaves like
        /// `image(options:size:isOpaque:prepare:)`.
        ///
        /// `precision` and `perceptualPrecision` are collected into ``ImageSnapshotOptions``.
        @available(*, deprecated, message: "Use image(options:size:isOpaque:prepare:) instead") static func image(
            precision: Float = 1,
            perceptualPrecision: Float = 1,
            size: CGSize? = nil,
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil
        ) -> Snapshotting {
            .image(
                options: .init(precision: precision, perceptualPrecision: perceptualPrecision),
                size: size,
                isOpaque: isOpaque,
                prepare: prepare
            )
        }
    }

    @MainActor public extension Snapshotting where Value: NSView, Format == String {
        /// A snapshot strategy for comparing views based on a recursive description of their properties
        /// and hierarchies.
        ///
        /// <!-- sample: macOS -->
        /// ``` swift
        /// assertSnapshot(of: view, as: .recursiveDescription)
        /// ```
        ///
        /// Records:
        ///
        /// ```
        /// [   AF    !  LU ] h=--- v=--- NSButton "Push Me" f=(0,0,77,24) b=(-)
        ///   [   AF    ! WLU ] h=--- v=--- _TtGC6AppKit18_NSCoreHostingViewVS_12AppKitButton_ f=(0,0,0,0) b=(-) => <NSViewBackingLayer>
        /// A=autoresizesSubviews, C=canDrawConcurrently, D=needsDisplay, F=flipped, G=gstate, H=hidden (h=by ancestor), L=needsLayout (l=child needsLayout), U=needsUpdateConstraints (u=child needsUpdateConstraints), O=opaque, P=preservesContentDuringLiveResize, S=scaled/rotated, W=wantsLayer (w=ancestor wantsLayer), V=needsVibrancy (v=allowsVibrancy), #=has surface
        /// ```
        static var recursiveDescription: Snapshotting {
            SimplySnapshotting.lines.throwingPullback { view in
                let description = view.perform(Selector(("_subtreeDescription"))).takeUnretainedValue()
                guard let description = description as? String else {
                    throw SnapshotError("Expected _subtreeDescription to return a string.")
                }
                return purgePointers(description)
            }
        }
    }

    @MainActor func snapshotImage(_ view: NSView) throws -> NSImage {
        let proxy = NSView(frame: view.bounds)
        let bitmapRep = withScaledWindow(proxy) { proxy.bitmapImageRepForCachingDisplay(in: proxy.bounds) }
        guard let bitmapRep else {
            throw SnapshotError("Could not render an image of size \(view.bounds.size).")
        }
        view.cacheDisplay(in: view.bounds, to: bitmapRep)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmapRep)
        return image
    }

    @MainActor func snapshotImage(
        size: CGSize,
        drawing: @escaping @MainActor () -> Void
    ) throws -> NSImage {
        try snapshotImage(SnapshotDrawingView(size: size, drawing: drawing))
    }

    @MainActor private final class SnapshotDrawingView: NSView {
        let drawing: @MainActor () -> Void

        init(size: CGSize, drawing: @escaping @MainActor () -> Void) {
            self.drawing = drawing
            super.init(frame: CGRect(origin: .zero, size: size))
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func draw(_ dirtyRect: NSRect) {
            drawing()
        }
    }
#endif
