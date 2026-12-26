import SnapshotTesting
import SwiftUI
import Testing
import UIKit

// NB: Extend the serialized suite so these tests never share the key window with other tests.
extension KeyWindowSnapshotTests {
    @Test func `disabled animations capture final SwiftUI state`() async {
        let final = await capture(Color.red)
        #expect(redness(of: final) > 150)

        for style in FadeInScreen.Style.allCases {
            let image = await capture(FadeInScreen(style: style), settlingDelay: 0.5)
            #expect(Diffing<UIImage>.image.diffV2(final, image) == nil, "\(style)")
        }
    }

    @Test func `enabled animations capture in flight SwiftUI state`() async {
        let final = await capture(Color.red)
        #expect(redness(of: final) > 150)

        for style in FadeInScreen.Style.allCases {
            let image = await withSnapshotTesting(animations: .enabled) {
                await capture(FadeInScreen(style: style), settlingDelay: 0.5)
            }
            #expect(Diffing<UIImage>.image.diffV2(final, image) != nil, "\(style)")
        }
    }

    @Test func `disabled animations capture final UIKit state`() async {
        let image = await capture(FadeInViewController(), settlingDelay: 0.5)

        #expect(redness(of: image) == 255)
    }

    @Test func `frozen animations capture UIKit state at time`() async {
        let image = await withSnapshotTesting(animations: .frozen(at: 1)) {
            await capture(FadeInViewController(), settlingDelay: 0.5)
        }

        #expect(abs(redness(of: image) - 128) <= 1)
    }

    @Test func `settling until stable captures final SwiftUI state`() async {
        let final = await capture(Color.red)
        #expect(redness(of: final) > 150)

        for style in FadeInScreen.Style.allCases {
            // NB: Use a long quiet period, because a busy machine can pause the animation for a while.
            let settling = SnapshotTestingConfiguration.Settling.untilStable(for: 1, timeout: 10)
            let image = await withSnapshotTesting(animations: .enabled, settling: settling) {
                await capture(FadeInScreen(style: style, duration: 0.5))
            }
            #expect(Diffing<UIImage>.image.diffV2(final, image) == nil, "\(style)")
        }
    }
}

/// Fades red in after it first renders, like a screen that animates in loaded content.
private struct FadeInScreen: View {
    enum Style: CaseIterable {
        case explicit
        case implicit
    }

    let style: Style
    var duration: TimeInterval = 2
    @State private var isVisible = false

    var body: some View {
        fade
            .task {
                try? await Task.sleep(for: .milliseconds(100))
                switch style {
                    case .explicit:
                        withAnimation(.linear(duration: duration)) { isVisible = true }
                    case .implicit:
                        isVisible = true
                }
            }
    }

    @ViewBuilder private var fade: some View {
        switch style {
            case .explicit:
                Color.red.opacity(isVisible ? 1 : 0)
            case .implicit:
                Color.red.opacity(isVisible ? 1 : 0).animation(.linear(duration: duration), value: isVisible)
        }
    }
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

@MainActor private func capture(
    _ view: some View,
    settlingDelay: TimeInterval = 0
) async -> UIImage {
    await run(
        Snapshotting<AnyView, UIImage>.image(
            drawHierarchyInKeyWindow: true,
            layout: .device(config: .iPhoneSe),
            settlingDelay: settlingDelay
        ),
        on: AnyView(view)
    )
}

@MainActor private func capture(
    _ viewController: UIViewController,
    settlingDelay: TimeInterval
) async -> UIImage {
    await run(
        Snapshotting<UIViewController, UIImage>.image(
            on: .iPhoneSe,
            drawHierarchyInKeyWindow: true,
            settlingDelay: settlingDelay
        ),
        on: viewController
    )
}

@MainActor private func run<Value>(_ strategy: Snapshotting<Value, UIImage>, on value: Value) async -> UIImage {
    // NB: Strategies read the configuration when the snapshot starts, so start it here.
    let snapshot = strategy.snapshot(value)
    return await withCheckedContinuation { continuation in
        snapshot.run { continuation.resume(returning: $0) }
    }
}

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
            in: CGRect(x: -cgImage.width / 2, y: -cgImage.height / 2, width: cgImage.width, height: cgImage.height)
        )
    }
    return Int(pixel[0]) - Int(pixel[1])
}
