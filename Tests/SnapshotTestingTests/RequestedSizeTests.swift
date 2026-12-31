#if os(iOS) || os(macOS) || os(tvOS)
    import Foundation
    import SnapshotTesting
    import SwiftUI
    import Testing
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    extension BaseSuite {
        @MainActor struct RequestedSizeTests {}
    }

    extension BaseSuite.RequestedSizeTests {
        private var size: CGSize {
            CGSize(width: 200, height: 100)
        }

        @Test func `Auto Layout view has the requested size`() async {
            let view = autoLayoutView()
            let constraints = view.constraints

            let image = await snapshot(view, as: .image(size: size))

            #expect(image.size == size)
            #expect(await visibleDifference(snapshot(expectedView()), image) == nil)
            #expect(view.constraints == constraints)
            #expect(!view.translatesAutoresizingMaskIntoConstraints)
        }

        @Test func `constrained subview has the requested size`() async {
            let container = PlatformView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
            let view = autoLayoutView()
            container.addSubview(view)
            let constraints = [
                view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                view.topAnchor.constraint(equalTo: container.topAnchor),
                view.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ]
            NSLayoutConstraint.activate(constraints)
            #if os(macOS)
                container.layoutSubtreeIfNeeded()
            #else
                container.layoutIfNeeded()
            #endif

            let image = await snapshot(view, as: .image(size: size))
            let after = await snapshot(container)

            #expect(image.size == size)
            #expect(await visibleDifference(snapshot(expectedView()), image) == nil)
            let inactiveConstraints = constraints.filter { !$0.isActive }
            #expect(inactiveConstraints == [])
            #expect(after.size == CGSize(width: 50, height: 50))
            #expect(view.frame == container.bounds)
        }

        @Test func `view controller with an Auto Layout view has the requested size`() async {
            #if os(macOS)
                let viewController = NSViewController()
            #else
                let viewController = UIViewController()
            #endif
            viewController.view = autoLayoutView()

            let image = await snapshot(viewController, as: .image(size: size))

            #expect(image.size == size)
            #expect(await visibleDifference(snapshot(expectedView()), image) == nil)
        }

        @Test func `size that conflicts with required constraints fails`() async {
            let view = autoLayoutView()
            view.widthAnchor.constraint(equalToConstant: 50).isActive = true
            let constraints = view.constraints

            let failure = await verifySnapshotAsync(of: view, as: .image(size: size), options: .init(record: .never))

            #expect(failure?.contains("requested size 200.0×100.0") == true)
            #expect(failure?.contains("50.0×100.0") == true)
            #expect(view.constraints == constraints)
        }

        @Test(arguments: SizedView.allCases, [true, false])
        func `view that uses Auto Layout has exactly the requested size`(kind: SizedView, isInViewController: Bool) async {
            let view = kind.make()
            view.translatesAutoresizingMaskIntoConstraints = false

            let image: PlatformImage
            if isInViewController {
                let viewController = PlatformViewController()
                viewController.view = view
                image = await snapshot(viewController, as: .image(size: size))
            } else {
                image = await snapshot(view, as: .image(size: size))
            }

            #expect(image.size == size)
        }

        @Test(arguments: SelfSizingView.allCases, [true, false])
        func `view that chooses its own size is drawn`(kind: SelfSizingView, usesAutoLayout: Bool) async {
            let view = kind.make()
            view.translatesAutoresizingMaskIntoConstraints = !usesAutoLayout
            let inViewController = kind.make()
            let viewController = PlatformViewController()
            viewController.view = inViewController

            let failure = await verifySnapshotAsync(of: view, as: .image(size: size), options: .init(record: .never))
            let viewControllerFailure = await verifySnapshotAsync(
                of: viewController, as: .image(size: size), options: .init(record: .never)
            )

            #expect(failure?.hasPrefix("No reference was found on disk.") == true)
            #expect(viewControllerFailure?.hasPrefix("No reference was found on disk.") == true)
        }

        #if os(iOS) || os(tvOS)
            @Test func `view controller with an empty Auto Layout view has no size`() async {
                let viewController = UIViewController()
                viewController.view = autoLayoutView()

                // NB: Comparing an image without a size fails with an error that asks for one.
                #expect(await snapshot(viewController, as: .image).size == .zero)
            }

            @Test func `Auto Layout view without constraints keeps its own size`() async {
                let view = ordinaryView(color: .red, frame: CGRect(x: 0, y: 0, width: 50, height: 50))
                view.translatesAutoresizingMaskIntoConstraints = false

                let sized = await snapshot(view, as: .image(size: size))
                let image = await snapshot(view)

                #expect(sized.size == size)
                #expect(image.size == CGSize(width: 50, height: 50))
            }

            @Test func `view is only laid out with the size class of its window`() async {
                let view = SizeClassView(frame: CGRect(x: 0, y: 0, width: 340, height: 250))
                let window = UIWindow(frame: view.frame)
                // NB: Before that, a window has the size class of the screen.
                window.isHidden = false

                _ = await snapshot(view)

                #expect(view.sizeClasses == [window.traitCollection.verticalSizeClass])
            }

            @Test func `narrow alert is drawn`() async {
                let alert = UIAlertController(title: "Title", message: "Message", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))

                let failure = await verifySnapshotAsync(of: alert, as: .image(size: size), options: .init(record: .never))

                #expect(failure?.hasPrefix("No reference was found on disk.") == true)
            }
        #endif

        #if os(macOS)
            @Test(arguments: Arrangement.allCases)
            func `arranged subview returns to its arrangement`(arrangement: Arrangement) async {
                func makeContainer() -> (NSView, [NSView]) {
                    let views = [NSColor.red, .green, .blue].map { color in
                        let view = ordinaryView(color: color, frame: .zero)
                        view.widthAnchor.constraint(equalToConstant: 20).isActive = true
                        let height = view.heightAnchor.constraint(equalToConstant: 10)
                        height.priority = .defaultHigh
                        height.isActive = true
                        return view
                    }
                    views[1].constraints.forEach { $0.priority = .defaultLow }
                    let container = PlatformView(frame: CGRect(x: 0, y: 0, width: 50, height: 60))
                    let arrangedView = arrangement.make(views)
                    arrangedView.translatesAutoresizingMaskIntoConstraints = false
                    container.addSubview(arrangedView)
                    NSLayoutConstraint.activate([
                        arrangedView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                        arrangedView.topAnchor.constraint(equalTo: container.topAnchor)
                    ])
                    container.layoutSubtreeIfNeeded()
                    return (container, views)
                }
                let (container, views) = makeContainer()
                let (expected, expectedViews) = makeContainer()
                let constraints = container.descendantConstraints.count

                for _ in 0 ..< 2 {
                    let image = await snapshot(views[1], as: .image(size: size))
                    #expect(image.size == size)
                }

                #expect(await visibleDifference(snapshot(expected), snapshot(container)) == nil)
                #expect(container.descendantConstraints.count == constraints)
                views[1].isHidden = true
                expectedViews[1].isHidden = true
                #expect(await visibleDifference(snapshot(expected), snapshot(container)) == nil)
            }

            @Test func `split view keeps equal panes`() async {
                func splitView(width: CGFloat) -> NSSplitView {
                    let splitView = PlainSplitView(frame: CGRect(x: 0, y: 0, width: width, height: 80))
                    splitView.isVertical = true
                    splitView.dividerStyle = .thin
                    for color in [NSColor.red, .blue] {
                        let pane = ordinaryView(
                            color: color, frame: CGRect(x: 0, y: 0, width: (width - 1) / 2, height: 80)
                        )
                        pane.translatesAutoresizingMaskIntoConstraints = false
                        splitView.addArrangedSubview(pane)
                    }
                    splitView.layoutSubtreeIfNeeded()
                    splitView.setPosition((width - 1) / 2, ofDividerAt: 0)
                    return splitView
                }
                let view = splitView(width: 101)

                let image = await snapshot(view, as: .image(size: CGSize(width: 301, height: 80)))

                #expect(await visibleDifference(snapshot(splitView(width: 301)), image) == nil)
                #expect(await visibleDifference(snapshot(splitView(width: 101)), snapshot(view)) == nil)
            }

            @Test func `view with scaled bounds has the requested size`() async {
                let view = NSView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
                view.bounds.size = CGSize(width: 100, height: 100)
                view.addSubview(ordinaryView(color: .red, frame: CGRect(x: 0, y: 0, width: 50, height: 100)))

                let image = await snapshot(view, as: .image(size: size))

                #expect(image.size == size)
                let expected = PlatformView(frame: CGRect(origin: .zero, size: size))
                // NB: The scale of the bounds doesn't change, so the subview is half as large as its frame.
                expected.addSubview(ordinaryView(color: .red, frame: CGRect(x: 0, y: 0, width: 25, height: 50)))
                #expect(await visibleDifference(snapshot(expected), image) == nil)
            }
        #endif

        /// Creates a red view with a natural size, and a blue view with a margin inside of it.
        private func autoLayoutView() -> PlatformView {
            let view = ordinaryView(color: .red, frame: .zero)
            view.translatesAutoresizingMaskIntoConstraints = false
            let content = ordinaryView(color: .blue, frame: .zero)
            content.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(content)
            let width = content.widthAnchor.constraint(equalToConstant: 10)
            let height = content.heightAnchor.constraint(equalToConstant: 10)
            width.priority = .defaultLow
            height.priority = .defaultLow
            NSLayoutConstraint.activate([
                width,
                height,
                content.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
                content.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -5),
                content.topAnchor.constraint(equalTo: view.topAnchor, constant: 5),
                content.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -5)
            ])
            return view
        }

        /// The view from ``autoLayoutView()`` at the requested size, without Auto Layout.
        private func expectedView() -> PlatformView {
            let view = ordinaryView(color: .red, frame: CGRect(origin: .zero, size: size))
            view.addSubview(ordinaryView(color: .blue, frame: view.bounds.insetBy(dx: 5, dy: 5)))
            return view
        }
    }

    #if os(macOS)
        /// Views that manage the constraints of the views inside of them.
        enum Arrangement: CaseIterable {
            case stack
            case grid

            @MainActor func make(_ views: [NSView]) -> NSView {
                switch self {
                    case .stack:
                        let stackView = NSStackView(views: views)
                        stackView.orientation = .vertical
                        return stackView
                    case .grid:
                        return NSGridView(views: views.map { [$0] })
                }
            }
        }

        /// A split view without a visible divider, which AppKit only draws from the second snapshot on.
        private final class PlainSplitView: NSSplitView {
            override var dividerColor: NSColor {
                .clear
            }
        }

        private extension NSView {
            var descendantConstraints: [NSLayoutConstraint] {
                constraints + subviews.flatMap(\.descendantConstraints)
            }
        }

        typealias PlatformViewController = NSViewController
    #else
        typealias PlatformViewController = UIViewController
    #endif

    /// Views whose constraints apply to something else than their frame, or which have their own.
    enum SizedView: CaseIterable {
        case alignmentInsets
        case symbol
        #if os(macOS)
            case label
            case hostingView
        #else
            case segmentedControl
        #endif

        @MainActor func make() -> PlatformView {
            switch self {
                case .alignmentInsets:
                    return InsetView(frame: .zero)
                #if os(macOS)
                    case .symbol:
                        return NSImageView(
                            image: NSImage(systemSymbolName: "star", accessibilityDescription: nil) ?? NSImage()
                        )
                    case .label:
                        return NSTextField(labelWithString: "Label")
                    case .hostingView:
                        return NSHostingView(rootView: Text("Text"))
                #else
                    case .symbol:
                        return UIImageView(image: UIImage(systemName: "star"))
                    case .segmentedControl:
                        return UISegmentedControl(items: ["A", "B"])
                #endif
            }
        }
    }

    #if os(iOS) || os(tvOS)
        /// Remembers the vertical size classes it was laid out with.
        private final class SizeClassView: UIView {
            var sizeClasses: Set<UIUserInterfaceSizeClass> = []

            override func layoutSubviews() {
                super.layoutSubviews()
                sizeClasses.insert(traitCollection.verticalSizeClass)
            }
        }
    #endif

    private final class InsetView: PlatformView {
        #if os(macOS)
            override var alignmentRectInsets: NSEdgeInsets {
                NSEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
            }
        #else
            override var alignmentRectInsets: UIEdgeInsets {
                UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
            }
        #endif
    }

    /// Views that don't always take the size they are given.
    enum SelfSizingView: CaseIterable {
        #if os(macOS)
            case text
        #else
            case progress
            case tabBar
            case rotated
        #endif
        #if os(iOS)
            case `switch`
            case stepper
        #endif

        @MainActor func make() -> PlatformView {
            switch self {
                #if os(macOS)
                    case .text:
                        return NSTextView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
                #else
                    case .progress:
                        return UIProgressView(progressViewStyle: .default)
                    case .tabBar:
                        return UITabBar()
                    case .rotated:
                        let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
                        view.transform = CGAffineTransform(rotationAngle: .pi / 6)
                        return view
                #endif
                #if os(iOS)
                    case .switch:
                        return UISwitch()
                    case .stepper:
                        return UIStepper()
                #endif
            }
        }
    }
#endif
