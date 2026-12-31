import Foundation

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
    /// The time in which other work kept the main actor busy, which is not part of the timeout.
    let busyTime: TimeInterval
    /// Whether the assertion itself kept work from running on the main actor.
    let isMainActorBlocked: Bool

    public var errorDescription: String? {
        var description = """
        Exceeded timeout of \(timeout) seconds waiting for snapshot.

        This can happen when an asynchronously rendered view (like a web view) has not loaded. \
        Ensure that every subview of the view hierarchy has loaded to avoid timeouts, or, if a \
        timeout is unavoidable, consider setting the "timeout" parameter of "assertSnapshot" to \
        a higher value.
        """
        if isMainActorBlocked {
            description += """
            \n
            A synchronous assertion blocks the main actor while it waits. If the snapshot needs the main \
            actor to finish, as web views on iOS do, a longer timeout doesn't help. Use 'assertSnapshotAsync' \
            instead.
            """
        }
        let busySeconds = String(format: "%.1f", busyTime)
        // NB: Every step ends a little late, so only mention more than that.
        if busyTime >= timeout / 2, busySeconds != "0.0" {
            description += """
            \n
            Other work kept the main actor busy for another \(busySeconds) seconds, which \
            don't count towards the timeout. Tests that run at the same time can slow the snapshot down.
            """
        }
        return description
    }
}

/// The time that has been waited, counted in short steps.
///
/// A step that ends late counts only for its planned length. The main actor was busy in the rest of it,
/// so nothing that the snapshot waits for could happen there either.
struct WaitedTime {
    private static let step: TimeInterval = 0.05

    private(set) var seconds: TimeInterval = 0

    /// Counts the next step of a wait.
    ///
    /// - Returns: The length of the step, or `nil` if the whole duration has been waited.
    mutating func nextStep(of duration: TimeInterval) -> TimeInterval? {
        guard seconds < duration else {
            return nil
        }
        let step = min(Self.step, duration - seconds)
        seconds += step
        return step
    }
}

/// Runs `work` on a run loop after one step.
///
/// The main queue does not drain while a synchronous Swift Testing test waits for a snapshot, but its
/// run loop does. On Linux such a test does not even run on the main thread.
@MainActor func waitForStep(
    _ step: TimeInterval,
    on runLoop: RunLoop,
    then work: @escaping @MainActor @Sendable () -> Void
) {
    // NB: Pass an explicit fire date because `Timer(timeInterval:repeats:block:)` fires immediately on Linux.
    let timer = Timer(fire: Date(timeIntervalSinceNow: step), interval: 0, repeats: false) { _ in
        MainActor.assumeIsolated(work)
    }
    runLoop.add(timer, forMode: .common)
}

/// Runs `work` on a run loop after a duration, which can change in the meantime.
@MainActor func waitInSteps(
    for duration: @autoclosure @escaping @MainActor @Sendable () -> TimeInterval,
    after time: WaitedTime = WaitedTime(),
    on runLoop: RunLoop,
    then work: @escaping @MainActor @Sendable (WaitedTime) -> Void
) {
    var time = time
    guard let step = time.nextStep(of: duration()) else {
        work(time)
        return
    }
    // NB: A timer fires on the run loop that it was added to.
    waitForStep(step, on: runLoop) { [time] in
        waitInSteps(for: duration(), after: time, on: .current, then: work)
    }
}

/// Runs the current run loop until `isDone`.
///
/// Don't use `XCTWaiter` instead. The timeout of a waiter around the assertion would end it early. And on
/// macOS, a waiter fetches the events of the application, which makes every later event stop the main run
/// loop. Swift Testing's process then exits, successfully, without running the remaining tests.
@MainActor private func runRunLoop(until isDone: () -> Bool) {
    while !isDone() {
        _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
    }
}

/// The way a snapshot is taken.
///
/// Lets a snapshot that is not taken in time undo its changes, for example to the view hierarchy.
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
        waitingTime += duration
        switch waiting {
            case .blocking:
                var isDone = false
                waitInSteps(for: duration, on: .current) { _ in isDone = true }
                runRunLoop { isDone }
                work()
            case .suspending:
                Task { @MainActor in
                    var time = WaitedTime()
                    while let step = time.nextStep(of: duration) {
                        try? await Task.sleep(for: .seconds(step))
                    }
                    guard !isCancelled else {
                        return
                    }
                    work()
                }
        }
    }

    /// Handlers run in reverse order, so that each one finds the state that it was added in.
    func onCancel(_ handler: @escaping @MainActor () -> Void) {
        cancellationHandlers.append(handler)
    }

    func cancel() {
        isCancelled = true
        cancellationHandlers.reversed().forEach { $0() }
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
    var result: Result<Format, any Error>?
    snapshotting.snapshot(value).start(context) { result = $0 }
    // NB: Most strategies complete synchronously, so only wait when the snapshot is still pending.
    var timedOut: WaitedTime?
    let start = Date()
    let earlierWaitingTime = context.waitingTime
    if result == nil {
        waitInSteps(
            for: result == nil ? timeout + context.waitingTime - earlierWaitingTime : 0,
            on: .current
        ) { timedOut = $0 }
        runRunLoop { result != nil || timedOut != nil }
    }
    guard let result else {
        context.cancel()
        guard let timedOut else {
            throw SnapshotError("Couldn't snapshot value")
        }
        throw SnapshotTimeoutError(
            timeout: timeout,
            busyTime: Date().timeIntervalSince(start) - timedOut.seconds,
            // NB: Swift Testing and asynchronous XCTest tests run in a task of the main actor.
            isMainActorBlocked: withUnsafeCurrentTask { $0 != nil }
        )
    }
    return try result.get()
}

/// Takes a snapshot, suspending until it is taken.
///
/// Snapshots are taken one at a time. Other tests run while this function is suspended, and
/// snapshots share state that must not change until they are taken, like UIKit's animation setting.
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
        let start = Date()
        var time = WaitedTime()
        while let step = time.nextStep(of: timeout + context.waitingTime) {
            guard (try? await Task.sleep(for: .seconds(step))) != nil else {
                return
            }
        }
        guard pending.result == nil else {
            return
        }
        context.cancel()
        let busyTime = Date().timeIntervalSince(start) - time.seconds
        pending.finish(
            .failure(SnapshotTimeoutError(timeout: timeout, busyTime: busyTime, isMainActorBlocked: false))
        )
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
