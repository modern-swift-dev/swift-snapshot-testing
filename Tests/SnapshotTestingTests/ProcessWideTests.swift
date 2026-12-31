#if canImport(Testing) && (os(macOS) || os(Linux))
    import Foundation
    import SnapshotTesting
    import Testing
    #if os(macOS)
        import AppKit
    #endif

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

        #if os(macOS)
            /// Once a process has fetched an event, later events stop its main run loop, and Swift Testing's
            /// process exits successfully without running the remaining tests.
            @Test func `synchronous assertion fetches no events`() throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }

                let run = try ChildTestRun(filter: "FixtureWithEvent", directory: directory)

                #expect(try directory.files() == ["fetched-events.txt": "0"], "\(run.output)")
            }
        #endif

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

    #if os(macOS)
        @Suite(.enabled(if: ChildTestRun.directory != nil)) @MainActor struct FixtureWithEvent {
            @Test func `takes a snapshot`() throws {
                let event = NSEvent.otherEvent(
                    with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                    context: nil, subtype: 0, data1: 0, data2: 0
                )
                var fetchedEvents = 0
                let monitor = NSEvent.addLocalMonitorForEvents(matching: .applicationDefined) { event in
                    fetchedEvents += 1
                    return event
                }
                defer { monitor.map(NSEvent.removeMonitor) }
                NSApplication.shared.postEvent(try #require(event), atStart: false)

                let strategy = Snapshotting<Void, String>(
                    pathExtension: "txt", diffing: .lines, asyncSnapshot: { _ in Async { _ in } }
                )
                let failure = verifySnapshot(of: (), as: strategy, options: .init(record: .never, timeout: 0.2))

                #expect(failure?.hasPrefix("Exceeded timeout") == true)
                // NB: The posted event itself can end this process, too, so don't rely on its exit status.
                let directory = URL(fileURLWithPath: try #require(ChildTestRun.directory))
                try "\(fetchedEvents)".write(
                    to: directory.appendingPathComponent("fetched-events.txt"), atomically: true, encoding: .utf8
                )
            }
        }
    #endif
#endif
