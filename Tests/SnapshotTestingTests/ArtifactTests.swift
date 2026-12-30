#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing

    #if canImport(AppKit)
        import AppKit
    #elseif canImport(UIKit)
        import UIKit
    #endif

    extension BaseSuite {
        /// Where a failing assertion saves its snapshot, and what it reports.
        @MainActor struct ArtifactTests {
            private let directory: TemporaryDirectory

            /// Puts only the path of the failed snapshot in the message.
            private let pathOnly = SnapshotTestingConfiguration.DiffTool { _, failed in "failed: \(failed)" }

            init() throws {
                directory = try TemporaryDirectory()
            }

            @Test(arguments: [SnapshotTestingConfiguration.Record.never, .missing])
            func `artifacts directory that holds the references`(record: SnapshotTestingConfiguration.Record) throws {
                defer { directory.remove() }
                let references = try subdirectory("ArtifactTests")
                try Data("A".utf8).write(to: references.appendingPathComponent("t.a.txt"))
                let options = SnapshotAssertionOptions(
                    record: record, snapshotDirectory: references.path, artifactsDirectory: directory.url.path
                )

                for _ in 1 ... 2 {
                    let failure = verifySnapshot(of: "B", as: .lines, named: "a", options: options, testName: "t")
                    #expect(failure?.contains("+B") == true)
                }

                #expect(try contents(of: references.appendingPathComponent("t.a.txt")) == "A")
            }

            @Test func `artifact in the place of another reference`() throws {
                defer { directory.remove() }
                let references = try subdirectory("references")
                try Data("A".utf8).write(to: references.appendingPathComponent("t.a.txt"))
                let options = SnapshotAssertionOptions(
                    record: .never,
                    diffTool: pathOnly,
                    snapshotDirectory: references.path,
                    artifactsDirectory: directory.url.path
                )
                let first = verifySnapshot(of: "B", as: .lines, named: "a", options: options, testName: "t")
                let artifact = try artifact(in: first)
                #expect(try contents(of: artifact) == "B")

                _ = verifySnapshot(
                    of: "C",
                    as: .lines,
                    named: "a",
                    options: .init(record: .all, snapshotDirectory: artifact.deletingLastPathComponent().path),
                    testName: "t"
                )
                let second = verifySnapshot(of: "B", as: .lines, named: "a", options: options, testName: "t")

                #expect(second?.contains("+B") == true)
                #expect(second?.contains("could not be saved") == true)
                #expect(try contents(of: artifact) == "C")
            }

            @Test func `files with the same name`() throws {
                defer { directory.remove() }
                let artifacts = try subdirectory("artifacts")
                let one = try subdirectory("one")
                let two = try subdirectory("two")
                for references in [one, two] {
                    try Data("A".utf8).write(to: references.appendingPathComponent("t.a.txt"))
                }
                func options(_ references: URL) -> SnapshotAssertionOptions {
                    SnapshotAssertionOptions(
                        record: .never,
                        diffTool: pathOnly,
                        snapshotDirectory: references.path,
                        artifactsDirectory: artifacts.path
                    )
                }

                let first = verifySnapshot(
                    of: "1", as: .lines, named: "a", options: options(one), file: "/one/FeatureTests.swift", testName: "t"
                )
                let second = verifySnapshot(
                    of: "2", as: .lines, named: "a", options: options(two), file: "/two/FeatureTests.swift", testName: "t"
                )

                #expect(try contents(of: artifact(in: first)) == "1")
                #expect(try contents(of: artifact(in: second)) == "2")
                #expect(try artifact(in: first).path.contains("FeatureTests"))
            }

            @Test func `artifacts directory that cannot be written`() throws {
                defer { directory.remove() }
                try directory.write("A", to: "t.a.txt")
                try directory.write("", to: "file")
                let options = SnapshotAssertionOptions(
                    record: .never,
                    snapshotDirectory: directory.url.path,
                    artifactsDirectory: directory.url.appendingPathComponent("file").path
                )

                let mismatch = try #require(
                    verifySnapshot(of: "B", as: .lines, named: "a", options: options, testName: "t")
                )
                let missing = try #require(
                    verifySnapshot(of: "B", as: .lines, named: "b", options: options, testName: "t")
                )

                #expect(mismatch.hasPrefix("Snapshot \"a\" does not match reference."))
                #expect(mismatch.contains("+B"))
                #expect(mismatch.contains("could not be saved"))
                #expect(missing.hasPrefix("No reference was found on disk."))
                #expect(missing.contains("could not be saved"))
                #expect(try directory.files() == ["t.a.txt": "A", "file": ""])
            }

            @Test func `never mode creates no directory`() async throws {
                defer { directory.remove() }
                let references = directory.url.appendingPathComponent("references/nested")
                let options = SnapshotAssertionOptions(record: .never, snapshotDirectory: references.path)

                let failure = verifySnapshot(of: "A", as: .lines, options: options, testName: "t")
                let asyncFailure = await verifySnapshotAsync(of: "A", as: .lines, options: options, testName: "t")

                #expect(failure?.hasPrefix("No reference was found on disk.") == true)
                #expect(asyncFailure?.hasPrefix("No reference was found on disk.") == true)
                #expect(try FileManager.default.contentsOfDirectory(atPath: directory.url.path).isEmpty)
            }

            @Test func `reference that cannot be read or replaced`() throws {
                defer { directory.remove() }
                _ = try subdirectory("references/t.a.txt/child")
                let options = SnapshotAssertionOptions(
                    record: .failed,
                    diffTool: pathOnly,
                    snapshotDirectory: directory.url.appendingPathComponent("references").path
                )

                let failure = verifySnapshot(of: "B", as: .lines, named: "a", options: options, testName: "t")

                #expect(failure?.contains("could not be read") == true)
                #expect(failure?.contains("could not be recorded") == true)
                #expect(failure?.contains("automatically recorded") == false)
                let artifact = try artifact(in: failure)
                #expect(try contents(of: artifact) == "B")
                try FileManager.default.removeItem(at: artifact)
            }

            #if canImport(AppKit) || (canImport(UIKit) && !os(watchOS))
                @Test func `reference that is not an image`() throws {
                    defer { directory.remove() }
                    let pointer = "version https://git-lfs.github.com/spec/v1"
                    try directory.write(pointer, to: "t.a.png")
                    let artifacts = try subdirectory("artifacts")
                    func verify(_ record: SnapshotTestingConfiguration.Record, artifacts: URL? = nil) -> String? {
                        verifySnapshot(
                            of: image(),
                            as: .image,
                            named: "a",
                            options: .init(
                                record: record,
                                diffTool: pathOnly,
                                snapshotDirectory: directory.url.path,
                                artifactsDirectory: artifacts?.path
                            ),
                            testName: "t"
                        )
                    }

                    for record in [SnapshotTestingConfiguration.Record.never, .failed] {
                        let failure = verify(record, artifacts: artifacts)
                        #expect(failure?.hasPrefix("Failed to serialize") == true)
                        #expect(try !Data(contentsOf: artifact(in: failure)).isEmpty)
                        #expect(try contents(of: directory.url.appendingPathComponent("t.a.png")) == pointer)
                    }

                    #expect(verify(.failed)?.contains("A new snapshot was automatically recorded.") == true)
                    #expect(verify(.never) == nil)
                }
            #endif

            private func subdirectory(_ name: String) throws -> URL {
                let url = directory.url.appendingPathComponent(name)
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                return url
            }

            private func contents(of url: URL) throws -> String {
                try String(contentsOf: url, encoding: .utf8)
            }

            /// The path that ``pathOnly`` put in the message.
            private func artifact(in failure: String?) throws -> URL {
                let line = try #require(failure?.split(separator: "\n").first { $0.hasPrefix("failed: ") })
                return URL(fileURLWithPath: String(line.dropFirst("failed: ".count)))
            }

            #if canImport(AppKit)
                private func image() -> NSImage {
                    NSImage(size: NSSize(width: 2, height: 2), flipped: false) { rect in
                        NSColor.red.setFill()
                        rect.fill()
                        return true
                    }
                }

            #elseif canImport(UIKit) && !os(watchOS)
                private func image() -> UIImage {
                    UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
                        UIColor.red.setFill()
                        context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
                    }
                }
            #endif
        }
    }
#endif
