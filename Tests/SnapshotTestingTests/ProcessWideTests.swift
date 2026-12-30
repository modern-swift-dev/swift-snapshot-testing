#if canImport(Testing) && (os(macOS) || os(Linux))
    import Foundation
    import SnapshotTesting
    import Testing

    /// Behavior that depends on the whole process, which the tests check in a child run.
    @Suite(.enabled(if: ChildTestRun.isSupported)) struct ProcessWideTests {
        @Test func `failure in a detached task`() throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }
            try directory.write("A", to: "t.a.txt")

            let run = try ChildTestRun(filter: "FixtureWithDetachedTask", directory: directory)

            #expect(!run.succeeded)
            #expect(run.output.contains("Snapshot \"a\" does not match reference."), "\(run.output)")
            #expect(run.output.contains("+B"), "\(run.output)")
            #expect(!run.output.contains("misused"), "\(run.output)")
        }

        @Test(arguments: ["nevr", "true"]) func `unknown record mode`(value: String) throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }

            let run = try record(value, in: directory)

            #expect(!run.succeeded)
            #expect(run.output.contains("SNAPSHOT_TESTING_RECORD"), "\(run.output)")
            #expect(run.output.contains("'\(value)'"), "\(run.output)")
            #expect(try directory.files().isEmpty)
        }

        @Test(arguments: ["never", "NEVER", "Never"]) func `never in any case`(value: String) throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }

            let run = try record(value, in: directory)

            #expect(run.output.contains("recording is disabled"), "\(run.output)")
            #expect(try directory.files().isEmpty)
        }

        @Test(arguments: ["ALL", "Failed", "missing", "", " "]) func `modes that record`(value: String) throws {
            let directory = try TemporaryDirectory()
            defer { directory.remove() }

            let run = try record(value, in: directory)

            #expect(run.output.contains("Automatically recorded snapshot"), "\(run.output)")
            #expect(try directory.files() == ["t.a.txt": "B"])
        }

        private func record(_ value: String, in directory: TemporaryDirectory) throws -> ChildTestRun {
            try ChildTestRun(
                filter: "FixtureWithoutRecordMode",
                environment: ["SNAPSHOT_TESTING_RECORD": value],
                directory: directory
            )
        }
    }

    @Suite(.enabled(if: ChildTestRun.directory != nil), .snapshots) struct FixtureWithDetachedTask {
        @Test func `takes a snapshot`() async {
            await Task.detached {
                await assertSnapshot(
                    of: "B",
                    as: .lines,
                    named: "a",
                    options: .init(record: .never, snapshotDirectory: ChildTestRun.directory),
                    testName: "t"
                )
            }.value
        }
    }

    @Suite(.enabled(if: ChildTestRun.directory != nil)) struct FixtureWithoutRecordMode {
        @Test func `takes a snapshot`() async {
            await assertSnapshot(
                of: "B", as: .lines, named: "a", options: .init(snapshotDirectory: ChildTestRun.directory), testName: "t"
            )
        }
    }
#endif
