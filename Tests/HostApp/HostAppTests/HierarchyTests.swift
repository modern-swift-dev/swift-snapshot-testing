import SnapshotTesting
import Testing
import UIKit

// NB: Extend the serialized suite, so that no other test shows a window at the same time.
extension KeyWindowSnapshotTests {
    @Test(arguments: [true, false])
    func `root view controller returns to its window`(drawHierarchyInKeyWindow: Bool) async throws {
        let root = viewController(.red)
        let window = try window(rootViewController: root)

        await takeSnapshot(of: root, drawHierarchyInKeyWindow: drawHierarchyInKeyWindow)

        #expect(window.rootViewController === root)
        #expect(root.view.window === window)
        #expect(root.view.frame == window.bounds)
    }

    @Test(arguments: [true, false], [true, false])
    func `root view controller keeps the one it presents`(
        isNavigationController: Bool, drawHierarchyInKeyWindow: Bool
    ) async throws {
        let content = viewController(.red)
        let root = isNavigationController ? UINavigationController(rootViewController: content) : content
        let window = try window(rootViewController: root)
        let modal = viewController(.blue)
        await present(modal, from: root)

        let image = await takeSnapshot(of: root, drawHierarchyInKeyWindow: drawHierarchyInKeyWindow)
        let viewImage = await run(
            Snapshotting<UIView, UIImage>.image(drawHierarchyInKeyWindow: drawHierarchyInKeyWindow).snapshot(root.view)
        )

        #expect(centerPixel(of: image) == [255, 0, 0, 255])
        #expect(centerPixel(of: viewImage) == [255, 0, 0, 255])
        #expect(window.rootViewController === root)
        #expect(root.view.window === window)
        #expect(root.presentedViewController === modal)
        #expect(modal.view.window === window)
        await dismiss(modal)
        #expect(root.presentedViewController == nil)
    }

    @Test(arguments: [true, false])
    func `view that contains the view of a child is drawn`(drawHierarchyInKeyWindow: Bool) async throws {
        let parent = viewController(.red)
        let child = viewController(.blue)
        let window = try window(rootViewController: parent)
        let wrapper = UIView(frame: CGRect(x: 10, y: 10, width: 50, height: 60))
        parent.view.addSubview(wrapper)
        parent.addChild(child)
        child.view.frame = wrapper.bounds
        wrapper.addSubview(child.view)
        child.didMove(toParent: parent)

        let image = await run(
            Snapshotting<UIView, UIImage>.image(drawHierarchyInKeyWindow: drawHierarchyInKeyWindow).snapshot(wrapper)
        )

        #expect(centerPixel(of: image) == [0, 0, 255, 255])
        #expect(wrapper.superview === parent.view)
        #expect(child.parent === parent)
        #expect(child.view.window === window)
    }

    @Test(arguments: [UIModalPresentationStyle.fullScreen, .pageSheet, .overFullScreen])
    func `presented view controller stays presented`(style: UIModalPresentationStyle) async throws {
        let root = viewController(.red)
        let window = try window(rootViewController: root)
        let modal = viewController(.blue)
        modal.modalPresentationStyle = style
        await present(modal, from: root)
        let superview = modal.view.superview
        let frame = modal.view.frame

        await takeSnapshot(of: modal, drawHierarchyInKeyWindow: true)
        await takeSnapshot(of: modal, drawHierarchyInKeyWindow: false)

        #expect(root.presentedViewController === modal)
        #expect(modal.view.superview === superview)
        #expect(modal.view.frame == frame)
        #expect(modal.view.window === window)
        await dismiss(modal)
        #expect(root.presentedViewController == nil)
    }

    @Test(arguments: [true, false])
    func `visible view controllers keep their safe area`(drawHierarchyInKeyWindow: Bool) async throws {
        let root = viewController(.red)
        let tab = viewController(.red)
        let tabBarController = UITabBarController()
        tabBarController.viewControllers = [tab, viewController(.blue)]
        let page = viewController(.red)
        let pageViewController = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        pageViewController.setViewControllers([page], direction: .forward, animated: false)

        for (rootViewController, viewController) in [
            (root, root), (tabBarController, tab), (tabBarController, tabBarController),
            (pageViewController, page), (pageViewController, pageViewController)
        ] {
            let window = try window(rootViewController: rootViewController)
            let safeArea = viewController.view.safeAreaInsets
            #expect(safeArea.top > 0)

            await takeSnapshot(of: viewController, drawHierarchyInKeyWindow: drawHierarchyInKeyWindow)

            window.layoutIfNeeded()
            #expect(viewController.view.safeAreaInsets == safeArea)
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    @Test func `child returns to a visible page view controller`() async throws {
        let parent = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        let child = viewController(.red)
        parent.setViewControllers([child], direction: .forward, animated: false)
        let window = try window(rootViewController: parent)
        let superview = child.view.superview

        await takeSnapshot(of: child, drawHierarchyInKeyWindow: true)

        #expect(parent.viewControllers == [child])
        #expect(child.parent === parent)
        #expect(child.view.superview === superview)
        #expect(child.view.window === window)
    }

    @Test func `child returns to a visible split view controller`() async throws {
        let parent = UISplitViewController(style: .doubleColumn)
        let child = viewController(.red)
        parent.setViewController(viewController(.blue), for: .primary)
        parent.setViewController(child, for: .secondary)
        let window = try window(rootViewController: parent)
        let container = child.parent

        await takeSnapshot(of: child, drawHierarchyInKeyWindow: true)

        window.layoutIfNeeded()
        #expect(parent.viewController(for: .secondary) === child)
        #expect(child.parent === container)
        #expect(child.view.window === window)
    }

    private func viewController(_ color: UIColor) -> UIViewController {
        let viewController = UIViewController()
        viewController.view.backgroundColor = color
        return viewController
    }

    private func window(rootViewController: UIViewController) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
        window.rootViewController = rootViewController
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    private func present(_ viewController: UIViewController, from presenter: UIViewController) async {
        await withCheckedContinuation { continuation in
            presenter.present(viewController, animated: false) { continuation.resume() }
        }
    }

    private func dismiss(_ viewController: UIViewController) async {
        await withCheckedContinuation { continuation in
            viewController.dismiss(animated: false) { continuation.resume() }
        }
    }

    @discardableResult
    private func takeSnapshot(of viewController: UIViewController, drawHierarchyInKeyWindow: Bool) async -> UIImage {
        let strategy = Snapshotting<UIViewController, UIImage>.image(
            drawHierarchyInKeyWindow: drawHierarchyInKeyWindow, size: CGSize(width: 50, height: 60)
        )
        return await run(strategy.snapshot(viewController))
    }
}
