#if os(iOS) || os(macOS) || os(tvOS)
    import SceneKit
    import SnapshotTesting
    import SpriteKit
    #if os(macOS)
        import AppKit

        typealias PlatformView = NSView
        typealias PlatformColor = NSColor
    #else
        import UIKit

        typealias PlatformView = UIView
        typealias PlatformColor = UIColor
    #endif
    #if os(iOS) || os(macOS)
        import WebKit
    #endif

    /// A kind of view that Core Animation can't draw into an image, so that snapshots treat it specially.
    enum SpecialView: CaseIterable {
        case scene
        case sprite
        #if os(iOS) || os(macOS)
            case web
        #endif

        /// Creates a view that shows nothing but `color`.
        @MainActor func make(color: PlatformColor, frame: CGRect) -> PlatformView {
            switch self {
                case .scene:
                    let view = SCNView(frame: frame)
                    view.scene = SCNScene()
                    view.scene?.background.contents = color
                    return view
                case .sprite:
                    let view = SKView(frame: frame)
                    let scene = SKScene(size: frame.size)
                    scene.backgroundColor = color
                    view.presentScene(scene)
                    return view
                #if os(iOS) || os(macOS)
                    case .web:
                        let view = WKWebView(frame: frame)
                        // NB: WebKit paints a translucent background of the body twice in its images.
                        view.loadHTMLString(
                            "<div style='position: fixed; inset: 0; background: \(color.css)'>", baseURL: nil
                        )
                        return view
                #endif
            }
        }
    }

    /// Creates an ordinary view that shows nothing but `color`.
    @MainActor func ordinaryView(color: PlatformColor, frame: CGRect) -> PlatformView {
        let view = PlatformView(frame: frame)
        #if os(macOS)
            view.wantsLayer = true
            view.layer?.backgroundColor = color.cgColor
        #else
            view.backgroundColor = color
        #endif
        return view
    }

    /// Snapshots a value with a strategy, suspending so that web views can load.
    @MainActor func snapshot<Value>(
        _ value: Value,
        as strategy: Snapshotting<Value, PlatformImage>
    ) async -> PlatformImage {
        await withCheckedContinuation { continuation in
            strategy.snapshot(value).run { continuation.resume(returning: $0) }
        }
    }

    @MainActor func snapshot(_ view: PlatformView) async -> PlatformImage {
        await snapshot(view, as: .image)
    }

    /// Describes how two images differ, or returns `nil` if they look the same.
    ///
    /// WebKit, SceneKit and SpriteKit can round a color differently than Core Graphics.
    @MainActor func visibleDifference(
        _ lhs: PlatformImage,
        _ rhs: PlatformImage,
        precision: Float = 1
    ) -> String? {
        let options = ImageSnapshotOptions(precision: precision, perceptualPrecision: 0.97)
        return Diffing<PlatformImage>.image(options: options).diffV2(lhs, rhs)?.0
    }

    private extension PlatformColor {
        var css: String {
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            #if os(macOS)
                usingColorSpace(.sRGB)?.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            #else
                getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            #endif
            return "rgb(\(Int(red * 255)) \(Int(green * 255)) \(Int(blue * 255)) / \(alpha))"
        }
    }

    #if os(iOS) || os(macOS)
        extension PlatformView {
            /// Shows what is below the page of a web view.
            func makeWebViewTransparent() {
                #if os(macOS)
                    setValue(false, forKey: "drawsBackground")
                #else
                    isOpaque = false
                    backgroundColor = .clear
                #endif
            }
        }

        /// Creates a web view whose page never finishes loading.
        @MainActor func neverLoadingWebView(frame: CGRect) -> WKWebView {
            let configuration = WKWebViewConfiguration()
            configuration.setURLSchemeHandler(SilentSchemeHandler(), forURLScheme: "silent")
            let webView = WKWebView(frame: frame, configuration: configuration)
            if let url = URL(string: "silent://page") {
                webView.load(URLRequest(url: url))
            }
            return webView
        }

        /// Never answers a request.
        private final class SilentSchemeHandler: NSObject, WKURLSchemeHandler {
            func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {}
            func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}
        }
    #endif
#endif
