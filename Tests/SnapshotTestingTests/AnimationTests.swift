@_spi(Internals) @testable import SnapshotTesting
import XCTest

#if os(iOS) || os(tvOS)
    import UIKit
#endif

// SwiftPM's Linux XCTest discovery requires async wrappers for @MainActor test methods.
// swiftformat:disable redundantAsync

@MainActor final class AnimationTests: BaseTestCase {
    func testConfigurationDefaultsAndOverrides() async {
        XCTAssertEqual(SnapshotTestingConfiguration.resolvedAnimations, .disabled)
        XCTAssertEqual(SnapshotTestingConfiguration.resolvedSettling, .immediately)

        withSnapshotTesting(animations: .frozen(at: 0.5), settling: .untilStable(for: 0.5, timeout: 1)) {
            XCTAssertEqual(SnapshotTestingConfiguration.resolvedAnimations, .frozen(at: 0.5))
            XCTAssertEqual(SnapshotTestingConfiguration.resolvedSettling, .untilStable(for: 0.5, timeout: 1))

            withSnapshotTesting(SnapshotTestingConfiguration().usingAnimations(.enabled)) {
                XCTAssertEqual(SnapshotTestingConfiguration.resolvedAnimations, .enabled)
                XCTAssertEqual(SnapshotTestingConfiguration.resolvedSettling, .untilStable(for: 0.5, timeout: 1))
            }
        }
    }

    #if os(iOS) || os(tvOS)
        func testDisabledAnimationsRenderFinalState() async {
            let image = await snapshot(FadeInViewController(), as: .disabled)

            XCTAssertEqual(redness(of: image), 255)
        }

        func testFrozenAnimationsRenderGivenTime() async {
            let start = await snapshot(FadeInViewController(), as: .frozen(at: 0))
            let middle = await snapshot(FadeInViewController(), as: .frozen(at: 1))
            let end = await snapshot(FadeInViewController(), as: .frozen(at: 2))

            XCTAssertEqual(redness(of: start), 0)
            XCTAssertEqual(redness(of: middle), 128, accuracy: 1)
            XCTAssertEqual(redness(of: end), 255)
        }

        func testAnimationStateIsRestoredAfterSnapshot() async {
            let viewController = FadeInViewController()

            _ = await snapshot(viewController, as: .disabled)
            XCTAssertTrue(UIView.areAnimationsEnabled)

            _ = await snapshot(viewController, as: .frozen(at: 1))
            XCTAssertEqual(viewController.view.layer.speed, 1)
            XCTAssertEqual(viewController.view.layer.timeOffset, 0)
        }

        func testAnimationStateIsRestoredAfterOverlappingSnapshots() async {
            let snapshots = [0.05, 0.1].map { delay in
                Task { await verifyBlankView(settlingDelay: delay) }
            }
            for snapshot in snapshots {
                _ = await snapshot.value
            }

            XCTAssertTrue(UIView.areAnimationsEnabled)
        }

        func testAnimationStateIsRestoredWhenAsyncSnapshotEndsDuringSynchronousOne() async {
            let first = Task { await verifyBlankView(settlingDelay: 0.05) }
            while UIView.areAnimationsEnabled {
                await Task.yield()
            }
            _ = verifySnapshot(
                of: UIViewController(), as: blankViewStrategy(settlingDelay: 0.2), options: .init(record: .never)
            )
            _ = await first.value

            XCTAssertTrue(UIView.areAnimationsEnabled)
        }

        func testAnimationStateIsRestoredAfterTimeout() async {
            let asyncFailure = await verifyBlankView(settlingDelay: 1, timeout: 0.05)
            XCTAssertTrue(UIView.areAnimationsEnabled)

            let viewController = UIViewController()
            let failure = verifySnapshot(
                of: viewController,
                as: blankViewStrategy(settlingDelay: 1),
                options: .init(record: .never, timeout: 0.05)
            )
            XCTAssertTrue(UIView.areAnimationsEnabled)
            XCTAssertNil(viewController.view.window)

            for failure in [asyncFailure, failure] {
                XCTAssertEqual(failure?.hasPrefix("Exceeded timeout of 0.05 seconds"), true)
            }
        }

        private func verifyBlankView(settlingDelay: TimeInterval, timeout: TimeInterval = 5) async -> String? {
            await verifySnapshotAsync(
                of: UIViewController(),
                as: blankViewStrategy(settlingDelay: settlingDelay),
                options: .init(record: .never, timeout: timeout)
            )
        }

        private func blankViewStrategy(settlingDelay: TimeInterval) -> Snapshotting<UIViewController, UIImage> {
            .image(on: probeConfig, settlingDelay: settlingDelay)
        }

        func testSettlingRendersUntilStable() async {
            let immediate = await snapshot(ColorCyclingView(), settling: .immediately)
            let settled = await snapshot(ColorCyclingView(), settling: .untilStable())

            XCTAssertEqual(redness(of: immediate), 0)
            XCTAssertEqual(redness(of: settled), 255)
        }

