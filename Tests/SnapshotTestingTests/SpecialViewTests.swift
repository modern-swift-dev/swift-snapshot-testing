#if os(iOS) || os(macOS) || os(tvOS)
    import Foundation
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
