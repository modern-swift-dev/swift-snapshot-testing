import SnapshotTesting
import Testing
import UIKit

// NB: Extend the serialized suite, so that no other test shows a window at the same time.
extension KeyWindowSnapshotTests {
    @Test func `overlapping snapshots keep their size and content`() async {
        var images: [UIImage] = []
        snapshot(of: ColorViewController(.red), size: CGSize(width: 100, height: 100), settlingDelay: 0.1)
            .run { images.append($0) }
        snapshot(of: ColorViewController(.blue), size: CGSize(width: 200, height: 300))
            .run { images.append($0) }
        while images.count < 2 {
            try? await Task.sleep(for: .milliseconds(10))
        }

        // NB: The first snapshot is still pending while the second one is taken.
        #expect(images.map(\.size) == [CGSize(width: 200, height: 300), CGSize(width: 100, height: 100)])
        #expect(isFilled(images[0], with: .blue))
        #expect(isFilled(images[1], with: .red))
    }

    @Test func `host app keeps its modal and first responder`() async throws {
        let window = try #require(keyWindow())
        let rootViewController = try #require(window.rootViewController)
        let modal = UIViewController()
        let field = UITextField(frame: CGRect(x: 0, y: 100, width: 100, height: 40))
        modal.view.addSubview(field)
        await withCheckedContinuation { continuation in
            rootViewController.present(modal, animated: false) { continuation.resume() }
        }
        #expect(field.becomeFirstResponder())

        _ = await run(snapshot(of: ColorViewController(.red), size: CGSize(width: 100, height: 100)))

        #expect(rootViewController.presentedViewController === modal)
        #expect(modal.view.window === window)
        #expect(field.isFirstResponder)
        #expect(window.isKeyWindow)
        await withCheckedContinuation { continuation in
            modal.dismiss(animated: false) { continuation.resume() }
        }
    }

    @Test func `views get the tint color and traits of the key window`() async throws {
        let window = try #require(keyWindow())
        window.tintColor = .red
        window.overrideUserInterfaceStyle = .dark
        window.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        window.traitOverrides[NumberTrait.self] = 3
        defer {
            window.tintColor = nil
            window.overrideUserInterfaceStyle = .unspecified
            window.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
            window.traitOverrides.remove(NumberTrait.self)
        }
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        var tintColor: UIColor?
        var traits: UITraitCollection?

        _ = await run(
            Snapshotting<UIView, UIImage>.image(drawHierarchyInKeyWindow: true) {
                tintColor = view.tintColor
                traits = view.traitCollection
            }.snapshot(view)
        )

        #expect(tintColor == .red)
        #expect(traits?.userInterfaceStyle == .dark)
        #expect(traits?.preferredContentSizeCategory == .accessibilityLarge)
        #expect(traits?[NumberTrait.self] == 3)
    }

    @Test func `layout margins follow each snapshot`() async {
        func margins(on config: ViewImageConfig, of viewController: UIViewController) async -> UIEdgeInsets {
            var margins = UIEdgeInsets.zero
            _ = await run(
                Snapshotting<UIViewController, UIImage>
                    .image(on: config, drawHierarchyInKeyWindow: true) { margins = viewController.view.layoutMargins }
                    .snapshot(viewController)
            )
            return margins
        }
        let withoutSafeArea = ViewImageConfig(safeArea: .zero, size: CGSize(width: 300, height: 500))
        let viewController = ColorViewController(.red)

        let first = await margins(on: withoutSafeArea, of: viewController)
        let second = await margins(on: .iPhoneX, of: viewController)

        #expect(await first == margins(on: withoutSafeArea, of: ColorViewController(.red)))
        #expect(await second == margins(on: .iPhoneX, of: ColorViewController(.red)))
        #expect(first != second)
    }

    @Test(arguments: [0, 20])
    func `scroll view isn't covered at the top`(safeAreaTop: CGFloat) async {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 150)
        let config = ViewImageConfig(
            safeArea: UIEdgeInsets(top: safeAreaTop, left: 0, bottom: 0, right: 0), size: frame.size
        )
        func image(of view: UIView) async -> UIImage {
            // NB: UIKit draws an effect around content that scrolls below the status bar.
            let content = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 500))
            content.backgroundColor = .red
            view.addSubview(content)
            let viewController = UIViewController()
            viewController.view = view
            return await run(
                Snapshotting<UIViewController, UIImage>.image(on: config, drawHierarchyInKeyWindow: true)
                    .snapshot(viewController)
            )
        }
        let expected = await image(of: UIView(frame: frame))
        for usesAutoLayout in [false, true] {
            let scrollView = UIScrollView(frame: frame)
            scrollView.contentInsetAdjustmentBehavior = .never
            scrollView.contentSize = CGSize(width: 100, height: 500)
            scrollView.translatesAutoresizingMaskIntoConstraints = !usesAutoLayout

            #expect(await Diffing<UIImage>.image.diffV2(expected, image(of: scrollView)) == nil)
        }
    }

    @Test func `view controller gets and loses its parent once`() async {
        let viewController = ColorViewController(.red)

        _ = await run(snapshot(of: viewController, size: CGSize(width: 100, height: 100)))

        #expect(viewController.hadParent == [true, false])
    }

    @Test func `mask animations follow the animation setting`() async throws {
        func coverage(_ animations: SnapshotTestingConfiguration.Animations) async throws -> Double {
            let image = await withSnapshotTesting(animations: animations) {
                // NB: Strategies read the configuration when the snapshot starts, so start it here.
                await run(snapshot(of: MaskedViewController(), size: CGSize(width: 100, height: 100), settlingDelay: 0.2))
            }
            return try Double(#require(centerPixel(of: image))[3]) / 255
        }

        #expect(try await coverage(.disabled) == 1)
        #expect(try await coverage(.enabled) < 0.9)
        #expect(try await abs(coverage(.frozen(at: 5)) - 0.5) < 0.02)
    }

    private func snapshot(
        of viewController: UIViewController,
        size: CGSize,
        settlingDelay: TimeInterval = 0
    ) -> Async<UIImage> {
        Snapshotting<UIViewController, UIImage>
            .image(drawHierarchyInKeyWindow: true, size: size, settlingDelay: settlingDelay)
            .snapshot(viewController)
    }

    private func isFilled(_ image: UIImage, with color: UIColor) -> Bool {
        let expected = UIGraphicsImageRenderer(size: image.size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: image.size))
        }
        let options = ImageSnapshotOptions(precision: 1, perceptualPrecision: 0.99)
        return Diffing<UIImage>.image(options: options).diffV2(expected, image) == nil
    }
}

private struct NumberTrait: UITraitDefinition {
    static let defaultValue = 0
}

private final class ColorViewController: UIViewController {
    private let color: UIColor
    private(set) var hadParent: [Bool] = []

    init(_ color: UIColor) {
        self.color = color
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = color
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        hadParent.append(parent != nil)
    }
}

/// Shows a red square through a mask that fades in over ten seconds.
private final class MaskedViewController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let square = CALayer()
        square.frame = view.bounds
        square.backgroundColor = UIColor.red.cgColor
        let mask = CALayer()
        mask.frame = view.bounds
        mask.backgroundColor = UIColor.black.cgColor
        square.mask = mask
        view.layer.addSublayer(square)
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 0
        animation.toValue = 1
        animation.duration = 10
        mask.add(animation, forKey: nil)
    }
}
