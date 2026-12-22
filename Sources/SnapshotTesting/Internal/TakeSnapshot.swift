import Foundation
import XCTest

/// A reason a snapshot could not be taken, written for the person reading the test results.
struct SnapshotError: LocalizedError, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }

    var errorDescription: String? {
        description
    }
}

/// The error thrown when a snapshot is not taken in time.
@_spi(Internals) public struct SnapshotTimeoutError: LocalizedError {
    let timeout: TimeInterval

    public var errorDescription: String? {
        """
        Exceeded timeout of \(timeout) seconds waiting for snapshot.

        This can happen when an asynchronously rendered view (like a web view) has not loaded. \
        Ensure that every subview of the view hierarchy has loaded to avoid timeouts, or, if a \
        timeout is unavoidable, consider setting the "timeout" parameter of "assertSnapshot" to \
        a higher value.
        """
    }
}

/// Lets a snapshot that is not taken in time undo its changes to shared state, like the key window.
@MainActor final class SnapshotContext {
    private(set) var isCancelled = false
    private var cancellationHandlers: [@MainActor () -> Void] = []

    func onCancel(_ handler: @escaping @MainActor () -> Void) {
        cancellationHandlers.append(handler)
    }

    func cancel() {
        isCancelled = true
        cancellationHandlers.forEach { $0() }
        cancellationHandlers = []
    }
}

/// Takes a snapshot, blocking the current thread until it is taken.
@_spi(Internals) @MainActor public func takeSnapshot<Value, Format>(
    of value: Value,
    as snapshotting: Snapshotting<Value, Format>,
    timeout: TimeInterval
) throws -> Format {
    let context = SnapshotContext()
    let tookSnapshot = XCTestExpectation(description: "Took snapshot")
    var result: Result<Format, any Error>?
    snapshotting.snapshot(value).start(context) {
        result = $0
        tookSnapshot.fulfill()
    }
    // NB: Most strategies complete synchronously, so only wait when the snapshot is still pending.
    let waiterResult = result != nil ? .completed : XCTWaiter.wait(for: [tookSnapshot], timeout: timeout)
    guard let result else {
        context.cancel()
        throw waiterResult == .timedOut
            ? SnapshotTimeoutError(timeout: timeout)
            : SnapshotError("Couldn't snapshot value")
    }
    return try result.get()
}

/// Takes a snapshot, suspending until it is taken.
///
/// Snapshots are taken one at a time. Other tests run while this function is suspended, and
/// snapshots share state that must not change until they are taken, like the key window.
@_spi(Internals) @MainActor public func takeSnapshotAsync<Value, Format>(
    of value: () throws -> Value,
    as snapshotting: Snapshotting<Value, Format>,
    timeout: TimeInterval
) async throws -> Format {
    await SnapshotQueue.enter()
    defer { SnapshotQueue.leave() }
    let value = try value()
    let context = SnapshotContext()
    let pending = PendingSnapshot<Format>()
    let timeoutTask = Task { @MainActor in
        guard (try? await Task.sleep(for: .seconds(timeout))) != nil else {
            return
        }
        guard pending.result == nil else {
            return
        }
        context.cancel()
        pending.finish(.failure(SnapshotTimeoutError(timeout: timeout)))
    }
    defer { timeoutTask.cancel() }
    await withCheckedContinuation { continuation in
        pending.continuation = continuation
        snapshotting.snapshot(value).start(context) { pending.finish($0) }
    }
    guard let result = pending.result else {
        throw SnapshotError("Couldn't snapshot value")
    }
    return try result.get()
}

/// The asynchronous snapshots waiting for their turn, in order.
@MainActor private enum SnapshotQueue {
    private static var isBusy = false
    private static var waiting: [CheckedContinuation<Void, Never>] = []

    static func enter() async {
        guard isBusy else {
            isBusy = true
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    static func leave() {
        // NB: Stay busy when resuming a snapshot, so that no other snapshot takes its turn.
        if waiting.isEmpty {
            isBusy = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}

/// Holds the outcome of a snapshot and resumes its continuation once, on the first outcome.
@MainActor private final class PendingSnapshot<Format> {
    var continuation: CheckedContinuation<Void, Never>?
    private(set) var result: Result<Format, any Error>?

    func finish(_ result: Result<Format, any Error>) {
        guard self.result == nil else {
            return
        }
        self.result = result
        continuation?.resume()
    }
}
