#if canImport(SwiftUI)
    import Foundation
    import SnapshotPreviews
    import SnapshotTesting
    import SwiftUI
    import Testing

    /// Providers and previews that have nothing to snapshot must fail instead of looking tested.
    @MainActor struct PreviewContentTests {
        @Test func `an empty provider fails`() {
            expectFailure(containing: "Preview provider 'NoSnapshotsProvider' has no snapshots.") { options in
                assertSnapshots(of: NoSnapshotsProvider.self, assertionOptions: options)
            }
        }

        @Test func `a preview without content fails when it fits its content`() {
            expectFailure(containing: "Preview 'nothing' of provider 'NothingProvider' renders nothing.") { options in
                assertSnapshots(of: NothingProvider.self, assertionOptions: options)
            }
        }

        @Test func `a preview without content fails at a fixed size`() {
            expectFailure(containing: "Preview 'nothing' of provider 'FixedNothingProvider' renders nothing.") { options in
                assertSnapshots(of: FixedNothingProvider.self, assertionOptions: options)
            }
        }

        @Test func `a preview with an empty container fails at a fixed size`() {
            expectFailure(containing: "Preview 'empty stack' of provider 'EmptyStackProvider' renders nothing.") { options in
                assertSnapshots(of: EmptyStackProvider.self, assertionOptions: options)
            }
        }

        @Test func `a transparent preview has content`() {
            expectFailure(containing: "Record mode is on") { options in
                var options = options
                options.record = .all
                assertSnapshots(of: ClearProvider.self, assertionOptions: options)
            }
        }

        @Test func `a preview with a zero-size root fails when it fits its content`() {
            expectFailure(containing: "Preview 'empty stack' of provider 'FittedEmptyStackProvider' renders nothing.") { options in
                assertSnapshots(of: FittedEmptyStackProvider.self, assertionOptions: options)
            }
        }

        /// Each preview of the provider has a root without a size, but draws outside of it.
        @Test func `content drawn outside a zero-size root counts as content`() {
            expectFailure(containing: "Record mode is on", count: 4) { options in
                var options = options
                options.record = .all
                assertSnapshots(of: OverflowProvider.self, assertionOptions: options)
            }
        }

        #if os(iOS) || os(tvOS)
            @Test func `an empty provider fails on a device`() {
                expectFailure(containing: "Preview provider 'NoSnapshotsProvider' has no snapshots.") { options in
                    assertSnapshots(of: NoSnapshotsProvider.self, on: device, assertionOptions: options)
                }
            }

            @Test func `an empty provider fails in a configuration matrix`() {
                expectFailure(containing: "Preview provider 'NoSnapshotsProvider' has no snapshots.") { options in
                    assertSnapshots(
                        of: NoSnapshotsProvider.self,
                        configurations: [.init(name: "device", device: device)],
                        assertionOptions: options
                    )
                }
            }

            @Test func `a preview without content fails on a device`() {
                expectFailure(containing: "Preview 'nothing' of provider 'DeviceNothingProvider' renders nothing.") { options in
                    assertSnapshots(of: DeviceNothingProvider.self, on: device, assertionOptions: options)
                }
            }

            @Test func `a preview without content fails in a configuration matrix`() {
                expectFailure(containing: "Preview 'nothing' of provider 'DeviceNothingProvider' renders nothing.") { options in
                    assertSnapshots(
                        of: DeviceNothingProvider.self,
                        configurations: [.init(name: "device", device: device)],
                        assertionOptions: options
                    )
                }
            }

            @Test func `content that depends on the traits counts as content`() {
                expectFailure(containing: "Record mode is on") { options in
                    var options = options
                    options.record = .all
                    assertSnapshots(
                        of: DarkOnlyProvider.self,
                        traits: .init(userInterfaceStyle: .dark),
                        assertionOptions: options
                    )
                }
            }

            private var device: ViewImageConfig {
                .init(size: .init(width: 40, height: 40))
            }
        #endif

        /// Expects `count` failures, and no reference unless the failures report recordings.
        private func expectFailure(
            containing message: String,
            count: Int = 1,
            sourceLocation: SourceLocation = #_sourceLocation,
            _ assertion: (SnapshotAssertionOptions) -> Void
        ) {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: directory) }

            nonisolated(unsafe) var messages: [String] = []
            withKnownIssue(sourceLocation: sourceLocation) {
                assertion(.init(snapshotDirectory: directory.path))
            } matching: { issue in
                messages.append(issue.comments.map(\.rawValue).joined(separator: "\n"))
                return true
            }

            #expect(messages.count == count, "\(messages)", sourceLocation: sourceLocation)
            #expect(messages.allSatisfy { $0.contains(message) }, "\(messages)", sourceLocation: sourceLocation)
            let references = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            #expect(
                references.isEmpty == !message.hasPrefix("Record mode"),
                "\(references)",
                sourceLocation: sourceLocation
            )
        }
    }

    @MainActor private enum NoSnapshotsProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            [PreviewSnapshot]()
        }
    }

    @MainActor private enum NothingProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            PreviewSnapshot("nothing") { EmptyView() }
        }
    }

    @MainActor private enum FixedNothingProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            PreviewSnapshot("nothing", layout: .fixed(width: 20, height: 20)) { EmptyView() }
        }
    }

    @MainActor private enum EmptyStackProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            PreviewSnapshot("empty stack", layout: .fixed(width: 20, height: 20)) { VStack {} }
        }
    }

    @MainActor private enum FittedEmptyStackProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            PreviewSnapshot("empty stack") { VStack {} }
        }
    }

    @MainActor private enum OverflowProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            PreviewSnapshot("zero frame", layout: canvas) {
                Text("Badge").fixedSize().frame(width: 0, height: 0)
            }
            PreviewSnapshot("overlay on clear", layout: canvas) {
                Color.clear.frame(width: 0, height: 0).overlay(Text("Badge").fixedSize())
            }
            PreviewSnapshot("overlay on empty stack", layout: canvas) {
                VStack {}.overlay { Color.red.frame(width: 10, height: 10) }
            }
            // Fills the canvas, so the image has a single color.
            PreviewSnapshot("overlay filling the canvas", layout: canvas) {
                VStack {}.overlay { Color.red.frame(width: 40, height: 40) }
            }
        }

        private static var canvas: PreviewSnapshotLayout {
            .fixed(width: 40, height: 40)
        }
    }

    @MainActor private enum ClearProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            PreviewSnapshot("clear", layout: .fixed(width: 20, height: 20)) { Color.clear }
        }
    }

    #if os(iOS) || os(tvOS)
        @MainActor private enum DeviceNothingProvider: SnapshotProvider {
            static var snapshots: [PreviewSnapshot] {
                PreviewSnapshot("nothing", layout: .device) { EmptyView() }
            }
        }

        @MainActor private enum DarkOnlyProvider: SnapshotProvider {
            static var snapshots: [PreviewSnapshot] {
                PreviewSnapshot("dark only") { DarkOnlyView() }
            }
        }

        private struct DarkOnlyView: SwiftUI.View {
            @Environment(\.colorScheme) private var colorScheme

            var body: some SwiftUI.View {
                if colorScheme == .dark {
                    Color.red.frame(width: 10, height: 10)
                }
            }
        }
    #endif
#endif
