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

    extension BaseSuite {
        /// Snapshots leave the hierarchy of what they snapshot as it was.
        @MainActor struct HierarchyTests {}
    }

    extension BaseSuite.HierarchyTests {
        @Test func `flexible subview keeps its size after a small snapshot`() async {
            let container = PlatformView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
            let subview = PlatformView(frame: CGRect(x: 10, y: 20, width: 80, height: 60))
            #if os(macOS)
                subview.autoresizingMask = [.width, .height]
            #else
                subview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            #endif
            container.addSubview(subview)

            _ = await snapshot(container, as: .image(size: CGSize(width: 10, height: 10)))

            #expect(container.frame == CGRect(x: 0, y: 0, width: 100, height: 100))
            #expect(subview.frame == CGRect(x: 10, y: 20, width: 80, height: 60))
        }

        #if os(macOS)
            @Test func `box that was never laid out looks the same in later snapshots`() async {
                let box = NSBox(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
                let contentView = PlatformView(frame: box.bounds)
                let subview = ordinaryView(color: .red, frame: CGRect(x: 5, y: 5, width: 90, height: 90))
                subview.autoresizingMask = [.width, .height]
                contentView.addSubview(subview)
                box.contentView = contentView

                let images = [await snapshot(box), await snapshot(box), await snapshot(box)]

                #expect(visibleDifference(images[0], images[1]) == nil)
                #expect(visibleDifference(images[0], images[2]) == nil)
            }
        #endif

        @Test func `scene keeps its size and view`() async {
            let view = SKView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
            let scene = SKScene(size: CGSize(width: 40, height: 40))
            scene.scaleMode = .resizeFill
            view.presentScene(scene)

            _ = await snapshot(view, as: .image(size: CGSize(width: 80, height: 20)))
            #expect(scene.size == CGSize(width: 40, height: 40))

            _ = await snapshot(scene, as: .image(size: CGSize(width: 80, height: 20)))
            #expect(scene.size == CGSize(width: 40, height: 40))
            #expect(scene.view === view)
        }

        @Test(arguments: [SKSceneScaleMode.fill, .aspectFill, .aspectFit, .resizeFill])
        func `presented scene stays in its view`(scaleMode: SKSceneScaleMode) async {
            let size = CGSize(width: 80, height: 20)
            let view = SKView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
            let scene = LoggingScene(scaleMode: scaleMode)
            view.presentScene(scene)
            scene.moves = []

            let image = await snapshot(scene, as: .image(size: size))

            #expect(scene.moves == [])
            #expect(scene.view === view)
            #expect(await visibleDifference(snapshot(LoggingScene(scaleMode: scaleMode), as: .image(size: size)), image) == nil)
        }

        @Test func `scene that clears itself looks the same in later snapshots`() async {
            let size = CGSize(width: 40, height: 40)
            let scene = ClearingScene(scaleMode: .fill)

            let first = await snapshot(scene, as: .image(size: size))
            let second = await snapshot(scene, as: .image(size: size))

            #expect(await visibleDifference(snapshot(LoggingScene(scaleMode: .fill), as: .image(size: size)), first) == nil)
            #expect(visibleDifference(first, second) == nil)
        }
    }

    /// A scene with a square in a corner, which logs when it moves to or from a view.
    private class LoggingScene: SKScene {
        var moves: [String] = []

        convenience init(scaleMode: SKSceneScaleMode) {
            self.init(size: CGSize(width: 40, height: 40))
            self.scaleMode = scaleMode
            backgroundColor = .green
            let square = SKSpriteNode(color: .red, size: CGSize(width: 20, height: 20))
            square.position = CGPoint(x: 10, y: 10)
            addChild(square)
        }

        override func didMove(to view: SKView) {
            moves.append("did")
        }

        override func willMove(from view: SKView) {
            moves.append("will")
        }
    }

    /// A scene that removes its content when it leaves a view.
    private final class ClearingScene: LoggingScene {
        override func willMove(from view: SKView) {
            super.willMove(from: view)
            removeAllChildren()
        }
    }

    #if os(iOS) || os(tvOS)
        extension BaseSuite.HierarchyTests {
            @Test(arguments: Outcome.allCases) func `subview returns to its superview`(outcome: Outcome) async {
                let container = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
                let views = colors.map { color in
                    let view = UIView()
                    view.backgroundColor = color
                    view.translatesAutoresizingMaskIntoConstraints = false
                    container.addSubview(view)
                    return view
                }
                let constraints = [
                    views[0].topAnchor.constraint(equalTo: container.topAnchor),
                    views[1].topAnchor.constraint(equalTo: views[0].bottomAnchor, constant: 5),
                    views[2].topAnchor.constraint(equalTo: views[1].bottomAnchor),
                    views[2].bottomAnchor.constraint(equalTo: container.bottomAnchor)
                ] + views.flatMap { view in
                    [
                        view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                        view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                        view.heightAnchor.constraint(equalTo: views[0].heightAnchor)
                    ]
                }.filter { $0.firstItem !== $0.secondItem }
                NSLayoutConstraint.activate(constraints)
                container.layoutIfNeeded()
                let frames = views.map(\.frame)
                let before = await snapshot(container)

                await outcome.produce(with: views[1])

                #expect(container.subviews == views)
                let inactiveConstraints = constraints.filter { !$0.isActive }
                #expect(inactiveConstraints == [])
                #expect(views.map(\.frame) == frames)
                #expect(views[1].autoresizingMask == [])
                #expect(await visibleDifference(before, snapshot(container)) == nil)
            }

            @Test func `constraints of a custom class return`() async {
                let container = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
                let view = ordinaryView(color: .red, frame: .zero)
                view.translatesAutoresizingMaskIntoConstraints = false
                container.addSubview(view)
                let constraints = [NSLayoutConstraint.Attribute.leading, .trailing, .top, .bottom].map { attribute in
                    CustomConstraint(
                        item: view, attribute: attribute, relatedBy: .equal,
                        toItem: container, attribute: attribute, multiplier: 1, constant: 0
                    )
                }
                NSLayoutConstraint.activate(constraints)
                let before = await snapshot(container)

                _ = await snapshot(view)

                let inactiveConstraints = constraints.filter { !$0.isActive }
                #expect(inactiveConstraints == [])
                #expect(await visibleDifference(before, snapshot(container)) == nil)
            }

            @Test func `control that was never laid out looks the same in later snapshots`() async {
                let view = UISegmentedControl(items: ["One", "Two", "Three"])
                view.frame = CGRect(x: 0, y: 0, width: 300, height: 84)

                let first = await snapshot(view)
                let second = await snapshot(view)

                #expect(visibleDifference(first, second) == nil)
            }

            @Test func `arranged subview returns to its stack view`() async {
                let views = colors.map { color in
                    let view = UIView()
                    view.backgroundColor = color
                    view.heightAnchor.constraint(equalToConstant: 10).isActive = true
                    return view
                }
                let stackView = UIStackView(arrangedSubviews: views)
                stackView.axis = .vertical
                stackView.setCustomSpacing(20, after: views[1])
                stackView.sendSubviewToBack(views[2])
                stackView.frame = CGRect(x: 0, y: 0, width: 50, height: 50)
                let subviews = stackView.subviews
                let before = await snapshot(stackView)

                _ = await snapshot(views[1])

                #expect(stackView.arrangedSubviews == views)
                #expect(stackView.subviews == subviews)
                #expect(stackView.customSpacing(after: views[1]) == 20)
                #expect(await visibleDifference(before, snapshot(stackView)) == nil)
            }

            @Test(arguments: Outcome.allCases, [true, false])
            func `child returns to its parent`(outcome: Outcome, usesView: Bool) async {
                let (parent, children) = container()
                parent.setOverrideTraitCollection(.init(userInterfaceStyle: .dark), forChild: children[1])
                let before = await snapshot(parent, as: .image)

                if usesView {
                    await outcome.produce(with: children[1].view)
                } else {
                    await outcome.produce(with: children[1])
                }

                // NB: The child goes to the end, because UIKit doesn't allow another place.
                #expect(parent.children == [children[0], children[2], children[1]])
                #expect(parent.view.subviews == children.map(\.view))
                let parents = children.map(\.parent)
                #expect(parents == [parent, parent, parent])
                #expect(parent.overrideTraitCollection(forChild: children[1])?.userInterfaceStyle == .dark)
                #expect(await visibleDifference(before, snapshot(parent, as: .image)) == nil)
            }

            @Test func `child returns to a navigation controller`() async {
                let children = colors.map(viewController)
                let parent = UINavigationController()
                parent.viewControllers = children
                let before = await snapshot(parent, as: .image)

                _ = await snapshot(children[1], as: .image)
                _ = await snapshot(children[2], as: .image)

                #expect(parent.viewControllers == children)
                #expect(await visibleDifference(before, snapshot(parent, as: .image)) == nil)
            }

            @Test func `child returns to a tab bar controller`() async {
                let children = colors.map(viewController)
                let parent = UITabBarController()
                parent.viewControllers = children
                parent.selectedIndex = 1
                let before = await snapshot(parent, as: .image)

                _ = await snapshot(children[0], as: .image)
                _ = await snapshot(children[1], as: .image)

                #expect(parent.viewControllers == children)
                #expect(parent.selectedViewController === children[1])
                #expect(await visibleDifference(before, snapshot(parent, as: .image)) == nil)
            }

            @Test func `siblings of a child don't move`() async {
                let (parent, children) = container()
                children.forEach { $0.moves = 0 }

                _ = await snapshot(children[0], as: .image)

                #expect(children[0].parent === parent)
                #expect(children[1].moves == 0)
                #expect(children[2].moves == 0)
            }

            @Test(arguments: [false, true]) func `view that contains the view of a child is drawn`(isVisible: Bool) async {
                let parent = viewController(.red)
                let child = viewController(.blue)
                let wrapper = UIView(frame: parent.view.bounds)
                parent.view.addSubview(wrapper)
                parent.addChild(child)
                wrapper.addSubview(child.view)
                child.didMove(toParent: parent)
                parent.setOverrideTraitCollection(.init(userInterfaceStyle: .dark), forChild: child)
                let window = window(rootViewController: parent, isVisible: isVisible)
                var style: UIUserInterfaceStyle?

                let image = await snapshot(wrapper, as: .image { style = child.traitCollection.userInterfaceStyle })

                #expect(style == .dark)
                let expected = ordinaryView(color: .blue, frame: wrapper.bounds)
                #expect(await visibleDifference(snapshot(expected), image) == nil)
                #expect(wrapper.superview === parent.view)
                #expect(child.view.superview === wrapper)
                #expect(child.parent === parent)
                #expect(parent.overrideTraitCollection(forChild: child)?.userInterfaceStyle == .dark)
                #expect(parent.view.window === (isVisible ? window : nil))
            }

            @Test(arguments: HostingChild.allCases) func `SwiftUI child is drawn`(target: HostingChild) async {
                let parent = viewController(.red)
                let child = UIHostingController(rootView: Color(uiColor: .blue).ignoresSafeArea())
                let cell = UITableViewCell(frame: CGRect(x: 0, y: 0, width: 60, height: 40))
                child.view.frame = cell.contentView.bounds
                parent.addChild(child)
                cell.contentView.addSubview(child.view)
                parent.view.addSubview(cell)
                child.didMove(toParent: parent)
                let window = window(rootViewController: parent, isVisible: true)

                let view: UIView = target == .view ? child.view : cell
                let image = await snapshot(view)

                let expected = ordinaryView(color: .blue, frame: view.bounds)
                #expect(await visibleDifference(snapshot(expected), image) == nil)
                #expect(child.parent === parent)
                #expect(child.view.superview === cell.contentView)
                #expect(child.view.window === window)
            }

            @Test func `content view returns to its visual effect view`() async {
                let effectView = UIVisualEffectView(effect: UIBlurEffect(style: .light))
                effectView.frame = CGRect(x: 0, y: 0, width: 50, height: 40)
                let contentView = effectView.contentView
                contentView.addSubview(ordinaryView(color: .red, frame: effectView.bounds))
                let subviews = effectView.subviews

                let image = await snapshot(contentView)

                #expect(await visibleDifference(snapshot(ordinaryView(color: .red, frame: effectView.bounds)), image) == nil)
                #expect(effectView.contentView === contentView)
                #expect(effectView.subviews == subviews)
                #expect(contentView.frame == effectView.bounds)
            }

            @Test(arguments: [false, true])
            func `root view controller that presents another one returns to its window`(usesView: Bool) async {
                let root = viewController(.red)
                let modal = viewController(.blue)
                let window = window(rootViewController: root, isVisible: true)
                root.present(modal, animated: false)

                let image = usesView ? await snapshot(root.view) : await snapshot(root, as: .image)

                #expect(await visibleDifference(snapshot(ordinaryView(color: .red, frame: window.bounds)), image) == nil)
                #expect(window.rootViewController === root)
                #expect(root.view.window === window)
                #expect(root.presentedViewController === modal)
            }

            @Test(arguments: ScrollingScreen.allCases)
            func `scroll view looks the same in later snapshots`(screen: ScrollingScreen) async {
                let config = ViewImageConfig(
                    safeArea: UIEdgeInsets(top: 50, left: 0, bottom: 30, right: 0), size: CGSize(width: 100, height: 200)
                )
                let expected = await snapshot(screen.make(), as: .image(on: config))
                let viewController = screen.make()

                _ = await verifySnapshotAsync(
                    of: viewController, as: .recursiveDescription(on: config), options: .init(record: .never)
                )
                let second = await snapshot(viewController, as: .image(on: config))
                let third = await snapshot(viewController, as: .image(on: config))

                #expect(await visibleDifference(expected, second) == nil)
                #expect(await visibleDifference(expected, third) == nil)
            }

            #if os(iOS)
                @Test func `SwiftUI list looks the same after snapshots on other devices`() async {
                    let viewController = UIHostingController(rootView: NavigationStack {
                        List(0 ..< 20) { Text("Row \($0)") }.navigationTitle("Title")
                    })

                    let first = await snapshot(viewController, as: .image(on: .iPhoneSe))
                    _ = await snapshot(viewController, as: .image(on: .iPhone17Pro(.landscape)))
                    _ = await snapshot(viewController, as: .image(on: .iPadPro11))
                    let last = await snapshot(viewController, as: .image(on: .iPhoneSe))

                    #expect(visibleDifference(first, last) == nil)
                }
            #endif

            private func window(rootViewController: UIViewController, isVisible: Bool) -> UIWindow {
                let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
                if isVisible {
                    window.rootViewController = rootViewController
                    window.isHidden = false
                    window.layoutIfNeeded()
                }
                return window
            }

            /// Creates a view controller with three children, whose views overlap.
            private func container() -> (UIViewController, [MovingViewController]) {
                let parent = viewController(.white)
                let children = colors.map { color in
                    let child = MovingViewController()
                    child.view.backgroundColor = color
                    return child
                }
                for (index, child) in children.enumerated() {
                    parent.addChild(child)
                    child.view.frame = CGRect(x: 10 * index, y: 10 * index, width: 30, height: 30)
                    parent.view.addSubview(child.view)
                    child.didMove(toParent: parent)
                }
                return (parent, children)
            }

            private func viewController(_ color: UIColor) -> UIViewController {
                let viewController = UIViewController()
                viewController.view.backgroundColor = color
                viewController.view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
                return viewController
            }
        }

        private final class CustomConstraint: NSLayoutConstraint {}

        /// Counts how often it moves to and from a parent.
        private final class MovingViewController: UIViewController {
            var moves = 0

            override func willMove(toParent parent: UIViewController?) {
                super.willMove(toParent: parent)
                moves += 1
            }

            override func didMove(toParent parent: UIViewController?) {
                super.didMove(toParent: parent)
                moves += 1
            }
        }

        enum HostingChild: CaseIterable {
            case view
            case cell
        }

        /// Screens that UIKit scrolls to the top of the safe area.
        enum ScrollingScreen: CaseIterable {
            case table
            case collection
            case scrollView
            case childTable

            @MainActor func make() -> UIViewController {
                switch self {
                    case .table:
                        return ColorTableViewController()
                    case .collection:
                        return ColorCollectionViewController(collectionViewLayout: UICollectionViewFlowLayout())
                    case .scrollView:
                        let viewController = UIViewController()
                        let scrollView = UIScrollView()
                        scrollView.contentSize = CGSize(width: 100, height: 3000)
                        scrollView.addSubview(ordinaryView(color: .red, frame: CGRect(x: 0, y: 0, width: 100, height: 20)))
                        fill(viewController.view, with: scrollView)
                        return viewController
                    case .childTable:
                        let viewController = UIViewController()
                        let child = ColorTableViewController()
                        viewController.addChild(child)
                        fill(viewController.view, with: child.view)
                        child.didMove(toParent: viewController)
                        return viewController
                }
            }

            @MainActor private func fill(_ superview: UIView, with view: UIView) {
                view.frame = superview.bounds
                view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                superview.addSubview(view)
            }
        }

        /// Shows rows of different colors.
        private final class ColorTableViewController: UITableViewController {
            override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
                20
            }

            override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                let cell = UITableViewCell()
                cell.contentView.backgroundColor = colors[indexPath.row % colors.count]
                return cell
            }
        }

        /// Shows items of different colors.
        private final class ColorCollectionViewController: UICollectionViewController {
            override func viewDidLoad() {
                super.viewDidLoad()
                collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            }

            override func collectionView(
                _ collectionView: UICollectionView, numberOfItemsInSection section: Int
            ) -> Int {
                50
            }

            override func collectionView(
                _ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath
            ) -> UICollectionViewCell {
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
                cell.contentView.backgroundColor = colors[indexPath.item % colors.count]
                return cell
            }
        }

        /// The ways that a snapshot can end.
        enum Outcome: CaseIterable {
            case image
            case description
            case failure
            case timeout

            @MainActor func produce(with view: UIView) async {
                switch self {
                    case .image:
                        _ = await snapshot(view, as: .image(size: size))
                    case .description:
                        await verify(view, as: .recursiveDescription(size: size))
                    case .failure:
                        let failingView = SKView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
                        view.addSubview(failingView)
                        await verify(view, as: .image(size: size))
                        failingView.removeFromSuperview()
                    case .timeout:
                        await withSnapshotTesting(settling: .untilStable(for: 60, timeout: 60)) {
                            await verify(view, as: .image(size: size), timeout: 0.05)
                        }
                }
            }

            @MainActor func produce(with viewController: UIViewController) async {
                switch self {
                    case .image:
                        _ = await snapshot(viewController, as: .image(size: size))
                    case .description:
                        await verify(viewController, as: .recursiveDescription(size: size))
                        await verify(viewController, as: .hierarchy)
                    case .failure:
                        let failingView = SKView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
                        viewController.view.addSubview(failingView)
                        await verify(viewController, as: .image(size: size))
                        failingView.removeFromSuperview()
                    case .timeout:
                        await withSnapshotTesting(settling: .untilStable(for: 60, timeout: 60)) {
                            await verify(viewController, as: .image(size: size), timeout: 0.05)
                        }
                }
            }

            private var size: CGSize {
                CGSize(width: 50, height: 60)
            }

            @MainActor private func verify<Value>(
                _ value: Value,
                as strategy: Snapshotting<Value, some Any>,
                timeout: TimeInterval = 5
            ) async {
                let failure = await verifySnapshotAsync(
                    of: value, as: strategy, options: .init(record: .never, timeout: timeout)
                )
                #expect(failure?.hasPrefix("Exceeded timeout") == (self == .timeout))
                #expect(failure?.hasPrefix("Could not render an SKView") == (self == .failure))
            }
        }

        private let colors: [UIColor] = [.red, .green, .blue]
    #endif
#endif
