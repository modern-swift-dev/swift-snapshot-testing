#if canImport(Testing)
    import Foundation
    @_spi(Internals) import SnapshotTesting
    import SnapshotTestingCustomDump
    import Testing

    #if canImport(AppKit)
        import AppKit
    #endif

    #if canImport(UIKit)
        import UIKit
    #endif

    #if os(watchOS)
        import SwiftUI
    #endif

    extension BaseSuite {
        @MainActor @Suite(.serialized, .snapshots(record: .missing)) struct SwiftTestingTests {
            @Test func snapshot() {
                assertSnapshot(of: ["Hello", "World"], as: .customDump, named: "snap")
                withKnownIssue {
                    assertSnapshot(of: ["Goodbye", "World"], as: .customDump, named: "snap")
                } matching: { issue in
                    issue.description.hasSuffix(
                        """
                        @@ −1,4 +1,4 @@
                         [
                        −  [0]: "Hello",
                        +  [0]: "Goodbye",
                           [1]: "World"
                         ]
                        """
                    )
                }
            }

            @Test func `async snapshot`() async {
                // NB: This strategy completes on the main queue, which a synchronous assertion blocks.
                let mainQueueLines = Snapshotting<String, String>(
                    pathExtension: "txt",
                    diffing: .lines,
                    asyncSnapshot: { value in
                        Async { callback in
                            DispatchQueue.main.async {
                                MainActor.assumeIsolated { callback(value) }
                            }
                        }
                    }
                )
                await assertSnapshotAsync(of: "Hello", as: mainQueueLines, named: "snap")
                await withKnownIssue {
                    await assertSnapshotAsync(of: "Goodbye", as: mainQueueLines, named: "snap")
                } matching: { issue in
                    issue.description.contains("+Goodbye")
                }
            }

            @Test func `wait in synchronous test`() {
                let strategy = Snapshotting<Void, String>.wait(
                    for: 0.1,
                    on: Snapshotting(pathExtension: "txt", diffing: .lines) { _ in "Hello" }
                )
                let start = Date()
                var snapshot: String?
                strategy.snapshot(()).run { snapshot = $0 }

                #expect(snapshot == "Hello")
                // NB: The wait times out after `duration + 1` seconds when its timer cannot fire.
                #expect(Date().timeIntervalSince(start) < 1)
            }

            @Test func `wait in async assertion lets main actor work run`() async {
                var value = "Loading"
                let strategy = Snapshotting<Void, String>.wait(
                    for: 0.3,
                    on: Snapshotting(pathExtension: "txt", diffing: .lines) { _ in value }
                )
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(20))
                    value = "Loaded"
                }

                // NB: Waiting on purpose doesn't count towards the timeout.
                let snapshot = try? await takeSnapshotAsync(of: { () }, as: strategy, timeout: 0.2)

                #expect(snapshot == "Loaded")
            }

            @Test func `async snapshots`() async throws {
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString, isDirectory: true)
                defer { try? FileManager.default.removeItem(at: directory) }
                let options = SnapshotAssertionOptions(record: .all, snapshotDirectory: directory.path)
                let uppercased = Snapshotting<String, String>.lines.pullback { (value: String) in value.uppercased() }

                await withKnownIssue {
                    await assertSnapshotsAsync(
                        of: "Hello", as: ["plain": .lines, "upper": uppercased], options: options, testName: "named"
                    )
                    await assertSnapshotsAsync(
                        of: "Hello", as: [.lines, uppercased], options: options, testName: "numbered"
                    )
                } matching: { issue in
                    issue.description.contains("Automatically recorded snapshot")
                }

                let contents = try ["named.plain", "named.upper", "numbered.1", "numbered.2"].map {
                    try String(contentsOf: directory.appendingPathComponent("\($0).txt"), encoding: .utf8)
                }
                #expect(contents == ["Hello", "HELLO", "Hello", "HELLO"])
            }

            @Test func `async snapshot timeout`() async {
                let neverCompletes = Snapshotting<String, String>(
                    pathExtension: "txt",
                    diffing: .lines,
                    asyncSnapshot: { _ in Async { _ in } }
                )
                let failure = await verifySnapshotAsync(
                    of: "",
                    as: neverCompletes,
                    options: .init(timeout: 0.1)
                )
                #expect(failure?.hasPrefix("Exceeded timeout of 0.1 seconds waiting for snapshot.") == true)
            }

            @Test func `async snapshots are taken one at a time`() async {
                var active = 0
                var maximumActive = 0
                let strategy = Snapshotting<Int, String>(
                    pathExtension: "txt",
                    diffing: .lines,
                    asyncSnapshot: { value in
                        Async { callback in
                            active += 1
                            maximumActive = max(maximumActive, active)
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(20))
                                active -= 1
                                callback("\(value)")
                            }
                        }
                    }
                )

                let snapshots = (1 ... 4).map { value in
                    Task { @MainActor in
                        await verifySnapshotAsync(
                            of: value, as: strategy, named: "\(value)", options: .init(record: .never)
                        )
                    }
                }
                for snapshot in snapshots {
                    #expect(await snapshot.value?.hasPrefix("No reference was found on disk.") == true)
                }

                #expect(maximumActive == 1)
            }

            #if canImport(UIKit) && !os(watchOS)
                @Test(
                    .enabled {
                        !ProcessInfo.processInfo.environment.keys.contains("GITHUB_WORKFLOW")
                    }
                ) func `UIImage snapshot`() {
                    let redPixel = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { context in
                        UIColor.red.setFill()
                        context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
                    }
                    let bluePixel = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { context in
                        UIColor.blue.setFill()
                        context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
                    }
                    assertSnapshot(of: redPixel, as: .image, named: "\(platform)-pixel")
                    withKnownIssue {
                        assertSnapshot(of: bluePixel, as: .image, named: "\(platform)-pixel")
                    } matching: { issue in
                        issue.description.hasSuffix(
                            "Newly-taken snapshot does not match reference."
                        )
                    }
                }
            #endif

            #if os(watchOS)
                @Test func `watchOS image strategies`() async throws {
                    let red = try watchImage(red: 1, blue: 0)
                    let blue = try watchImage(red: 0, blue: 1)

                    #expect(Diffing<UIImage>.image.diffV2(red, red) == nil)
                    #expect(
                        Diffing<UIImage>.image.diffV2(red, blue)?.0
                            == "Newly-taken snapshot does not match reference."
                    )
                    #expect(Diffing<UIImage>.image(options: .init(precision: 0.5)).diffV2(red, blue) == nil)
                    #expect(Diffing<UIImage>.image(options: .init(precision: 0.51)).diffV2(red, blue) != nil)
                    #expect(!Diffing<UIImage>.image.toData(UIImage()).isEmpty)

                    let strategy: Snapshotting<Text, UIImage> = .image(
                        options: .init(precision: 0.99),
                        layout: .fixed(width: 10, height: 10)
                    )
                    await confirmation { confirmation in
                        strategy.snapshot(Text("Watch")).run { image in
                            #expect(image.size == CGSize(width: 10, height: 10))
                            confirmation()
                        }
                    }
                }

                private func watchImage(red: CGFloat, blue: CGFloat) throws -> UIImage {
                    let colorSpace = CGColorSpaceCreateDeviceRGB()
                    let context = try #require(
                        CGContext(
                            data: nil,
                            width: 1,
                            height: 1,
                            bitsPerComponent: 8,
                            bytesPerRow: 4,
                            space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                        )
                    )
                    context.setFillColor(
                        try #require(CGColor(colorSpace: colorSpace, components: [red, 0, blue, 1]))
                    )
                    context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
                    return UIImage(cgImage: try #require(context.makeImage()))
                }
            #endif

            #if canImport(AppKit)
                @Test(
                    .enabled {
                        !ProcessInfo.processInfo.environment.keys.contains("GITHUB_WORKFLOW")
                    }
                ) func `NSImage snapshot`() {
                    let redPixel = NSImage(size: NSSize(width: 1, height: 1), flipped: false) { rect in
                        NSColor.red.setFill()
                        rect.fill()
                        return true
                    }
                    let bluePixel = NSImage(size: NSSize(width: 1, height: 1), flipped: false) { rect in
                        NSColor.blue.setFill()
                        rect.fill()
                        return true
                    }
                    assertSnapshot(of: redPixel, as: .image, named: "\(platform)-pixel")
                    withKnownIssue {
                        assertSnapshot(of: bluePixel, as: .image, named: "\(platform)-pixel")
                    } matching: { issue in
                        issue.description.hasSuffix(
                            "Newly-taken snapshot does not match reference."
                        )
                    }
                }
            #endif

        }
    }
#endif
