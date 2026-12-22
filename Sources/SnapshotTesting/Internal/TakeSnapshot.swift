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

/// The way a snapshot is taken.
///
/// Lets a snapshot that is not taken in time undo its changes to shared state, like the key window.
@MainActor final class SnapshotContext {
    enum Waiting {
        case blocking
        case suspending
    }

    /// The time spent in ``wait(for:then:)``, which doesn't count towards the snapshot's timeout.
    private(set) var waitingTime: TimeInterval = 0
    private(set) var isCancelled = false
    private let waiting: Waiting
    private var cancellationHandlers: [@MainActor () -> Void] = []

    init(waiting: Waiting = .blocking) {
        self.waiting = waiting
    }

    func wait(for duration: TimeInterval, then work: @escaping @MainActor @Sendable () -> Void) {
        switch waiting {
            case .blocking:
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
                work()
            case .suspending:
                waitingTime += duration
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(duration))
                    guard !isCancelled else {
                        return
                    }
                    work()
                }
        }
    }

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
    let context = SnapshotContext(waiting: .suspending)
    let pending = PendingSnapshot<Format>()
    let timeoutTask = Task { @MainActor in
        var elapsed: TimeInterval = 0
        while elapsed < timeout + context.waitingTime {
            let remaining = timeout + context.waitingTime - elapsed
            guard (try? await Task.sleep(for: .seconds(remaining))) != nil else {
                return
            }
            elapsed += remaining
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
