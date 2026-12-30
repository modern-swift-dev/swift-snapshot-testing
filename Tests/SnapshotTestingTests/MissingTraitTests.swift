#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing

    private let fix = "'.snapshots' trait"

    /// Unnamed snapshots in tests without the `.snapshots` trait, so outside of `BaseSuite`.
    @MainActor struct MissingTraitTests {
        @Test(arguments: ["first", "second"]) func `parameterized test without references`(argument: String) async throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }

            for record in [SnapshotTestingConfiguration.Record.all, .failed, .missing, .never] {
                let options = options(directory).recording(record)
                let failure = try #require(verifySnapshot(of: argument, as: .lines, options: options))
                let asyncFailure = try #require(await verifySnapshotAsync(of: argument, as: .lines, options: options))

                for failure in [failure, asyncFailure] {
                    #expect(failure.hasPrefix("No reference was found on disk"))
                    #expect(failure.contains("parameterized"))
                    #expect(failure.contains("'named:'"))
                    #expect(failure.contains(fix))
                }
            }
            #expect(try directory.files().isEmpty)

            _ = verifySnapshot(of: argument, as: .lines, named: argument, options: options(directory), testName: "t")
            #expect(try directory.files() == ["t.\(argument).txt": argument])
        }

        @Test(arguments: ["first", "second"]) func `parameterized test with references`(argument: String) throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            for number in 1 ... 2 {
                try directory.write("A", to: "\(argument).\(number).txt")
            }

            let equal = verifySnapshot(of: "A", as: .lines, options: options(directory), testName: argument)
            let different = verifySnapshot(of: "B", as: .lines, options: options(directory), testName: argument)

            #expect(equal == nil)
            #expect(different?.hasPrefix("Snapshot does not match reference.") == true)
            #expect(different?.contains(fix) == true)
        }

        @Test(arguments: ["only"]) func `parameterized test with test-name naming`(argument: String) throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            try directory.write("A", to: "t.txt")

            withSnapshotTesting(snapshotNaming: .testName) {
                #expect(verifySnapshot(of: "A", as: .lines, options: options(directory), testName: "t") == nil)
            }
        }

        /// The arguments of a serialized test run in their order, so their numbers are predictable.
        @MainActor struct SerializedArguments {
            private static let directory = Result { try TemporaryDirectory() }

            @Test(.serialized, arguments: 1 ... 3) func `parameterized test`(argument: Int) throws {
                let directory = try Self.directory.get()
                let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: directory.url.path)

                let failure = verifySnapshot(of: "\(argument)", as: .lines, options: options, testName: "t")

                #expect(failure?.contains("Automatically recorded snapshot") == true)
                if argument == 3 {
                    defer { directory.remove() }
                    #expect(try directory.files() == ["t.1.txt": "1", "t.2.txt": "2", "t.3.txt": "3"])
                }
            }
        }

        @Test func `several unnamed snapshots`() throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }

            _ = verifySnapshot(of: "A", as: .lines, options: options(directory), testName: "t")
            _ = verifySnapshot(of: "B", as: .lines, options: options(directory), testName: "t")

            #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B"])
        }

        @Test func `several strategies`() async throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            let uppercased = Snapshotting<String, String>.lines.pullback { (value: String) in value.uppercased() }

            await withKnownIssue {
                assertSnapshots(of: "a", as: [.lines, uppercased], options: options(directory), testName: "sync")
                await assertSnapshotsAsync(of: "a", as: [.lines, uppercased], options: options(directory), testName: "async")
            } matching: { issue in
                issue.description.contains("Automatically recorded snapshot")
            }

            #expect(
                try directory.files()
                    == ["sync.1.txt": "a", "sync.2.txt": "A", "async.1.txt": "a", "async.2.txt": "A"]
            )
        }

        @Test func `loop with references`() throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            try directory.write("1", to: "t.1.txt")
            try directory.write("2", to: "t.2.txt")

            for value in 1 ... 2 {
                #expect(verifySnapshot(of: "\(value)", as: .lines, options: options(directory), testName: "t") == nil)
            }
        }

        @Test(arguments: [SnapshotTestingConfiguration.Record.all, .failed, .missing, .never])
        func `loop without references`(record: SnapshotTestingConfiguration.Record) throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            try directory.write("1", to: "t.1.txt")
            let options = options(directory).recording(record)

            let failures = (1 ... 2).map { value in
                verifySnapshot(of: "\(value)", as: .lines, options: options, testName: "t")
            }

            #expect(try #require(failures[1]).contains(fix))
            #expect(try directory.files() == ["t.1.txt": "1"])
        }

        @Test func `helper that passes on its location`() throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }

            func verify(
                _ value: String,
                fileID: StaticString = #fileID,
                file: StaticString = #filePath,
                line: UInt = #line,
                column: UInt = #column
            ) -> String? {
                verifySnapshot(
                    of: value,
                    as: .lines,
                    options: options(directory),
                    fileID: fileID,
                    file: file,
                    testName: "t",
                    line: line,
                    column: column
                )
            }
            _ = verify("A")
            _ = verify("B")

            #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B"])
        }

        @Test func `helper that keeps its location`() throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }

            func verify(_ value: String) -> String? {
                verifySnapshot(of: value, as: .lines, options: options(directory), testName: "t")
            }
            _ = verify("A")
            let failure = verify("B")

            #expect(failure?.contains(fix) == true)
            #expect(failure?.contains("'line' and 'column'") == true)
        }

        private func options(_ directory: TemporaryDirectory) -> SnapshotAssertionOptions {
            SnapshotAssertionOptions(record: .missing, snapshotDirectory: directory.url.path)
        }

        /// Two serialized tests that take snapshots with a helper, which doesn't pass on their name.
        @Suite(.serialized) @MainActor struct SharedHelper {
            private static let directory = Result { try TemporaryDirectory() }
            private static var failures: [String?] = []

            @Test func first() throws {
                try helper("A")
            }

            @Test func second() throws {
                try helper("B")
            }

            private func helper(_ value: String) throws {
                let directory = try Self.directory.get()
                let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: directory.url.path)
                Self.failures.append(verifySnapshot(of: value, as: .lines, options: options, testName: "helper"))
                guard Self.failures.count == 2 else {
                    return
                }
                defer { directory.remove() }
                #expect(Self.failures.allSatisfy { $0?.contains("Automatically recorded snapshot") == true })
                #expect(try directory.files() == ["helper.1.txt": "A", "helper.2.txt": "B"])
            }
        }

        /// Two serialized suites in one file, each with a test of the same name.
        @Suite(.serialized) @MainActor struct SameTestName {
            private static let directories = Result { try (new: TemporaryDirectory(), recorded: TemporaryDirectory()) }
            private static var failures: [String?] = []

            @MainActor struct First {
                @Test func snapshot() throws {
                    try SameTestName.verify("A")
                }
            }

            @MainActor struct Second {
                @Test func snapshot() throws {
                    try SameTestName.verify("B")
                }
            }

            /// Runs in both tests, and checks the outcome in the one that comes last.
            private static func verify(_ value: String) throws {
                let (new, recorded) = try directories.get()
                if failures.isEmpty {
                    try recorded.write("A", to: "snapshot.1.txt")
                    try recorded.write("B", to: "snapshot.2.txt")
                }
                let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: recorded.url.path)
                #expect(verifySnapshot(of: value, as: .lines, options: options, testName: "snapshot()") == nil)
                failures.append(
                    verifySnapshot(
                        of: value, as: .lines, options: options.savingSnapshots(in: new.url.path), testName: "snapshot()"
                    )
                )
                guard failures.count == 2 else {
                    return
                }
                defer {
                    new.remove()
                    recorded.remove()
                }
                #expect(failures[0]?.contains("Automatically recorded snapshot") == true)
                #expect(failures[1]?.contains("Another test with the name 'snapshot'") == true)
                #expect(try new.files() == ["snapshot.1.txt": "A"])
            }
        }
    }

    #if os(macOS) || os(Linux)
        /// Repeats fixtures with and without the `.snapshots` trait, as `swift test --maximum-repetitions 3` does.
        @Suite(.enabled(if: ChildTestRun.isSupported)) struct RepeatedTestTests {
            @Test func `repeated test without references`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }

                let run = try ChildTestRun(
                    filter: "FixtureWithoutTrait", arguments: ["--repetitions", "3"], directory: directory
                )

                #expect(!run.succeeded)
                #expect(run.output.contains(fix), "\(run.output)")
                #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B"])
            }

            @Test func `repeated test with references`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "t.1.txt")
                try directory.write("B", to: "t.2.txt")

                let single = try ChildTestRun(filter: "FixtureWithoutTrait", directory: directory)
                let repeated = try ChildTestRun(
                    filter: "FixtureWithoutTrait", arguments: ["--repetitions", "3"], directory: directory
                )

                #expect(single.succeeded, "\(single.output)")
                #expect(!repeated.succeeded)
                #expect(repeated.output.contains(fix), "\(repeated.output)")
                #expect(!repeated.output.contains("Automatically recorded snapshot"), "\(repeated.output)")
                #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B"])
            }

            @Test func `repeated parameterized test`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                for argument in 1 ... 2 {
                    try directory.write("\(argument)", to: "t.\(argument).txt")
                }

                let run = try ChildTestRun(
                    filter: "FixtureWithSerializedArguments", arguments: ["--repetitions", "3"], directory: directory
                )

                #expect(!run.succeeded)
                #expect(run.output.contains(fix), "\(run.output)")
                #expect(try directory.files() == ["t.1.txt": "1", "t.2.txt": "2"])
            }

            @Test func `repeated tests with a shared name`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "t.1.txt")
                try directory.write("A", to: "t.2.txt")

                let run = try ChildTestRun(
                    filter: "FixtureWithSharedName", arguments: ["--repetitions", "3"], directory: directory
                )

                #expect(!run.succeeded)
                #expect(run.output.contains(fix), "\(run.output)")
                #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "A"])
            }

            @Test func `repeated test with trait`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "t.1.txt")
                try directory.write("B", to: "t.2.txt")

                let run = try ChildTestRun(
                    filter: "FixtureWithTrait", arguments: ["--repetitions", "3"], directory: directory
                )

                #expect(run.succeeded, "\(run.output)")
                #expect(run.output.contains("repetition 3"), "\(run.output)")
                #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B"])
            }
        }

        // NB: Filter fixtures by their type, because SwiftFormat rewrites the names of tests.

        @Suite(.enabled(if: ChildTestRun.directory != nil)) struct FixtureWithoutTrait {
            @Test func `takes two snapshots`() async {
                await takeTwoSnapshots()
            }
        }

        @Suite(.enabled(if: ChildTestRun.directory != nil), .snapshots) struct FixtureWithTrait {
            @Test func `takes two snapshots`() async {
                await takeTwoSnapshots()
            }
        }

        @Suite(.enabled(if: ChildTestRun.directory != nil)) struct FixtureWithSerializedArguments {
            @Test(.serialized, arguments: 1 ... 2) func `takes a snapshot`(argument: Int) async {
                let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: ChildTestRun.directory)
                await assertSnapshot(of: "\(argument)", as: .lines, options: options, testName: "t")
            }
        }

        @Suite(.enabled(if: ChildTestRun.directory != nil), .serialized) struct FixtureWithSharedName {
            @Test func `takes a snapshot`() async {
                await takeSnapshot()
            }

            @Test func `takes another snapshot`() async {
                await takeSnapshot()
            }

            @MainActor private func takeSnapshot() {
                let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: ChildTestRun.directory)
                assertSnapshot(of: "A", as: .lines, options: options, testName: "t")
            }
        }

        @MainActor private func takeTwoSnapshots() {
            let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: ChildTestRun.directory)
            assertSnapshot(of: "A", as: .lines, options: options, testName: "t")
            assertSnapshot(of: "B", as: .lines, options: options, testName: "t")
        }
    #endif
#endif
