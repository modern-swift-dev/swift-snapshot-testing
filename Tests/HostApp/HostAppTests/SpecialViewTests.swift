import SceneKit
import SnapshotTesting
import SpriteKit
import Testing
import UIKit
import WebKit

// NB: Extend the serialized suite, so that no other test shows a window at the same time.
extension KeyWindowSnapshotTests {
    @Test(arguments: TranslucentView.allCases, [true, false])
    func `translucent view is drawn once`(kind: TranslucentView, wasOnScreen: Bool) async throws {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        container.backgroundColor = .white
        container.addSubview(kind.make(frame: container.bounds))
        if wasOnScreen {
            // NB: SceneKit only renders the background color once a view has been on screen for a while.
            try #require(keyWindow()).addSubview(container)
            try await Task.sleep(for: .milliseconds(300))
            container.removeFromSuperview()
        }

        for drawHierarchyInKeyWindow in [true, false] {
            let image = await run(
                Snapshotting<UIView, UIImage>.image(drawHierarchyInKeyWindow: drawHierarchyInKeyWindow).snapshot(container)
            )

            let pixel = try #require(centerPixel(of: image))
            // NB: Half transparent red on white.
            #expect(zip(pixel, [255, 128, 128, 255]).allSatisfy { abs(Int($0) - $1) <= 3 }, "\(pixel)")
        }
    }

    @Test(arguments: TranslucentView.allCases, [true, false])
    func `translucent view keeps its transparency`(kind: TranslucentView, drawHierarchyInKeyWindow: Bool) async throws {
        let view = kind.make(frame: CGRect(x: 0, y: 0, width: 40, height: 40))

        let image = await run(
            Snapshotting<UIView, UIImage>.image(drawHierarchyInKeyWindow: drawHierarchyInKeyWindow).snapshot(view)
        )

        let pixel = try #require(centerPixel(of: image))
        #expect(zip(pixel, [128, 0, 0, 128]).allSatisfy { abs(Int($0) - $1) <= 3 }, "\(pixel)")
    }
}

/// Views that show half transparent red.
enum TranslucentView: CaseIterable {
    case scene
    case sprite
    case web

    @MainActor func make(frame: CGRect) -> UIView {
        let color = UIColor.red.withAlphaComponent(0.5)
        switch self {
            case .scene:
                let view = SCNView(frame: frame)
                view.isOpaque = false
                view.backgroundColor = color
                view.scene = SCNScene()
                return view
            case .sprite:
                let view = SKView(frame: frame)
                view.allowsTransparency = true
                let scene = SKScene(size: frame.size)
                scene.backgroundColor = .clear
                let sprite = SKSpriteNode(color: color, size: frame.size)
                sprite.position = CGPoint(x: frame.midX, y: frame.midY)
                scene.addChild(sprite)
                view.presentScene(scene)
                return view
            case .web:
                let view = WKWebView(frame: frame)
                view.isOpaque = false
                view.backgroundColor = .clear
                view.loadHTMLString(
                    "<div style='position: fixed; inset: 0; background: rgb(255 0 0 / 0.5)'>", baseURL: nil
                )
                return view
        }
    }
}
