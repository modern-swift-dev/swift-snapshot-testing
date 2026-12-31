import SnapshotTesting
import SwiftUI
import Testing
import UIKit

// NB: Extend the serialized suite so these tests never share the key window with other tests.
extension KeyWindowSnapshotTests {
    @Test(arguments: [20, 60, 100, 200], [false, true])
    func `fixed layout gives the view its full size`(length: CGFloat, inKeyWindow: Bool) throws {
        let box = ProposedSizeBox()

        _ = try capture(SizeProbe(box: box), length: length, inKeyWindow: inKeyWindow)

        #expect(box.size == CGSize(width: length, height: length))
    }

    @Test(arguments: [false, true])
    func `fixed layout gives a navigation stack no safe area`(inKeyWindow: Bool) throws {
        let box = ProposedSizeBox()

        _ = try capture(
            NavigationStack {
                SizeProbe(box: box).toolbar(.hidden, for: .navigationBar)
            },
            length: 200,
            inKeyWindow: inKeyWindow
        )

        #expect(box.size == CGSize(width: 200, height: 200))
    }

    @Test(arguments: [false, true])
    func `small fixed layout shows a changed color`(inKeyWindow: Bool) throws {
        let red = try capture(Color.red, length: 20, inKeyWindow: inKeyWindow)
        let blue = try capture(Color.blue, length: 20, inKeyWindow: inKeyWindow)

        #expect(Diffing<UIImage>.image.diffV2(red, blue) != nil)
    }

    @Test(arguments: [false, true])
    func `fixed layout with the size of the rotated screen isn't rotated`(inKeyWindow: Bool) throws {
        let screen = UIScreen.main.bounds.size
        let size = CGSize(width: screen.height, height: screen.width)
        let box = ProposedSizeBox()

        let image = try capture(SizeProbe(box: box), size: size, inKeyWindow: inKeyWindow)

        #expect(image.size == size)
        #expect(box.size == size)
    }

    private func capture(_ view: some View, length: CGFloat, inKeyWindow: Bool) throws -> UIImage {
        try capture(view, size: CGSize(width: length, height: length), inKeyWindow: inKeyWindow)
    }

    private func capture(_ view: some View, size: CGSize, inKeyWindow: Bool) throws -> UIImage {
        let strategy = Snapshotting<AnyView, UIImage>.image(
            drawHierarchyInKeyWindow: inKeyWindow,
            layout: .fixed(width: size.width, height: size.height)
        )
        var image: UIImage?
        strategy.snapshot(AnyView(view)).run { image = $0 }
        return try #require(image)
    }
}

@MainActor private final class ProposedSizeBox {
    var size: CGSize?
}

/// Records the size it is laid out at.
private struct SizeProbe: View {
    let box: ProposedSizeBox

    var body: some View {
        GeometryReader { geometry in
            color(recording: geometry.size)
        }
    }

    private func color(recording size: CGSize) -> Color {
        box.size = size
        return .red
    }
}
