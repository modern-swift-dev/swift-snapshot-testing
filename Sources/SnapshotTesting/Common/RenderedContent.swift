#if os(iOS) || os(macOS) || os(tvOS)
    #if os(macOS)
        import Cocoa
    #endif
    import SceneKit
    import SpriteKit
    #if os(iOS) || os(tvOS)
        import UIKit
    #endif
    #if os(iOS) || os(macOS)
        import WebKit
    #endif

    /// An image of what a web, SceneKit or SpriteKit view shows.
    ///
    /// These views draw outside of Core Animation, so they are blank when a view that contains them is
    /// drawn into an image. The image doesn't include the view's own properties, such as its opacity, or
    /// its subviews.
    @MainActor struct RenderedContent {
        let view: View
        let image: Image

        /// Draws a view hierarchy while the images stand in for the content of their views.
        ///
        /// Each image is inside of its view, below the view's subviews, so that it's drawn at the right
        /// time and with the properties of the view and its superviews. It's gone when this function
        /// returns.
        static func drawing<T>(_ contents: [RenderedContent], _ draw: () throws -> T) rethrows -> T {
            let removals = contents.map { $0.insert() }
            defer { removals.forEach { $0() } }
            return try draw()
        }

        #if os(macOS)
            private func insert() -> @MainActor () -> Void {
                let imageView = RenderedImageView(frame: view.bounds)
                imageView.image = image
                // NB: The page is in a private subview. Subviews that the user adds come after it.
                let page = (view as? WKWebView)?.subviews.first
                view.addSubview(imageView, positioned: page == nil ? .below : .above, relativeTo: page)
                page?.isHidden = true
                return {
                    page?.isHidden = false
                    imageView.removeFromSuperview()
                }
            }
        #else
            private func insert() -> @MainActor () -> Void {
                let imageLayer = CALayer()
                imageLayer.contents = image.cgImage
                imageLayer.frame = view.bounds
                // NB: The key window also draws what the view shows itself, which the image replaces.
                let contentsRect = view.layer.contentsRect
                var showPage: @MainActor () -> Void = {}
                let sceneView = view as? SCNView
                let backgroundColor = sceneView?.backgroundColor
                withoutImplicitAnimations {
                    // NB: A scene view draws its background color together with the scene.
                    imageLayer.backgroundColor = backgroundColor?.cgColor
                    sceneView?.backgroundColor = .clear
                    #if os(iOS)
                        if let scrollView = (view as? WKWebView)?.scrollView {
                            // NB: The page is in a private subview. Subviews that the user adds come after it.
                            let page = scrollView.subviews.first { $0.className == "WKContentView" }
                            imageLayer.frame = scrollView.bounds
                            scrollView.layer.insertSublayer(imageLayer, above: page?.layer)
                            page?.layer.opacity = 0
                            showPage = { page?.layer.opacity = 1 }
                            if #available(iOS 26.0, *) {
                                // NB: Core Animation draws these effects where they aren't visible on screen.
                                let effects = [
                                    scrollView.topEdgeEffect, scrollView.leftEdgeEffect,
                                    scrollView.bottomEdgeEffect, scrollView.rightEdgeEffect
                                ].filter { !$0.isHidden }
                                effects.forEach { $0.isHidden = true }
                                showPage = {
                                    page?.layer.opacity = 1
                                    effects.forEach { $0.isHidden = false }
                                }
                            }
                            return
                        }
                    #endif
                    view.layer.contentsRect = .zero
                    view.layer.insertSublayer(imageLayer, at: 0)
                }
                return {
                    withoutImplicitAnimations {
                        view.layer.contentsRect = contentsRect
                        sceneView?.backgroundColor = backgroundColor
                        imageLayer.removeFromSuperlayer()
                        showPage()
                    }
                }
            }
        #endif
    }

    #if os(macOS)
        private final class RenderedImageView: NSView {
            var image: NSImage?

            override func draw(_ dirtyRect: NSRect) {
                image?.draw(in: bounds)
            }
        }
    #else
        private extension UIView {
            var className: String {
                "\(type(of: self))"
            }
        }

        @MainActor private func withoutImplicitAnimations(_ changes: () -> Void) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            changes()
            CATransaction.commit()
        }
    #endif

    /// Captures the content of every web, SceneKit and SpriteKit view in `view`, without moving them.
    @MainActor func renderedContent(in view: View) -> Async<[RenderedContent]> {
        let views = viewsWithRenderedContent(in: view)
        guard !views.isEmpty else {
            return Async(value: [])
        }
        #if os(iOS) || os(macOS)
            let webViews = views.compactMap { $0 as? WKWebView }
            let contents = Async<[RenderedContent]>(start: { context, completion in
                webViews.map(\.loaded).sequence().start(context) { _ in
                    guard !context.isCancelled else {
                        return
                    }
                    #if os(iOS)
                        // NB: WebKit takes an image of only the page when the window is hidden. Otherwise
                        //     the image includes the web view's opacity, clipping and subviews.
                        let window = webViews.isEmpty ? nil : view.window
                        window?.isHidden = true
                    #endif
                    views.compactMap(\.renderedContent).sequence().start(context) { result in
                        guard !context.isCancelled else {
                            return
                        }
                        #if os(iOS)
                            window?.isHidden = false
                        #endif
                        completion(result)
                    }
                }
            })
            #if os(macOS)
                return Async(start: { context, completion in
                    let restorations = webViews.map { $0.overrideScale(imageScale) }
                    contents.restoring { restorations.forEach { $0() } }.start(context, completion)
                })
            #else
                return contents
            #endif
        #else
            return views.compactMap(\.renderedContent).sequence()
        #endif
    }

    @MainActor private func viewsWithRenderedContent(in view: View) -> [View] {
        #if os(macOS)
            // NB: The `alphaValue` of an `SKView` is 0 when it allows transparency.
            let alpha = view.layer.map { CGFloat($0.opacity) } ?? view.alphaValue
        #else
            let alpha = view.alpha
        #endif
        // NB: Nothing in a view that can't be seen needs an image, or has to load before the snapshot.
        guard !view.isHidden, alpha > 0 else {
            return []
        }
        var isRendered = view is SCNView || view is SKView
        #if os(iOS) || os(macOS)
            isRendered = isRendered || view is WKWebView
        #endif
        return (isRendered ? [view] : []) + view.subviews.flatMap(viewsWithRenderedContent)
    }

    @MainActor private extension View {
        /// The content of this view, or `nil` if Core Animation can draw it.
        var renderedContent: Async<RenderedContent>? {
            if let view = self as? SCNView {
                return Async(value: RenderedContent(view: view, image: view.renderedImage))
            } else if let view = self as? SKView {
                return Async(catching: { RenderedContent(view: view, image: try view.renderedImage) })
            }
            #if os(iOS) || os(macOS)
                if let view = self as? WKWebView {
                    return view.renderedImage.map { RenderedContent(view: view, image: $0) }
                }
            #endif
            return nil
        }
    }

    #if os(macOS)
        /// The scale of macOS images, whatever the scale of the screen.
        private let imageScale: CGFloat = 2
    #endif

    private extension SCNView {
        var renderedImage: Image {
            // NB: Whether the image includes this color depends on whether the view was drawn before.
            //     On macOS, it's enough to finish the change of the color.
            #if os(macOS)
                let scale = layer?.contentsScale
                layer?.contentsScale = imageScale
                defer { layer?.contentsScale = scale ?? 1 }
            #else
                let viewBackgroundColor = backgroundColor
                backgroundColor = .clear
                defer { backgroundColor = viewBackgroundColor }
            #endif
            SCNTransaction.flush()
            return snapshot()
        }
    }

    private extension SKView {
        var renderedImage: Image {
            get throws {
                guard let scene else {
                    throw SnapshotError("Could not render an SKView. Make sure that it presents a scene.")
                }
                #if os(macOS)
                    // NB: The scale of the texture is that of the window. Any view can render the scene, so use
                    //     one that can be in another window.
                    let renderingView = SKView(frame: CGRect(origin: .zero, size: bounds.size))
                    renderingView.allowsTransparency = allowsTransparency
                    let texture = withScaledWindow(renderingView) { renderingView.texture(from: scene) }
                #else
                    let texture = texture(from: scene)
                #endif
                guard let cgImage = texture?.cgImage() else {
                    throw SnapshotError("Could not render the scene of an SKView.")
                }
                #if os(macOS)
                    return Image(cgImage: cgImage, size: bounds.size)
                #else
                    return Image(cgImage: cgImage)
                #endif
            }
        }
    }

    #if os(iOS) || os(macOS)
        private extension WKWebView {
            /// Completes when the page has loaded.
            var loaded: Async<Void> {
                Async(start: { _, completion in
                    if self.isLoading {
                        _ = WebViewLoadObserver(webView: self) { completion(.success(())) }
                    } else {
                        completion(.success(()))
                    }
                })
            }

            #if os(macOS)
                /// Gives the page a scale, which is 1 outside of a window.
                ///
                /// - Returns: A closure that restores the scale.
                func overrideScale(_ scale: CGFloat) -> @MainActor @Sendable () -> Void {
                    // NB: Adding the view, or the views around it, to a window would change more than the scale.
                    let selector = Selector(("_setOverrideDeviceScaleFactor:"))
                    guard window == nil, let method = method(for: selector), responds(to: selector) else {
                        return {}
                    }
                    typealias SetScale = @convention(c) (WKWebView, Selector, CGFloat) -> Void
                    let setScale = unsafeBitCast(method, to: SetScale.self)
                    setScale(self, selector, scale)
                    // NB: Zero stands for the scale of the window.
                    return { setScale(self, selector, 0) }
                }
            #endif

            var renderedImage: Async<Image> {
                Async(start: { _, completion in
                    guard self.frame.width != 0, self.frame.height != 0 else {
                        completion(.success(Image()))
                        return
                    }
                    let configuration = WKSnapshotConfiguration()
                    #if os(iOS)
                        // NB: A page that has just loaded isn't laid out yet, and may still scale to fit the view.
                        configuration.afterScreenUpdates = true
                    #else
                        configuration.afterScreenUpdates = false
                        if let windowScale = self.window?.backingScaleFactor {
                            configuration.snapshotWidth = NSNumber(value: self.bounds.width * imageScale / windowScale)
                        }
                    #endif
                    self.takeSnapshot(with: configuration) { image, error in
                        guard let image else {
                            completion(.failure(error ?? SnapshotError("WKWebView snapshot did not return an image.")))
                            return
                        }
                        completion(.success(image))
                    }
                })
            }
        }

        /// Runs work once when a page has loaded.
        @MainActor private final class WebViewLoadObserver {
            private var observation: NSKeyValueObservation?

            init(webView: WKWebView, work: @escaping @MainActor @Sendable () -> Void) {
                observation = webView.observe(\.isLoading, options: [.initial, .new]) { [self] _, change in
                    guard change.newValue == false else {
                        return
                    }
                    if #available(iOS 26.0, macOS 26.0, *) {
                        Task.immediate { @MainActor [self] in
                            finish(work: work)
                        }
                    } else {
                        Task { @MainActor [self] in
                            finish(work: work)
                        }
                    }
                }
            }

            /// Stops waiting. Until then, or until the page has loaded, the observer keeps itself alive.
            func cancel() {
                observation?.invalidate()
                observation = nil
            }

            private func finish(work: @MainActor @Sendable () -> Void) {
                guard observation != nil else {
                    return
                }
                cancel()
                work()
            }
        }
    #endif
#endif
