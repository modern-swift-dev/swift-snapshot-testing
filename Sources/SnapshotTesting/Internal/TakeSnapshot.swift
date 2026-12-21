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

/// Takes a snapshot, blocking the current thread until it is taken.
@_spi(Internals) @MainActor public func takeSnapshot<Value, Format>(
    of value: Value,
    as snapshotting: Snapshotting<Value, Format>,
    timeout: TimeInterval
) throws -> Format {
    let tookSnapshot = XCTestExpectation(description: "Took snapshot")
    var result: Result<Format, any Error>?
    snapshotting.snapshot(value).start {
        result = $0
        tookSnapshot.fulfill()
    }
    // NB: Most strategies complete synchronously, so only wait when the snapshot is still pending.
    let waiterResult = result != nil ? .completed : XCTWaiter.wait(for: [tookSnapshot], timeout: timeout)
    guard let result else {
        throw waiterResult == .timedOut
            ? SnapshotTimeoutError(timeout: timeout)
            : SnapshotError("Couldn't snapshot value")
    }
    return try result.get()
}

/// Takes a snapshot, suspending until it is taken.
@_spi(Internals) @MainActor public func takeSnapshotAsync<Value, Format>(
    of value: Value,
    as snapshotting: Snapshotting<Value, Format>,
    timeout: TimeInterval
) async throws -> Format {
    let pending = PendingSnapshot<Format>()
    let timeoutTask = Task { @MainActor in
        guard (try? await Task.sleep(for: .seconds(timeout))) != nil else {
            return
        }
        pending.finish(.failure(SnapshotTimeoutError(timeout: timeout)))
    }
    defer { timeoutTask.cancel() }
    await withCheckedContinuation { continuation in
        pending.continuation = continuation
        snapshotting.snapshot(value).start { pending.finish($0) }
    }
    guard let result = pending.result else {
        throw SnapshotError("Couldn't snapshot value")
    }
    return try result.get()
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
