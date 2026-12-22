import Foundation
import XCTest

@MainActor public extension Snapshotting {
    /// Transforms an existing snapshot strategy into one that waits for some amount of time before
    /// taking the snapshot. This can be useful for waiting for animations to complete or for UIKit
    /// events to finish (_i.e._ waiting for a `UINavigationController` to push a child onto the
    /// stack).
    ///
    /// - Parameters:
    ///   - duration: The amount of time to wait before taking the snapshot.
    ///   - strategy: The snapshot to invoke after the specified amount of time has passed.
    static func wait(
        for duration: TimeInterval,
        on strategy: Self
    ) -> Self {
        Self(
            pathExtension: strategy.pathExtension,
            diffing: strategy.diffing,
            asyncSnapshot: { value in
                Async(start: { context, completion in
                    let expectation = XCTestExpectation(description: "Wait")
                    // NB: Use a timer on the current run loop, which `XCTWaiter` services. The main queue
                    //     does not drain while a synchronous Swift Testing test waits for the snapshot,
                    //     and on Linux such a test does not run on the main thread. Pass an explicit fire
                    //     date because `Timer(timeInterval:repeats:block:)` fires immediately on Linux.
                    let timer = Timer(
                        fire: Date(timeIntervalSinceNow: duration),
                        interval: 0,
                        repeats: false
                    ) { _ in
                        expectation.fulfill()
                    }
                    RunLoop.current.add(timer, forMode: .common)
                    _ = XCTWaiter.wait(for: [expectation], timeout: duration + 1)
                    strategy.snapshot(value).start(context, completion)
                })
            }
        )
    }
}
