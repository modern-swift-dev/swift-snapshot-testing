#if os(iOS) || os(macOS) || os(tvOS)
    import Foundation
    import MetalKit
    import SceneKit
    import SnapshotTesting
    import SpriteKit
    import SwiftUI
    import Testing
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif
    #if os(iOS) || os(macOS)
        import WebKit
    #endif

    extension BaseSuite {
        /// Snapshots of web, SceneKit and SpriteKit views, compared with ordinary views.
        @MainActor struct SpecialViewTests {}
    }

    extension BaseSuite.SpecialViewTests {
        @Test(arguments: SpecialView.allCases) func `overlay above a special view is drawn`(kind: SpecialView) async {
            let (container, _) = container(with: kind.make(color: .red, frame: square))
            let (expected, _) = self.container(with: ordinaryView(color: .red, frame: square))

            #expect(await visibleDifference(snapshot(expected), snapshot(container)) == nil)
        }

        @Test func `special views next to each other are drawn`() async {
            let colors: [PlatformColor] = [.red, .green, .blue]
            func row(_ makeView: (Int, CGRect) -> PlatformView) -> PlatformView {
                let count = SpecialView.allCases.count
                let row = PlatformView(frame: CGRect(x: 0, y: 0, width: 20 * count, height: 20))
                for index in 0 ..< count {
                    row.addSubview(makeView(index, CGRect(x: 20 * index, y: 0, width: 20, height: 20)))
                }
                return row
            }

            let special = row { SpecialView.allCases[$0].make(color: colors[$0], frame: $1) }
            let ordinary = row { ordinaryView(color: colors[$0], frame: $1) }

            #expect(await visibleDifference(snapshot(ordinary), snapshot(special)) == nil)
        }

        @Test(arguments: SpecialView.allCases) func `snapshot keeps the hierarchy`(kind: SpecialView) async {
            let special = kind.make(color: .red, frame: square)
            let (container, constraints) = container(with: special)
            let before = HierarchyState(container)

            _ = await snapshot(container)

            #expect(HierarchyState(container) == before)
            #expect(constraints.map(\.isActive) == [true, true, true, true])
        }

        @Test(arguments: SpecialView.allCases) func `snapshot keeps the arranged subviews`(kind: SpecialView) async {
            let views = [
                ordinaryView(color: .green, frame: square),
                kind.make(color: .red, frame: square),
                ordinaryView(color: .blue, frame: square)
            ]
            #if os(macOS)
                let stackView = NSStackView(views: views)
            #else
                let stackView = UIStackView(arrangedSubviews: views)
                stackView.distribution = .fillEqually
            #endif
            stackView.frame = CGRect(x: 0, y: 0, width: 60, height: 20)

            _ = await snapshot(stackView)

            #expect(stackView.arrangedSubviews == views)
            #expect(stackView.subviews == views)
        }

        @Test func `failure keeps the hierarchy`() async {
            // NB: The first view can be captured, and the second one can't.
            let (container, _) = container(with: SpecialView.scene.make(color: .red, frame: square))
            container.addSubview(SKView(frame: square))
            layOut(container)
            let before = HierarchyState(container)

            let failure = await failure(of: container, as: .image)

            #expect(failure?.hasPrefix("Could not render an SKView.") == true)
            #expect(HierarchyState(container) == before)
        }

        @Test func `timeout after the image leaves the view alone`() async {
            let view = PlatformView(frame: square)
            view.addSubview(SpecialView.scene.make(color: .red, frame: square))
            let superview = PlatformView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
            let frame = CGRect(x: 5, y: 5, width: 40, height: 30)
            let neverEnding = Snapshotting<PlatformImage, String>(
                pathExtension: "txt", diffing: .lines, asyncSnapshot: { _ in
                    superview.addSubview(view)
                    view.frame = frame
                    return Async { _ in }
                }
            )
            let strategy = neverEnding.asyncPullback { Snapshotting<PlatformView, PlatformImage>.image.snapshot($0) }

            let failure = await verifySnapshotAsync(of: view, as: strategy, options: .init(record: .never, timeout: 0.2))

            #expect(failure?.hasPrefix("Exceeded timeout of 0.2 seconds") == true)
            #expect(view.superview === superview)
            #expect(view.frame == frame)
        }

        #if os(iOS) || os(macOS)
            @Test func `timeout keeps the hierarchy`() async {
                let (container, _) = container(with: SpecialView.scene.make(color: .red, frame: square))
                container.addSubview(neverLoadingWebView(frame: square))
                layOut(container)
                let before = HierarchyState(container)

                let failure = await failure(of: container, as: .image, timeout: 0.2)

                #expect(failure?.hasPrefix("Exceeded timeout of 0.2 seconds") == true)
                #expect(HierarchyState(container) == before)
            }

            @Test func `web view uses the appearance of its surroundings`() async {
                func webView() -> WKWebView {
                    let webView = WKWebView(frame: square)
                    webView.loadHTMLString(
                        """
                        <style>
                          body { background: rgb(255, 0, 0) }
                          @media (prefers-color-scheme: dark) { body { background: rgb(0, 0, 255) } }
                        </style>
                        """,
                        baseURL: nil
                    )
                    return webView
                }
                func page(isDark: Bool) async -> PlatformImage {
                    let container = PlatformView(frame: square)
                    container.addSubview(webView())
                    #if os(macOS)
                        container.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
                        return await snapshot(container)
                    #else
                        let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
                        return await snapshot(container, as: .image(traits: traits))
                    #endif
                }

                let red = await snapshot(ordinaryView(color: .red, frame: square))
                let blue = await snapshot(ordinaryView(color: .blue, frame: square))
                #expect(await visibleDifference(red, page(isDark: false)) == nil)
                #expect(await visibleDifference(blue, page(isDark: true)) == nil)
            }
        #endif

        #if os(macOS)
            @Test(arguments: SpecialView.allCases)
            func `SwiftUI view next to a special view is drawn before it disappears`(kind: SpecialView) async {
                func screen(with view: PlatformView) -> NSHostingView<DisappearingScreen> {
                    let hostingView = NSHostingView(rootView: DisappearingScreen(view: view))
                    hostingView.frame = CGRect(x: 0, y: 0, width: 60, height: 60)
                    return hostingView
                }

                let image = await snapshot(screen(with: kind.make(color: .red, frame: square)))
                let expected = await snapshot(screen(with: ordinaryView(color: .red, frame: square)))

                #expect(visibleDifference(expected, image) == nil)
            }

            @Test(arguments: SpecialView.allCases, [NSLayoutConstraint.Attribute.centerX, .trailing])
            func `label next to a special view keeps its size`(
                kind: SpecialView, alignment: NSLayoutConstraint.Attribute
            ) async {
                // NB: The edges of the label are between pixels at a scale of 1, but not at a scale of 2.
                let container = PlatformView(frame: CGRect(x: 0, y: 0, width: 201, height: 40))
                let label = NSTextField(labelWithString: "A longer label")
                let special = kind.make(color: .red, frame: square)
                for view in [label, special] {
                    view.translatesAutoresizingMaskIntoConstraints = false
                    container.addSubview(view)
                }
                NSLayoutConstraint.activate([
                    NSLayoutConstraint(
                        item: label, attribute: alignment, relatedBy: .equal,
                        toItem: container, attribute: alignment, multiplier: 1, constant: 0
                    ),
                    label.topAnchor.constraint(equalTo: container.topAnchor),
                    special.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                    special.topAnchor.constraint(equalTo: container.topAnchor),
                    special.widthAnchor.constraint(equalToConstant: 20),
                    special.heightAnchor.constraint(equalToConstant: 20)
                ])
                layOut(container)
                let frames = container.subviews.map(\.frame)

                _ = await snapshot(container)
                #expect(container.subviews.map(\.frame) == frames)

                layOut(container)
                #expect(container.subviews.map(\.frame) == frames)
            }

            @Test(arguments: SpecialView.allCases) func `special view keeps its container`(kind: SpecialView) async {
                let scrollView = NSScrollView(frame: square)
                let documentView = kind.make(color: .red, frame: square)
                scrollView.documentView = documentView
                let window = NSWindow()
                window.isReleasedWhenClosed = false
                let contentView = kind.make(color: .red, frame: square)
                window.contentView = contentView

                _ = await snapshot(documentView)
                _ = await snapshot(contentView)

                #expect(scrollView.documentView === documentView)
                #expect(window.contentView === contentView)
            }
        #endif

        /// Puts `view` between two other views, and constrains it to the container.
        private func container(with view: PlatformView) -> (PlatformView, [NSLayoutConstraint]) {
            let container = PlatformView(frame: square)
            let overlay = CGRect(x: 5, y: 5, width: 10, height: 10)
            view.translatesAutoresizingMaskIntoConstraints = false
            for subview in [
                ordinaryView(color: .blue, frame: square), view, ordinaryView(color: .green, frame: overlay)
            ] {
                container.addSubview(subview)
            }
            let constraints = [
                view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                view.topAnchor.constraint(equalTo: container.topAnchor),
                view.widthAnchor.constraint(equalToConstant: 20),
                view.heightAnchor.constraint(equalToConstant: 20)
            ]
            NSLayoutConstraint.activate(constraints)
            layOut(container)
            return (container, constraints)
        }

        private func layOut(_ view: PlatformView) {
            #if os(macOS)
                view.layoutSubtreeIfNeeded()
            #else
                view.layoutIfNeeded()
            #endif
        }

        private func failure<Value>(
            of value: Value,
            as strategy: Snapshotting<Value, PlatformImage>,
            timeout: TimeInterval = 5
        ) async -> String? {
            await verifySnapshotAsync(of: value, as: strategy, options: .init(record: .never, timeout: timeout))
        }
    }

    extension BaseSuite.SpecialViewTests {
        @Test(arguments: SpecialView.allCases, Appearance.allCases)
        func `special view looks like an ordinary view`(kind: SpecialView, appearance: Appearance) async {
            #if os(macOS)
                // NB: The opacity of an `SKView` has no effect on macOS, on screen either.
                guard kind != .sprite || (appearance != .transparent && appearance != .translucent) else {
                    return
                }
            #endif
            func container(with view: PlatformView) -> PlatformView {
                let container = PlatformView(frame: CGRect(x: 0, y: 0, width: 180, height: 180))
                // NB: The background shows what is transparent.
                container.addSubview(ordinaryView(color: .green, frame: container.bounds))
                let clip = PlatformView(frame: container.bounds)
                clip.addSubview(view)
                container.addSubview(clip)
                appearance.apply(to: view, in: clip)
                return container
            }
            let frame = CGRect(x: 30, y: 30, width: 120, height: 60)

            let special = container(with: kind.make(color: .red, frame: frame))
            let ordinary = container(with: ordinaryView(color: .red, frame: frame))

            // NB: Core Animation smooths the edges of images and colors differently.
            #expect(await visibleDifference(snapshot(ordinary), snapshot(special), precision: 0.99) == nil)
        }

        @Test func `views below a transparent sprite view are drawn`() async {
            func container(with view: PlatformView) -> PlatformView {
                let container = PlatformView(frame: square)
                container.addSubview(ordinaryView(color: .green, frame: square))
                container.addSubview(view)
                return container
            }
            let sprite = CGRect(x: 5, y: 5, width: 10, height: 10)
            let view = SKView(frame: square)
            view.allowsTransparency = true
            let scene = SKScene(size: square.size)
            scene.backgroundColor = .clear
            let node = SKSpriteNode(color: .red, size: sprite.size)
            node.position = CGPoint(x: sprite.midX, y: sprite.midY)
            scene.addChild(node)
            view.presentScene(scene)

            let expected = await snapshot(container(with: ordinaryView(color: .red, frame: sprite)))

            #expect(await visibleDifference(expected, snapshot(container(with: view))) == nil)
        }

        #if os(iOS) || os(macOS)
            @Test func `hidden web view doesn't have to load`() async {
                let container = PlatformView(frame: square)
                let webView = neverLoadingWebView(frame: square)
                webView.isHidden = true
                container.addSubview(webView)

                let failure = await failure(of: container, as: .image, timeout: 1)

                #expect(failure?.hasPrefix("Exceeded timeout") == false)
            }
        #endif
    }

    extension BaseSuite.SpecialViewTests {
        @Test func `background color of a SceneKit view is drawn`() async {
            let view = SCNView(frame: square)
            view.backgroundColor = .blue
            view.scene = SCNScene()
            let expected = await snapshot(ordinaryView(color: .blue, frame: square))

            #expect(await visibleDifference(expected, snapshot(view)) == nil)
            #expect(await visibleDifference(expected, snapshot(view)) == nil)
        }

        #if os(iOS) || os(macOS)
            @Test(arguments: [false, true], [false, true])
            func `translucent web page is drawn once`(isInWindow: Bool, isNested: Bool) async {
                let view = SpecialView.web.make(color: PlatformColor.red.withAlphaComponent(0.5), frame: square)
                view.makeWebViewTransparent()
                let container = PlatformView(frame: square)
                container.addSubview(view)
                #if os(macOS)
                    let window = NSWindow(contentRect: square, styleMask: [], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false
                    if isInWindow {
                        window.contentView?.addSubview(container)
                        window.orderFront(nil)
                    }
                    defer { window.close() }
                #else
                    let window = UIWindow(frame: square)
                    if isInWindow {
                        window.addSubview(container)
                        window.isHidden = false
                    }
                #endif

                let expected = await snapshot(
                    ordinaryView(color: PlatformColor.red.withAlphaComponent(0.5), frame: square)
                )

                #expect(await visibleDifference(expected, snapshot(isNested ? container : view)) == nil)
            }

            @Test func `web page fills each requested size`() async {
                let view = SpecialView.web.make(color: .red, frame: square)

                for size in [
                    CGSize(width: 250, height: 170), CGSize(width: 90, height: 60), CGSize(width: 250, height: 170)
                ] {
                    let expected = await snapshot(ordinaryView(color: .red, frame: CGRect(origin: .zero, size: size)))

                    #expect(await visibleDifference(expected, snapshot(view, as: .image(size: size))) == nil)
                }
            }
        #endif

        @Test(arguments: FirstFrame.allCases, SceneHost.allCases)
        func `first frame of a scene is drawn`(content: FirstFrame, host: SceneHost) async {
            let expected = await host.image(of: FirstFrameScene(nil))

            let image = await host.image(of: FirstFrameScene(content))

            #expect(visibleDifference(expected, image) == nil)
        }

        @Test(arguments: SpecialView.allCases) func `image has the requested size and scale`(kind: SpecialView) async {
            let size = CGSize(width: 50, height: 20)
            #if os(macOS)
                let strategies: [(CGFloat, Snapshotting<PlatformView, PlatformImage>)] = [(2, .image(size: size))]
            #else
                let strategies = [1, 2, 3].map { scale in
                    (scale, Snapshotting<PlatformView, PlatformImage>.image(
                        size: size, traits: UITraitCollection(displayScale: scale)
                    ))
                }
            #endif
            for (scale, strategy) in strategies {
                let ordinary = await snapshot(ordinaryView(color: .red, frame: square), as: strategy)
                let direct = await snapshot(kind.make(color: .red, frame: square), as: strategy)
                let container = PlatformView(frame: square)
                let special = kind.make(color: .red, frame: square)
                special.autoresizingMask = .flexibleSize
                container.addSubview(special)
                let embedded = await snapshot(container, as: strategy)

                for image in [direct, embedded] {
                    #expect(image.size == size)
                    #expect(image.pixelWidth == Int(size.width * scale))
                    #expect(visibleDifference(ordinary, image) == nil)
                }
            }
        }

        @Test(arguments: SpriteLayout.all) func `scene is scaled like on screen`(layout: SpriteLayout) async {
            let frame = CGRect(x: 0, y: 0, width: 100, height: 50)
            let view = SKView(frame: frame)
            view.presentScene(layout.makeScene())
            let container = PlatformView(frame: frame)
            let embedded = SKView(frame: frame)
            embedded.presentScene(layout.makeScene())
            container.addSubview(embedded)

            let expected = await snapshot(layout.expectedView(frame: frame))

            #expect(await visibleDifference(expected, snapshot(view)) == nil)
            #expect(await visibleDifference(expected, snapshot(container)) == nil)
        }

        @Test func `scene strategy uses the requested size`() async {
            let layout = SpriteLayout.all[0]

            let image = await snapshot(layout.makeScene(), as: .image(size: CGSize(width: 100, height: 50)))

            let expected = await snapshot(layout.expectedView(frame: CGRect(x: 0, y: 0, width: 100, height: 50)))
            #expect(image.size == CGSize(width: 100, height: 50))
            #expect(visibleDifference(expected, image) == nil)
        }
    }

    /// When a scene moves its content to where it belongs.
    enum FirstFrame: CaseIterable {
        case update
        case action
        case constraint
        case didFinishUpdate
    }

    /// A green scene with a red square in its center, which is somewhere else before the first frame.
    private final class FirstFrameScene: SKScene {
        private let content: FirstFrame?
        private let square = SKSpriteNode(color: .red, size: CGSize(width: 10, height: 10))
        private let target = CGPoint(x: 20, y: 20)

        init(_ content: FirstFrame?) {
            self.content = content
            super.init(size: CGSize(width: 40, height: 40))
            backgroundColor = .green
            addChild(square)
            switch content {
                case nil:
                    square.position = target
                case .action:
                    square.run(.move(to: target, duration: 0))
                case .constraint:
                    square.constraints = [
                        .positionX(SKRange(constantValue: target.x), y: SKRange(constantValue: target.y))
                    ]
                case .update,
                     .didFinishUpdate:
                    break
            }
        }

        @available(*, unavailable) required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func update(_ currentTime: TimeInterval) {
            if content == .update {
                square.position = target
            }
        }

        override func didFinishUpdate() {
            if content == .didFinishUpdate {
                square.position = target
            }
        }
    }

    /// What a scene is snapshotted with.
    enum SceneHost: CaseIterable {
        case strategy
        case presentedScene
        case view
        case container
        #if os(macOS)
            // NB: On iOS and tvOS, SwiftUI doesn't start the scene before its view is on screen.
            case swiftUI
        #endif

        @MainActor func image(of scene: SKScene) async -> PlatformImage {
            let frame = CGRect(origin: .zero, size: scene.size)
            switch self {
                case .strategy:
                    return await snapshot(scene, as: .image(size: scene.size))
                case .presentedScene:
                    let view = SKView(frame: frame)
                    view.presentScene(scene)
                    let image = await snapshot(scene, as: .image(size: scene.size))
                    #expect(scene.view === view)
                    return image
                case .view,
                     .container:
                    let view = SKView(frame: frame)
                    view.presentScene(scene)
                    guard self == .container else {
                        return await snapshot(view as PlatformView)
                    }
                    let container = PlatformView(frame: frame)
                    container.addSubview(view)
                    return await snapshot(container)
                #if os(macOS)
                    case .swiftUI:
                        return await snapshot(
                            SpriteView(scene: scene).ignoresSafeArea(),
                            as: .image(layout: .fixed(width: frame.width, height: frame.height))
                        )
                #endif
            }
        }
    }

    /// Where a 50 by 50 point scene with a square in its center and one in its bottom left corner ends up
    /// in a view that is 100 by 50 points.
    struct SpriteLayout: Sendable {
        let scaleMode: SKSceneScaleMode
        /// The rectangles in the view, from its top left corner.
        let scene: CGRect
        let center: CGRect
        let corner: CGRect

        static let all = [
            SpriteLayout(
                scaleMode: .fill,
                scene: CGRect(x: 0, y: 0, width: 100, height: 50),
                center: CGRect(x: 30, y: 15, width: 40, height: 20),
                corner: CGRect(x: 0, y: 40, width: 20, height: 10)
            ),
            SpriteLayout(
                scaleMode: .aspectFill,
                scene: CGRect(x: 0, y: 0, width: 100, height: 50),
                center: CGRect(x: 30, y: 5, width: 40, height: 40),
                corner: .zero
            ),
            SpriteLayout(
                scaleMode: .aspectFit,
                scene: CGRect(x: 25, y: 0, width: 50, height: 50),
                center: CGRect(x: 40, y: 15, width: 20, height: 20),
                corner: CGRect(x: 25, y: 40, width: 10, height: 10)
            ),
            SpriteLayout(
                scaleMode: .resizeFill,
                scene: CGRect(x: 0, y: 0, width: 100, height: 50),
                center: CGRect(x: 15, y: 15, width: 20, height: 20),
                corner: CGRect(x: 0, y: 40, width: 10, height: 10)
            )
        ]

        @MainActor func makeScene() -> SKScene {
            let scene = SKScene(size: CGSize(width: 50, height: 50))
            scene.scaleMode = scaleMode
            scene.backgroundColor = .green
            for (color, frame) in [
                (PlatformColor.red, CGRect(x: 15, y: 15, width: 20, height: 20)),
                (.blue, CGRect(x: 0, y: 0, width: 10, height: 10))
            ] {
                let node = SKSpriteNode(color: color, size: frame.size)
                node.position = CGPoint(x: frame.midX, y: frame.midY)
                scene.addChild(node)
            }
            return scene
        }

        @MainActor func expectedView(frame: CGRect) -> PlatformView {
            let view = ordinaryView(color: .black, frame: frame)
            for (color, rect) in [(PlatformColor.green, scene), (.red, center), (.blue, corner)] {
                var rect = rect
                #if os(macOS)
                    rect.origin.y = frame.height - rect.maxY
                #endif
                view.addSubview(ordinaryView(color: color, frame: rect))
            }
            return view
        }
    }

    private extension PlatformView.AutoresizingMask {
        static var flexibleSize: Self {
            #if os(macOS)
                [.width, .height]
            #else
                [.flexibleWidth, .flexibleHeight]
            #endif
        }
    }

    private extension PlatformImage {
        var pixelWidth: Int? {
            #if os(macOS)
                representations.first?.pixelsWide
            #else
                cgImage?.width
            #endif
        }
    }

    extension BaseSuite.SpecialViewTests {
        #if os(iOS) || os(tvOS)
            @Test func `scene is captured again while settling`() async {
                let view = SKView(frame: square)
                let scene = SKScene(size: square.size)
                scene.backgroundColor = .red
                view.presentScene(scene)

                let timer = Task {
                    try await Task.sleep(for: .milliseconds(200))
                    scene.backgroundColor = .blue
                }
                let image = await withSnapshotTesting(settling: .untilStable(for: 0.5, timeout: 5)) {
                    await snapshot(view)
                }
                _ = await timer.result

                let expected = await snapshot(ordinaryView(color: .blue, frame: square))
                #expect(visibleDifference(expected, image) == nil)
            }
        #endif

        #if os(iOS)
            @Test func `web page is captured again while settling`() async {
                let webView = WKWebView(frame: square)
                webView.loadHTMLString(
                    """
                    <body style='background: rgb(255, 0, 0)'>
                    <script>setTimeout(() => document.body.style.background = 'rgb(0, 0, 255)', 600)</script>
                    """,
                    baseURL: nil
                )

                let image = await withSnapshotTesting(settling: .untilStable(for: 1.5, timeout: 5)) {
                    await snapshot(webView)
                }

                let expected = await snapshot(ordinaryView(color: .blue, frame: square))
                #expect(visibleDifference(expected, image) == nil)
            }
        #endif

        #if os(iOS) || os(macOS)
            @Test func `web view is compared with a reference`() async {
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString, isDirectory: true)
                defer { try? FileManager.default.removeItem(at: directory) }
                func verify(color: PlatformColor, record: SnapshotTestingConfiguration.Record) async -> String? {
                    await verifySnapshotAsync(
                        of: SpecialView.web.make(color: color, frame: square),
                        as: .image,
                        named: "web",
                        options: .init(record: record, snapshotDirectory: directory.path)
                    )
                }

                #expect(await verify(color: .red, record: .all)?.hasPrefix("Record mode is on.") == true)
                #expect(await verify(color: .red, record: .never) == nil)
                #expect(await verify(color: .blue, record: .never)?.hasPrefix("Snapshot \"web\"") == true)
            }

            @Test func `timeout points to the asynchronous assertion and releases the web view`() async {
                weak var released: WKWebView?
                func timeOut() -> String? {
                    let webView = neverLoadingWebView(frame: square)
                    released = webView
                    return verifySnapshot(of: webView, as: .image, options: .init(record: .never, timeout: 0.1))
                }

                let failure = timeOut()

                #expect(failure?.contains("assertSnapshotAsync") == true)
                // NB: WebKit and UIKit release the view with some delay.
                for _ in 0 ..< 20 where released != nil {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                #expect(released == nil)
            }
        #endif

        @Test func `metal view fails unless it is hidden`() async {
            let container = PlatformView(frame: square)
            let metalView = MTKView(frame: square)
            container.addSubview(metalView)

            let visible = await failure(of: container, as: .image)
            metalView.isHidden = true
            let hidden = await failure(of: container, as: .image)

            #expect(visible?.hasPrefix("Could not render an MTKView") == true)
            #expect(hidden?.hasPrefix("No reference was found on disk.") == true)
        }

        @Test func `empty metal view is left out`() async {
            let container = ordinaryView(color: .red, frame: square)
            container.addSubview(MTKView(frame: .zero, device: nil))

            let failure = await failure(of: container, as: .image)

            #expect(failure?.hasPrefix("No reference was found on disk.") == true)
        }
    }

    /// Changes to how a view is shown.
    enum Appearance: CaseIterable {
        case plain
        case hidden
        case insideHiddenView
        case transparent
        case translucent
        case roundedCorners
        case clippedBySuperview
        case transformed
        case withSubviews

        @MainActor func apply(to view: PlatformView, in superview: PlatformView) {
            switch self {
                case .plain:
                    break
                case .hidden:
                    view.isHidden = true
                case .insideHiddenView:
                    superview.isHidden = true
                case .transparent:
                    view.opacity = 0
                case .translucent:
                    view.opacity = 0.5
                case .roundedCorners:
                    view.clip(cornerRadius: 30)
                case .clippedBySuperview:
                    superview.frame = CGRect(x: 60, y: 30, width: 60, height: 60)
                    superview.bounds.origin = superview.frame.origin
                    superview.clip(cornerRadius: 30)
                case .withSubviews:
                    view.addSubview(ordinaryView(color: .blue, frame: CGRect(x: 15, y: 15, width: 60, height: 30)))
                    let top = ordinaryView(color: .yellow, frame: CGRect(x: 45, y: 25, width: 60, height: 10))
                    top.opacity = 0.5
                    view.addSubview(top)
                case .transformed:
                    #if os(macOS)
                        view.frameCenterRotation = 45
                    #else
                        view.transform = CGAffineTransform(rotationAngle: .pi / 4).scaledBy(x: 0.5, y: 1)
                    #endif
            }
        }
    }

    private extension PlatformView {
        var opacity: CGFloat {
            get {
                #if os(macOS)
                    alphaValue
                #else
                    alpha
                #endif
            }
            set {
                #if os(macOS)
                    alphaValue = newValue
                #else
                    alpha = newValue
                #endif
            }
        }

        func clip(cornerRadius: CGFloat) {
            #if os(macOS)
                wantsLayer = true
            #endif
            let layer: CALayer? = layer
            layer?.cornerRadius = cornerRadius
            layer?.masksToBounds = true
        }
    }

    private let square = CGRect(x: 0, y: 0, width: 20, height: 20)

    #if os(macOS)
        /// Shows text until it disappears, above another view.
        private struct DisappearingScreen: View {
            let view: NSView
            @State private var isVisible = true

            var body: some View {
                VStack {
                    if isVisible {
                        Text("Text")
                    }
                    Representable(view: view).frame(width: 20, height: 20)
                }
                .onDisappear { isVisible = false }
            }

            private struct Representable: NSViewRepresentable {
                let view: NSView

                func makeNSView(context: Context) -> NSView {
                    view
                }

                func updateNSView(_ view: NSView, context: Context) {}
            }
        }
    #endif

    /// What a snapshot must not change.
    private struct HierarchyState: Equatable {
        let view: ObjectIdentifier
        let frame: CGRect
        let subviews: [HierarchyState]
        let sublayers: [ObjectIdentifier]
        let constraints: [ObjectIdentifier]

        @MainActor init(_ view: PlatformView) {
            self.view = ObjectIdentifier(view)
            frame = view.frame
            // NB: WebKit changes its private views while a page loads.
            subviews = view.isWebView ? [] : view.subviews.map { HierarchyState($0) }
            #if os(macOS)
                // NB: AppKit adds the layers of subviews when it needs them.
                sublayers = []
            #else
                sublayers = view.isWebView ? [] : view.layer.sublayers?.map { ObjectIdentifier($0) } ?? []
            #endif
            constraints = view.constraints.map { ObjectIdentifier($0) }
        }
    }

    private extension PlatformView {
        var isWebView: Bool {
            #if os(tvOS)
                false
            #else
                self is WKWebView
            #endif
        }
    }
#endif
