@testable import SnapshotTesting
import XCTest

// SwiftPM's Linux XCTest discovery requires async wrappers for @MainActor test methods.
// swiftformat:disable redundantAsync

class WaitTests: BaseTestCase {
    func testWait() async {
        let value = LockIsolated("Hello")
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
            value.withLock { $0 = "Goodbye" }
        }

        let strategy = Snapshotting.lines.pullback { (_: Void) in
            value.withLock { $0 }
        }

        assertSnapshot(of: (), as: .wait(for: 1.5, on: strategy))
    }

    func testWaitInsideOfStrategyIsNotInterrupted() async {
        // NB: An interrupted `wait(for:timeout:)` fails the test.
        let strategy = Snapshotting<Void, String>(pathExtension: "txt", diffing: .lines, asyncSnapshot: { _ in
            Async { callback in
                Self.runLater(after: 0.01) {
                    let ready = self.expectation(description: "Ready")
                    Self.runLater(after: 0.5) { ready.fulfill() }
                    self.wait(for: [ready], timeout: 30)
                    callback("done")
                }
            }
        })

        let failure = verifySnapshot(of: (), as: strategy, named: "a", options: .init(record: .never))

        XCTAssertEqual(
            failure, "No reference was found on disk. New snapshot was not recorded because recording is disabled"
        )
    }

    private static func runLater(after delay: TimeInterval, _ work: @escaping @MainActor @Sendable () -> Void) {
        let timer = Timer(fire: Date(timeIntervalSinceNow: delay), interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated(work)
        }
        RunLoop.current.add(timer, forMode: .common)
    }
}
