#if canImport(SwiftUI) && canImport(Testing)
    import SnapshotTesting
    import SwiftUI
    import Testing

    #if os(macOS)
        import AppKit

    #else
        import UIKit

    #endif

    extension BaseSuite {
        @MainActor struct FixedLayoutTests {
            #if os(macOS)
                private typealias PlatformImage = NSImage
            #else
                private typealias PlatformImage = UIImage
            #endif

            @Test func `several root views share the requested size`() async {
                let image = await snapshot(TwoColors())

                #expect(image.size == CGSize(width: 100, height: 100))
            }

            @Test func `several root views are stacked vertically`() async {
                let roots = await snapshot(TwoColors())
                let stack = await snapshot(VStack { TwoColors() })

                #expect(Diffing<PlatformImage>.image.diffV2(roots, stack) == nil)
            }

            private func snapshot(_ view: some View) async -> PlatformImage {
                let strategy = Snapshotting<AnyView, PlatformImage>.image(layout: .fixed(width: 100, height: 100))
                return await withCheckedContinuation { continuation in
                    strategy.snapshot(AnyView(view)).run { continuation.resume(returning: $0) }
                }
            }
        }
    }

    private struct TwoColors: View {
        var body: some View {
            Color.red
            Color.blue
        }
    }
#endif
