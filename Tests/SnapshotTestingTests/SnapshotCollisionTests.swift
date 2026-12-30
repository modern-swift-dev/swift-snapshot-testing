#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing

    extension BaseSuite {
        /// Different snapshots whose names lead to the same reference file.
        @MainActor struct SnapshotCollisionTests {
            @Test(
                arguments: [
                    ("-1", "1", "t.1.txt"),
                    ("x < 1", "x > 1", "t.x-1.txt"),
                    ("1.5", "1-5", "t.1-5.txt"),
                    ("😀", "🎉", "t..txt")
                ]
            ) func `names that differ only in punctuation`(first: String, second: String, file: String) async throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                let options = SnapshotAssertionOptions(record: .all, snapshotDirectory: directory.url.path)

                _ = verifySnapshot(of: "A", as: .lines, named: first, options: options, testName: "t")
                let failure = try #require(
                    verifySnapshot(of: "B", as: .lines, named: second, options: options, testName: "t")
                )
                let asyncFailure = await verifySnapshotAsync(
                    of: "B", as: .lines, named: second, options: options, testName: "t"
                )

                #expect(failure.hasPrefix("Two different snapshots use the same reference:"))
                #expect(failure.contains(file))
                #expect(failure.contains("\"\(first)\""))
                #expect(failure.contains("\"\(second)\""))
                #expect(asyncFailure == failure)
                #expect(try directory.files() == [file: "A"])
            }

            @Test func `names that differ only in case`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                let ignoresCase = try directory.ignoresCase()
                let options = SnapshotAssertionOptions(record: .never, snapshotDirectory: directory.url.path)
                try directory.write("A", to: "t.Light.txt")
                if !ignoresCase {
                    try directory.write("A", to: "t.light.txt")
                }

                #expect(verifySnapshot(of: "A", as: .lines, named: "Light", options: options, testName: "t") == nil)
                let failure = verifySnapshot(of: "A", as: .lines, named: "light", options: options, testName: "t")

                if ignoresCase {
                    #expect(failure?.contains("\"Light\"") == true)
                    #expect(failure?.contains("\"light\"") == true)
                } else {
                    #expect(failure == nil)
                }
            }

            @Test func `unnamed snapshot and a snapshot with its number as name`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "t.1.txt")
                let options = SnapshotAssertionOptions(record: .never, snapshotDirectory: directory.url.path)

                #expect(verifySnapshot(of: "A", as: .lines, options: options, testName: "t") == nil)
                let failure = try #require(
                    verifySnapshot(of: "A", as: .lines, named: "1", options: options, testName: "t")
                )

                #expect(failure.contains("unnamed snapshot 1"))
                #expect(failure.contains("snapshot \"1\""))
            }

            @Test func `test names that differ only in punctuation`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "a-b.1.txt")
                try directory.write("A", to: "a-b.light.txt")
                let options = SnapshotAssertionOptions(record: .never, snapshotDirectory: directory.url.path)

                for name in [nil, "light"] {
                    #expect(
                        verifySnapshot(of: "A", as: .lines, named: name, options: options, testName: "`a < b`()") == nil
                    )
                }
                let failure = try #require(
                    verifySnapshot(of: "A", as: .lines, named: "light", options: options, testName: "`a > b`()")
                )

                #expect(failure.contains("\"a < b\""))
                #expect(failure.contains("\"a > b\""))
            }

            @Test func `repeated snapshots share their reference`() async throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "t.light.txt")
                let options = SnapshotAssertionOptions(record: .never, snapshotDirectory: directory.url.path)

                for _ in 1 ... 2 {
                    #expect(verifySnapshot(of: "A", as: .lines, named: "light", options: options, testName: "t") == nil)
                    #expect(
                        await verifySnapshotAsync(of: "A", as: .lines, named: "light", options: options, testName: "t") == nil
                    )
                }
            }

            @Test func `directories reached through a symbolic link are the same`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                let real = directory.url.appendingPathComponent("real")
                let link = directory.url.appendingPathComponent("link")
                try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
                try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

                _ = verifySnapshot(
                    of: "A", as: .lines, named: "a b", options: .init(snapshotDirectory: real.path + "/new"), testName: "t"
                )
                let failure = verifySnapshot(
                    of: "B", as: .lines, named: "a-b", options: .init(snapshotDirectory: link.path + "/new"), testName: "t"
                )

                #expect(failure?.hasPrefix("Two different snapshots use the same reference:") == true)
            }

            @Test(
                arguments: [("testShared", "testShared()"), ("a b", "`a b`()"), ("`a b`", "`a b`()")]
            ) func `ways to write one test name`(first: String, second: String) throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: directory.url.path)

                _ = verifySnapshot(of: "A", as: .lines, named: "light", options: options, testName: first)
                let failure = verifySnapshot(of: "A", as: .lines, named: "light", options: options, testName: second)

                #expect(failure == nil)
            }

            /// Two suites in one file, each with a test of the same name.
            @Suite(.serialized) @MainActor struct SameTestName {
                @MainActor struct First {
                    @Test func snapshot() throws {
                        try SameTestName.verify()
                    }
                }

                @MainActor struct Second {
                    @Test func snapshot() throws {
                        try SameTestName.verify()
                    }
                }

                private static let directory = Result { try TemporaryDirectory() }
                private static var isSecondTest = false

                /// Runs in both tests, and checks the outcome in the one that comes last.
                private static func verify() throws {
                    let directory = try directory.get()
                    let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: directory.url.path)
                    guard isSecondTest else {
                        isSecondTest = true
                        for _ in 1 ... 2 {
                            _ = verifySnapshot(of: "A", as: .lines, options: options, testName: "snapshot()")
                        }
                        return
                    }
                    defer { directory.remove() }

                    let equal = verifySnapshot(of: "A", as: .lines, options: options, testName: "snapshot()")
                    let different = verifySnapshot(of: "B", as: .lines, options: options, testName: "snapshot()")

                    #expect(equal == nil)
                    #expect(different?.hasPrefix("Snapshot does not match reference.") == true)
                    #expect(different?.contains("/First/snapshot()' uses the same reference") == true)
                }
            }
        }
    }
#endif
