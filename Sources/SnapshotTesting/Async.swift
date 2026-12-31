/// A wrapper around an asynchronous operation.
///
/// Snapshot strategies may utilize this type to create snapshots in an asynchronous fashion.
///
/// For example, WebKit's `WKWebView` offers a callback-based API for taking image snapshots
/// (`takeSnapshot`). `Async` allows us to build a value that can pass its callback along to the
/// scope in which the image has been created.
///
/// ```swift
/// Async<UIImage> { callback in
///   webView.takeSnapshot(with: nil) { image, error in
///     callback(image!)
///   }
/// }
/// ```
public struct Async<Value>: Sendable {
    /// Starts the operation, which passes its value to the callback on the main actor.
    ///
    /// The callback is expected once. In an assertion, an operation that never calls it fails when
    /// the timeout expires. A failure inside a strategy provided by this library stops the process
    /// when the strategy is run through this property instead of an assertion.
    public let run: @MainActor @Sendable (@escaping @MainActor @Sendable (Value) -> Void) -> Void

    /// Runs the operation like ``run``, but can be cancelled and reports a failure instead of
    /// stopping the process.
    let start: @MainActor @Sendable (
        SnapshotContext, @escaping @MainActor @Sendable (Result<Value, any Error>) -> Void
    ) -> Void

    /// Creates an asynchronous operation.
    ///
    /// - Parameters:
    ///   - run: A function that, when called, can hand a value to a callback.
    public init(
        run: @escaping @MainActor @Sendable (
            _ callback: @escaping @MainActor @Sendable (Value) -> Void
        ) -> Void
    ) {
        self.run = run
        self.start = { _, completion in run { completion(.success($0)) } }
    }

    /// Creates an asynchronous operation that can fail.
    init(
        start: @escaping @MainActor @Sendable (
            _ context: SnapshotContext,
            _ completion: @escaping @MainActor @Sendable (Result<Value, any Error>) -> Void
        ) -> Void
    ) {
        self.start = start
        self.run = { callback in
            start(SnapshotContext()) { result in
                switch result {
                    case let .success(value):
                        callback(value)
                    case let .failure(error):
                        fatalError("\(error)")
                }
            }
        }
    }

    /// Wraps a pure value in an asynchronous operation.
    ///
    /// - Parameter value: A value to be wrapped in an asynchronous operation.
    @MainActor public init(value: Value) {
        self.init(run: { callback in callback(value) })
    }

    /// Wraps the outcome of a throwing function in an asynchronous operation.
    @MainActor init(catching body: () throws -> Value) {
        let result = Result(catching: body)
        self.init(start: { _, completion in completion(result) })
    }

    /// Runs `restore` once, when the operation has finished and before it passes on its value, or when
    /// it is cancelled.
    func restoring(_ restore: @escaping @MainActor @Sendable () -> Void) -> Async<Value> {
        Async(start: { context, completion in
            // NB: A snapshot can still be cancelled after it is taken, while a later step is pending.
            var isRestored = false
            let restoreOnce: @MainActor @Sendable () -> Void = {
                guard !isRestored else {
                    return
                }
                isRestored = true
                restore()
            }
            context.onCancel(restoreOnce)
            self.start(context) { result in
                restoreOnce()
                completion(result)
            }
        })
    }

    /// Transforms an `Async<Value>` into an `Async<NewValue>` with a function `(Value) -> NewValue`.
    ///
    /// - Parameter transform: A transformation to apply to the value wrapped by the async value.
    public func map<NewValue>(
        _ transform: @escaping @MainActor @Sendable (Value) -> NewValue
    ) -> Async<NewValue> {
        Async<NewValue>(start: { context, completion in
            self.start(context) { result in completion(result.map { transform($0) }) }
        })
    }
}
