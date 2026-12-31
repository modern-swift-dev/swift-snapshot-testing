import MetalKit
import SnapshotTesting
import Testing
import UIKit

// NB: Extend the serialized suite, so that no other test shows a window at the same time.
extension KeyWindowSnapshotTests {
    @Test func `key window snapshot includes a metal view`() async throws {
        let view = MTKView(frame: CGRect(x: 0, y: 0, width: 20, height: 20), device: MTLCreateSystemDefaultDevice())
        view.clearColor = MTLClearColor(red: 1, green: 0, blue: 0, alpha: 1)
        let renderer = try #require(ClearingRenderer(device: view.device))
        view.delegate = renderer

        // NB: A Metal view is blank until it has drawn a frame.
        let strategy = Snapshotting<UIView, UIImage>.image(drawHierarchyInKeyWindow: true, prepare: view.draw)
        let image = await run(strategy.snapshot(view))

        let expected = UIGraphicsImageRenderer(size: image.size).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(origin: .zero, size: image.size))
        }
        let options = ImageSnapshotOptions(precision: 1, perceptualPrecision: 0.97)
        #expect(Diffing<UIImage>.image(options: options).diffV2(expected, image)?.0 == nil)
    }
}

/// Fills a view with its clear color.
private final class ClearingRenderer: NSObject, MTKViewDelegate {
    private let queue: any MTLCommandQueue

    init?(device: any MTLDevice?) {
        guard let queue = device?.makeCommandQueue() else {
            return nil
        }
        self.queue = queue
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let descriptor = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer() else {
            return
        }
        buffer.makeRenderCommandEncoder(descriptor: descriptor)?.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}
