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
                Async { callback in
                    let expectation = XCTestExpectation(description: "Wait")
                    // NB: Use a run loop timer because the main queue does not drain while a synchronous
                    //     Swift Testing test waits for the snapshot.
                    let timer = Timer(timeInterval: duration, repeats: false) { _ in
                        expectation.fulfill()
                    }
                    RunLoop.main.add(timer, forMode: .common)
                    _ = XCTWaiter.wait(for: [expectation], timeout: duration + 1)
                    strategy.snapshot(value).run(callback)
                }
            }
        )
    }
}