        func testSettlingStopsAtTimeout() async {
            let view = ColorCyclingView(changes: .max)
            let start = Date()

            _ = await snapshot(view, settling: .untilStable(timeout: 0.3))

            let elapsed = Date().timeIntervalSince(start)
            XCTAssertGreaterThanOrEqual(elapsed, 0.3)
            XCTAssertLessThan(elapsed, 1)
        }

        func testSettlingIgnoresOneLongBlockOfTheMainActor() async {
            let timer = blockMainActor(for: 1, repeats: false)
            defer { timer.invalidate() }

            let settled = await snapshot(ColorCyclingView(changes: 10), settling: .untilStable(for: 0.25, timeout: 0.9))

            XCTAssertEqual(redness(of: settled), 255)
        }

        func testSettlingIgnoresManyShortBlocksOfTheMainActor() async {
            let timer = blockMainActor(for: 0.3, repeats: true)
            defer { timer.invalidate() }

            let settled = await snapshot(ColorCyclingView(changes: 10), settling: .untilStable(for: 0.25, timeout: 2))

            XCTAssertEqual(redness(of: settled), 255)
        }

        func testSettlingDelayIgnoresABlockOfTheMainActor() async {
            let timer = blockMainActor(for: 1, repeats: false)
            defer { timer.invalidate() }
            let viewController = UIViewController()
            viewController.view = ColorCyclingView(changes: 10)

            let settled = await run(
                Snapshotting<UIViewController, UIImage>.image(on: probeConfig, settlingDelay: 0.8), on: viewController
            )

            XCTAssertEqual(redness(of: settled), 255)
        }

        /// Blocks the main actor on the run loop, as another test's work would.
        private func blockMainActor(for duration: TimeInterval, repeats: Bool) -> Timer {
            let timer = Timer(timeInterval: 0.001, repeats: repeats) { _ in
                Thread.sleep(forTimeInterval: duration)
            }
            RunLoop.main.add(timer, forMode: .common)
            return timer
        }

        private func snapshot(
            _ viewController: UIViewController,
            as animations: SnapshotTestingConfiguration.Animations
        ) async -> UIImage {
            await withSnapshotTesting(animations: animations) {
                await run(Snapshotting<UIViewController, UIImage>.image(on: probeConfig), on: viewController)
            }
        }

        private func snapshot(
            _ view: UIView,
            settling: SnapshotTestingConfiguration.Settling
        ) async -> UIImage {
            await withSnapshotTesting(settling: settling) {
                await run(Snapshotting<UIView, UIImage>.image(traits: probeConfig.traits), on: view)
            }
        }

        private func run<Value>(_ strategy: Snapshotting<Value, UIImage>, on value: Value) async -> UIImage {
            // NB: Strategies read the configuration when the snapshot starts, so start it here.
            let async = strategy.snapshot(value)
            return await withCheckedContinuation { continuation in
                async.run { continuation.resume(returning: $0) }
            }
        }
    #endif
}

#if os(iOS) || os(tvOS)
    private let probeConfig = ViewImageConfig(
        safeArea: .zero,
        size: CGSize(width: 10, height: 10),
        traits: UITraitCollection(displayScale: 1)
    )

    /// How red the center pixel is, from `0` (white or clear) to `255` (opaque red).
    @MainActor private func redness(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else {
            return -1
        }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(
                cgImage,
                in: CGRect(
                    x: -cgImage.width / 2,
                    y: -cgImage.height / 2,
                    width: cgImage.width,
                    height: cgImage.height
                )
            )
        }
        return Int(pixel[0]) - Int(pixel[1])
    }

    /// Fades a red square in over two seconds when it appears.
    private final class FadeInViewController: UIViewController {
        private let square = UIView()

        override func viewDidLoad() {
            super.viewDidLoad()
            square.backgroundColor = .red
            square.alpha = 0
            square.frame = view.bounds
            square.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(square)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            UIView.animate(withDuration: 2, delay: 0, options: .curveLinear) {
                self.square.alpha = 1
            }
        }
    }

    /// Changes to a new shade of gray every few milliseconds, then turns red, like content that
    /// loads after it appears.
    private final class ColorCyclingView: UIView {
        private var remainingChanges: Int
        private var shade = 0
        private var timer: Timer?

        init(changes: Int = 3) {
            self.remainingChanges = changes
            super.init(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
            backgroundColor = .white
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, timer == nil else {
                return
            }
            let timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.change() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        private func change() {
            remainingChanges -= 1
            shade = (shade + 1) % 256
            backgroundColor = UIColor(white: CGFloat(shade) / 255, alpha: 1)
            if remainingChanges <= 0 {
                backgroundColor = .red
                timer?.invalidate()
            }
        }

        override func removeFromSuperview() {
            timer?.invalidate()
            super.removeFromSuperview()
        }
    }
#endif
