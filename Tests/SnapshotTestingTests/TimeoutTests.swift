#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing
    import XCTest

    extension BaseSuite {
        /// Timeouts and waits while the main actor is busy.
        ///
        /// The tests block the main actor for much longer than their timeouts, so their outcome doesn't
        /// depend on the speed of the machine.
        @MainActor struct TimeoutTests {
            @Test func `asynchronous timeout ignores a busy main actor`() async {
                let strategy = strategy { callback in
                    Task { @MainActor in
                        for _ in 1 ... 3 {
                            await Task.yield()
                            block(for: 0.6)
                        }
                        callback("done")
                    }
                }

                let failure = await verifySnapshotAsync(of: (), as: strategy, named: "a", options: options(timeout: 0.5))

                #expect(failure == missing)
            }

            @Test func `synchronous timeout ignores a busy main actor`() {
                let strategy = strategy { callback in
                    runLater {
                        block(for: 0.6)
                        runLater {
                            block(for: 0.6)
                            runLater { callback("done") }
                        }
                    }
                }

                let failure = verifySnapshot(of: (), as: strategy, named: "a", options: options(timeout: 0.5))

                #expect(failure == missing)
            }

            @Test func `timeout message mentions a busy main actor`() async {
                let strategy = strategy { _ in
                    Task { @MainActor in block(for: 1) }
                }

                let failure = await verifySnapshotAsync(of: (), as: strategy, named: "a", options: options(timeout: 0.2))

                #expect(failure?.hasPrefix("Exceeded timeout of 0.2 seconds") == true)
                #expect(failure?.contains("kept the main actor busy") == true)
            }

            @Test func `timeout message mentions no busy time that rounds to zero`() {
                let failure = verifySnapshot(of: (), as: strategy { _ in }, named: "a", options: options(timeout: 0))

                #expect(failure?.hasPrefix("Exceeded timeout of 0.0 seconds") == true)
                #expect(failure?.contains("another 0.0 seconds") == false)
            }

            @Test func `synchronous timeout message mentions the blocked main actor`() {
                let strategy = strategy { callback in
                    Task { @MainActor in callback("never runs in time") }
                }

                let failure = verifySnapshot(of: (), as: strategy, named: "a", options: options(timeout: 0.1))

                #expect(failure?.hasPrefix("Exceeded timeout of 0.1 seconds") == true)
                #expect(failure?.contains("'assertSnapshotAsync'") == true)
            }

            @Test func `synchronous wait behind an asynchronous step is not cut short`() throws {
                let clock = ContinuousClock()
                var start: ContinuousClock.Instant?
                var end: ContinuousClock.Instant?
                let waiting = Snapshotting<Void, String>.wait(
                    for: 0.6,
                    on: Snapshotting(pathExtension: "txt", diffing: .lines) { _ in
                        end = clock.now
                        return "done"
                    }
                )
                let strategy = waiting.asyncPullback { (_: Void) in
                    Async { callback in
                        runLater {
                            start = clock.now
                            callback(())
                        }
                    }
                }

                let failure = verifySnapshot(of: (), as: strategy, named: "a", options: options(timeout: 0.1))

                #expect(failure == missing)
                #expect(try #require(end) - #require(start) >= .seconds(0.6))
            }

            @Test func `synchronous wait ignores a busy main actor`() {
                let progress = Progress()
                let strategy = progress.waitingStrategy {
                    runLater {
                        block(for: 1)
                        runLater { runLater { runLater { progress.isFinished = true } } }
                    }
                }

                let failure = verify(strategy, timeout: 5)

                #expect(failure == missing)
                #expect(progress.wasFinishedInSnapshot == true)
            }

            @Test func `asynchronous wait ignores a busy main actor`() async {
                let progress = Progress()
                let strategy = progress.waitingStrategy {
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(10))
                        block(for: 1)
                        for _ in 1 ... 3 {
                            try? await Task.sleep(for: .milliseconds(10))
                        }
                        progress.isFinished = true
                    }
                }

                let failure = await verifySnapshotAsync(of: (), as: strategy, named: "a", options: options(timeout: 5))

                #expect(failure == missing)
                #expect(progress.wasFinishedInSnapshot == true)
            }

            /// Work that a strategy waits for with a duration much longer than the work, but shorter than
            /// the time in which the main actor is blocked.
            @MainActor private final class Progress {
                var isFinished = false
                private(set) var wasFinishedInSnapshot: Bool?

                func waitingStrategy(
                    startingWork start: @escaping @MainActor @Sendable () -> Void
                ) -> Snapshotting<Void, String> {
                    Snapshotting<Void, String>.wait(
                        for: 0.8,
                        on: Snapshotting(pathExtension: "txt", diffing: .lines) { _ in
                            self.wasFinishedInSnapshot = self.isFinished
                            return "done"
                        }
                    )
                    .asyncPullback { (_: Void) in
                        Async { callback in
                            start()
                            callback(())
                        }
                    }
                }
            }

            // NB: On macOS, any `XCTWaiter` can end the process of Swift Testing early. `WaitTests` tests it there.
            #if !os(macOS)
                @Test(arguments: [0.1, 5]) func `waiter of a strategy is not interrupted`(timeout: TimeInterval) {
                    var result: XCTWaiter.Result?
                    let strategy = strategy { callback in
                        runLater {
                            let ready = XCTestExpectation(description: "Ready")
                            runLater(after: 0.5) { ready.fulfill() }
                            result = XCTWaiter.wait(for: [ready], timeout: 30)
                            callback("done")
                        }
                    }

                    let failure = verify(strategy, timeout: timeout)

                    #expect(failure == missing)
                    #expect(result == .completed)
                }
            #endif

            @Test(arguments: [TimeInterval.infinity, .greatestFiniteMagnitude, 1e12])
            func `very large timeout`(timeout: TimeInterval) async {
                let strategy = strategy { callback in
                    runLater { callback("done") }
                }
                let asyncStrategy = self.strategy { callback in
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(20))
                        callback("done")
                    }
                }

                let failure = verify(strategy, timeout: timeout)
                let asyncFailure = await verifySnapshotAsync(
                    of: (), as: asyncStrategy, named: "a", options: options(timeout: timeout)
                )

                #expect(failure == missing)
                #expect(asyncFailure == missing)
            }

            // MARK: Helpers

            /// The failure of a snapshot that was taken, because the tests have no references.
            private let missing = """
            No reference was found on disk. New snapshot was not recorded because recording is disabled
            """

            private func options(timeout: TimeInterval) -> SnapshotAssertionOptions {
                SnapshotAssertionOptions(record: .never, timeout: timeout)
            }

            private func verify(_ strategy: Snapshotting<Void, String>, timeout: TimeInterval) -> String? {
                verifySnapshot(of: (), as: strategy, named: "a", options: options(timeout: timeout))
            }

            private func strategy(
                _ run: @escaping @MainActor @Sendable (@escaping @MainActor @Sendable (String) -> Void) -> Void
            ) -> Snapshotting<Void, String> {
                Snapshotting(pathExtension: "txt", diffing: .lines, asyncSnapshot: { _ in Async(run: run) })
            }
        }
    }

    /// Runs work on the current run loop, which a synchronous assertion services while it waits.
    @MainActor private func runLater(after delay: TimeInterval = 0.01, _ work: @escaping @MainActor @Sendable () -> Void) {
        let timer = Timer(fire: Date(timeIntervalSinceNow: delay), interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated(work)
        }
        RunLoop.current.add(timer, forMode: .common)
    }

    @MainActor private func block(for duration: TimeInterval) {
        Thread.sleep(forTimeInterval: duration)
    }
#endif
