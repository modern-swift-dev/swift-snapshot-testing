import SnapshotTesting
import SwiftUI
import Testing
import UIKit
import XCTest

@MainActor @Suite(.serialized) struct KeyWindowSnapshotTests {
    @Test func `navigation stack inherits safe area`() throws {
        let (_, geometry) = try capture(NavigationScreen(), config: .iPhoneSe)

        #expect(geometry.navigationSafeArea == geometry.hostingSafeArea)
        #expect(geometry.navigationBarMinY == geometry.hostingSafeArea.top)
    }

    @Test func `key window uses configured safe area`() throws {
        let (_, geometry) = try capture(NavigationScreen(), config: .iPhoneSe)

        #expect(geometry.windowSize == CGSize(width: 320, height: 568))
        #expect(geometry.hostingSafeArea == ViewImageConfig.iPhoneSe.safeArea)
    }

    @Test func `repeated navigation stack snapshots match`() throws {
        let (firstImage, firstGeometry) = try capture(NavigationScreen(), config: .iPhoneSe)
        for _ in 1 ... 4 {
            let (image, geometry) = try capture(NavigationScreen(), config: .iPhoneSe)
            #expect(geometry == firstGeometry)
            #expect(Diffing<UIImage>.image.diffV2(firstImage, image) == nil)
        }
    }

    @Test func `key window frame is restored`() throws {
        let window = try #require(keyWindow())

        _ = try capture(NavigationScreen(), config: .iPhoneSe)

        #expect(window.frame == window.screen.bounds)
    }

    @Test func `view outside of key window uses key window scene`() throws {
        let keyWindow = try #require(keyWindow())
        let keyWindowScene = try #require(keyWindow.windowScene)
        let viewController = UIViewController()
        var window: UIWindow?
        let strategy = Snapshotting<UIViewController, UIImage>.image(
            size: CGSize(width: 10, height: 10),
            prepare: { window = viewController.view.window }
        )

        strategy.snapshot(viewController).run { _ in }

        let snapshotWindow = try #require(window)
        #expect(snapshotWindow !== keyWindow)
        #expect(snapshotWindow.windowScene === keyWindowScene)
    }

    @Test func `settling delay completes in synchronous test`() {
        let strategy = Snapshotting<NavigationScreen, UIImage>.image(
            drawHierarchyInKeyWindow: true,
            layout: .device(config: .iPhoneSe),
            settlingDelay: 0.05
        )
        let tookSnapshot = XCTestExpectation(description: "Took snapshot")
        strategy.snapshot(NavigationScreen()).run { _ in tookSnapshot.fulfill() }

        #expect(XCTWaiter.wait(for: [tookSnapshot], timeout: 2) == .completed)
    }

    @Test func `async assertion runs main queue work before capture`() async {
        let state = MainQueueState()
        let strategy = Snapshotting<MainQueueScreen, UIImage>.image(
            drawHierarchyInKeyWindow: true,
            layout: .device(config: .iPhoneSe),
            settlingDelay: 0.05,
            prepare: { state.didRunBeforeCapture = state.didRun }
        )

        let snapshotDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: snapshotDirectory) }

        _ = await verifySnapshotAsync(
            of: MainQueueScreen(state: state),
            as: strategy,
            options: .init(record: .never, snapshotDirectory: snapshotDirectory.path)
        )

        #expect(state.didRunBeforeCapture)
    }

    @Test func `key window is restored after overlapping snapshots`() async throws {
        let window = try #require(keyWindow())
        let rootViewController = window.rootViewController

        async let first = verifyText(settlingDelay: 0.05)
        async let second = verifyText(settlingDelay: 0.1)
        _ = await (first, second)

        #expect(window.rootViewController === rootViewController)
        #expect(window.frame == window.screen.bounds)
    }

    @Test func `key window is restored when async snapshot ends during synchronous one`() async throws {
        let window = try #require(keyWindow())
        let rootViewController = window.rootViewController

        let windowCount = allWindows().count
        let first = Task { await verifyText(settlingDelay: 0.05) }
        while allWindows().count == windowCount {
            await Task.yield()
        }
        _ = verifySnapshot(
            of: Text("Content"),
            as: .image(
                drawHierarchyInKeyWindow: true,
                layout: .device(config: .iPhoneSe),
                settlingDelay: 0.2
            ),
            options: .init(record: .never)
        )
        _ = await first.value

        #expect(window.rootViewController === rootViewController)
        #expect(window.frame == window.screen.bounds)
    }

    @Test func `key window is restored after timeout`() async throws {
        let window = try #require(keyWindow())
        let rootViewController = window.rootViewController

        let failure = await verifyText(settlingDelay: 1, timeout: 0.05)

        #expect(failure?.hasPrefix("Exceeded timeout of 0.05 seconds") == true)
        #expect(window.rootViewController === rootViewController)
        #expect(window.frame == window.screen.bounds)
        #expect(UIView.areAnimationsEnabled)
    }

    private func verifyText(settlingDelay: TimeInterval, timeout: TimeInterval = 5) async -> String? {
        await verifySnapshotAsync(
            of: Text("Content"),
            as: .image(
                drawHierarchyInKeyWindow: true,
                layout: .device(config: .iPhoneSe),
                settlingDelay: settlingDelay
            ),
            options: .init(record: .never, timeout: timeout)
        )
    }
}

