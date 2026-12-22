import Foundation

@MainActor public extension Snapshotting {
    /// Transforms an existing snapshot strategy into one that waits for some amount of time before
    /// taking the snapshot. This can be useful for waiting for animations to complete or for UIKit
    /// events to finish (_i.e._ waiting for a `UINavigationController` to push a child onto the
    /// stack).
    ///
    /// Synchronous assertions block the main thread while they wait. `assertSnapshotAsync` suspends
    /// instead, so tasks and other work on the main queue can run.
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
                    context.wait(for: duration) {
                        strategy.snapshot(value).start(context, completion)
                    }
                })
            }
        )
    }
}