private struct NavigationScreen: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                Text("Content")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle("Title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Menu("Options") {
                    Button("Option") {}
                }
            }
        }
    }
}

@MainActor private final class MainQueueState {
    var didRun = false
    var didRunBeforeCapture = false
}

/// A screen that schedules work on the main queue when it appears.
private struct MainQueueScreen: View {
    let state: MainQueueState

    var body: some View {
        Text("Content")
            .onAppear {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { state.didRun = true }
                }
            }
    }
}

private struct Geometry: Equatable {
    var windowSize: CGSize
    var hostingSafeArea: UIEdgeInsets
    var navigationSafeArea: UIEdgeInsets
    var navigationBarMinY: CGFloat
}

private enum CaptureError: Error {
    case missingSnapshot
    case missingNavigationController
}

@MainActor private final class GeometryBox {
    var geometry: Geometry?
}

/// Takes a key-window snapshot synchronously and records the navigation geometry right before
/// rendering.
@MainActor private func capture(
    _ view: NavigationScreen,
    config: ViewImageConfig
) throws -> (UIImage, Geometry) {
    let box = GeometryBox()
    let strategy = Snapshotting<NavigationScreen, UIImage>.image(
        drawHierarchyInKeyWindow: true,
        layout: .device(config: config),
        prepare: { box.geometry = navigationGeometry() }
    )
    var image: UIImage?
    strategy.snapshot(view).run { image = $0 }
    guard let image else {
        throw CaptureError.missingSnapshot
    }
    guard let geometry = box.geometry else {
        throw CaptureError.missingNavigationController
    }
    return (image, geometry)
}

@MainActor private func navigationGeometry() -> Geometry? {
    for window in allWindows() {
        guard let rootViewController = window.rootViewController,
              let navigationController = firstDescendant(
                  of: rootViewController, ofType: UINavigationController.self
              ),
              let hostingView = rootViewController.children.first?.view else {
            continue
        }
        return Geometry(
            windowSize: window.bounds.size,
            hostingSafeArea: hostingView.safeAreaInsets,
            navigationSafeArea: navigationController.view.safeAreaInsets,
            navigationBarMinY: navigationController.navigationBar.frame.minY
        )
    }
    return nil
}

@MainActor private func firstDescendant<T: UIViewController>(
    of viewController: UIViewController,
    ofType type: T.Type
) -> T? {
    if let match = viewController as? T {
        return match
    }
    for child in viewController.children {
        if let match = firstDescendant(of: child, ofType: type) {
            return match
        }
    }
    return nil
}

@MainActor private func allWindows() -> [UIWindow] {
    UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
}

@MainActor private func keyWindow() -> UIWindow? {
    allWindows().first(where: \.isKeyWindow)
}
