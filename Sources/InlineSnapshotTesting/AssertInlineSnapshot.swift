import Foundation
@_spi(Internals) import SnapshotTesting
import SwiftParser
import SwiftSyntax
import XCTest

/// Options that control inline snapshot assertions.
public struct InlineSnapshotAssertionOptions: Sendable {
    /// The record mode to use while asserting snapshots.
    public var record: SnapshotTestingConfiguration.Record?

    /// The amount of time a snapshot must be generated in.
    public var timeout: TimeInterval

    /// A description of where the snapshot is inlined.
    public var syntaxDescriptor: InlineSnapshotSyntaxDescriptor

    /// Creates inline snapshot assertion options.
    public init(
        record: SnapshotTestingConfiguration.Record? = nil,
        timeout: TimeInterval = 5,
        syntaxDescriptor: InlineSnapshotSyntaxDescriptor = .init()
    ) {
        self.record = record
        self.timeout = timeout
        self.syntaxDescriptor = syntaxDescriptor
    }

    /// Returns options with the given record mode.
    public func recording(_ record: SnapshotTestingConfiguration.Record?) -> Self {
        var options = self
        options.record = record
        return options
    }

    /// Returns options with the given timeout.
    public func waiting(upTo timeout: TimeInterval) -> Self {
        var options = self
        options.timeout = timeout
        return options
    }

    /// Returns options with the given inline snapshot syntax descriptor.
    public func usingSyntaxDescriptor(_ syntaxDescriptor: InlineSnapshotSyntaxDescriptor) -> Self {
        var options = self
        options.syntaxDescriptor = syntaxDescriptor
        return options
    }
}

/// Asserts that a given value matches an inline string snapshot.
///
/// See <doc:InlineSnapshotTesting> for more info.
///
/// - Parameters:
///   - value: A value to compare against a snapshot.
///   - snapshotting: A strategy for snapshotting and comparing values.
///   - message: An optional description of the assertion, for inclusion in test results.
///   - options: Options that control recording, timeout, and source rewriting.
///   - expected: An optional closure that returns a previously generated snapshot. When omitted,
///     the library will automatically write a snapshot into your test file at the call sight of
///     the assertion.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - function: The function where the assertion occurs. The default is the name of the test
///     method where you call this function.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this
///     function was called.
@MainActor public func assertInlineSnapshot<Value>(
    of value: @autoclosure () throws -> Value?,
    as snapshotting: Snapshotting<Value, String>,
    message: @autoclosure () -> String = "",
    options: InlineSnapshotAssertionOptions = .init(),
    matches expected: (() -> String)? = nil,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    function: StaticString = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    let record: SnapshotTestingConfiguration.Record
    do {
        record = try resolvedRecord(options.record)
    } catch {
        recordIssue("\(error)", fileID: fileID, filePath: filePath, line: line, column: column)
        return
    }
    withSnapshotTesting(record: record) {
        let _: Void = installTestObserver
        do {
            let actual = try value().map { try takeSnapshot(of: $0, as: snapshotting, timeout: options.timeout) }
            let expected = expected?()
            // Returns an earlier run of the assertion that has another value.
            @MainActor func recordSnapshot(_ actual: String?) -> InlineSnapshot? {
                // NB: Write snapshot state before calling `XCTFail` in case `continueAfterFailure = false`
                inlineSnapshotState.withLock {
                    $0[File(path: filePath), default: InlineSnapshotLog()].record(
                        InlineSnapshot(
                            expected: expected,
                            actual: actual,
                            syntaxDescriptor: options.syntaxDescriptor,
                            function: "\(function)",
                            line: line,
                            column: column,
                            enclosingTypes: RunningTest.current?.types(declaring: "\(function)")
                        )
                    )
                }
            }

            @MainActor func conflictFailure(_ conflict: InlineSnapshot) -> String {
                let difference = snapshotting.diffing.diffV2(conflict.actual ?? "", actual ?? "")?.0 ?? ""
                return """
                No snapshot was recorded, because this assertion ran more than once with different values. Use a \
                separate assertion for each value. Difference between the values: …

                \(difference.indenting(by: 2))
                """
            }
            guard record != .all,
                  (record != .missing && record != .failed) || expected != nil else {
                if let conflict = recordSnapshot(actual) {
                    recordIssue(conflictFailure(conflict), fileID: fileID, filePath: filePath, line: line, column: column)
                    return
                }

                var failure = if options.syntaxDescriptor.trailingClosureLabel
                    == InlineSnapshotSyntaxDescriptor.defaultTrailingClosureLabel {
                    "Automatically recorded a new snapshot."
                } else {
                    """
                    Automatically recorded a new snapshot for "\(options.syntaxDescriptor.trailingClosureLabel)".
                    """
                }
                if let difference = snapshotting.diffing.diffV2(expected ?? "", actual ?? "")?.0 {
                    failure += " Difference: …\n\n\(difference.indenting(by: 2))"
                }
                recordIssue(
                    """
                    \(failure)

                    Re-run "\(function)" to assert against the newly-recorded snapshot.
                    """,
                    fileID: fileID,
                    filePath: filePath,
                    line: line,
                    column: column
                )
                return
            }

            guard let expected else {
                recordIssue(
                    """
                    No expected value to assert against.
                    """,
                    fileID: fileID,
                    filePath: filePath,
                    line: line,
                    column: column
                )
                return
            }
            guard let difference = snapshotting.diffing.diffV2(expected, actual ?? "")?.0 else {
                if record == .failed {
                    // NB: Another run of this assertion can fail, and must not replace what passes here.
                    _ = recordSnapshot(expected)
                }
                return
            }

            let message = message()
            var failureMessage = """
            \(message.isEmpty ? "Snapshot did not match. Difference: …" : message)

            \(difference.indenting(by: 2))
            """

            if record == .failed {
                failureMessage += "\n\n" + (recordSnapshot(actual).map(conflictFailure) ?? "A new snapshot was automatically recorded.")
            }

            options.syntaxDescriptor.fail(
                failureMessage,
                fileID: fileID,
                file: filePath,
                line: line,
                column: column
            )
        } catch is SnapshotTimeoutError {
            recordIssue(
                """
                Exceeded timeout of \(options.timeout) seconds waiting for snapshot.

                This can happen when an asynchronously loaded value (like a network response) has not \
                loaded. If a timeout is unavoidable, consider increasing
                "InlineSnapshotAssertionOptions.timeout".
                """,
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
        } catch {
            recordIssue(
                "Threw error: \(error)",
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
        }
    }
}

/// Asserts that a given value matches an inline string snapshot, suspending while the snapshot is
/// taken.
///
/// Prefer this function over
/// ``assertInlineSnapshot(of:as:message:options:matches:fileID:file:function:line:column:)`` in
/// asynchronous tests. It lets work on the main actor run until the snapshot is taken.
///
/// - Parameters:
///   - value: A value to compare against a snapshot.
///   - snapshotting: A strategy for snapshotting and comparing values.
///   - message: An optional description of the assertion, for inclusion in test results.
///   - options: Options that control recording, timeout, and source rewriting.
///   - expected: An optional closure that returns a previously generated snapshot. When omitted,
///     the library will automatically write a snapshot into your test file at the call sight of
///     the assertion.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - function: The function where the assertion occurs. The default is the name of the test
///     method where you call this function.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this
///     function was called.
@MainActor public func assertInlineSnapshotAsync<Value>(
    of value: @autoclosure () throws -> Value?,
    as snapshotting: Snapshotting<Value, String>,
    message: @autoclosure () -> String = "",
    options: InlineSnapshotAssertionOptions = .init(),
    matches expected: (() -> String)? = nil,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    function: StaticString = #function,
    line: UInt = #line,
    column: UInt = #column
) async {
    let snapshot: Result<String?, any Error>
    do {
        if let value = try value() {
            snapshot = try await .success(takeSnapshotAsync(of: { value }, as: snapshotting, timeout: options.timeout))
        } else {
            snapshot = .success(nil)
        }
    } catch {
        snapshot = .failure(error)
    }
    // NB: The snapshot is already taken, so assert it with a strategy that passes it through.
    assertInlineSnapshot(
        of: try snapshot.get(),
        as: Snapshotting(pathExtension: snapshotting.pathExtension, diffing: snapshotting.diffing),
        message: message(),
        options: options,
        matches: expected,
        fileID: fileID,
        file: filePath,
        function: function,
        line: line,
        column: column
    )
}

/// Asserts that a value matches an inline string snapshot, with each option passed as a separate
/// argument.
///
/// The arguments are collected into ``InlineSnapshotAssertionOptions`` and passed to
/// ``assertInlineSnapshot(of:as:message:options:matches:fileID:file:function:line:column:)``.
@available(*, deprecated, message: "Use 'options: InlineSnapshotAssertionOptions'.")
@MainActor @_disfavoredOverload public func assertInlineSnapshot<Value>(
    of value: @autoclosure () throws -> Value?,
    as snapshotting: Snapshotting<Value, String>,
    message: @autoclosure () -> String = "",
    record: SnapshotTestingConfiguration.Record? = nil,
    timeout: TimeInterval = 5,
    syntaxDescriptor: InlineSnapshotSyntaxDescriptor = .init(),
    matches expected: (() -> String)? = nil,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    function: StaticString = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    assertInlineSnapshot(
        of: try value(),
        as: snapshotting,
        message: message(),
        options: .init(record: record, timeout: timeout, syntaxDescriptor: syntaxDescriptor),
        matches: expected,
        fileID: fileID,
        file: filePath,
        function: function,
        line: line,
        column: column
    )
}

/// A structure that describes the location of an inline snapshot.
///
/// Provide this structure when defining custom snapshot functions that call
/// ``assertInlineSnapshot(of:as:message:options:matches:fileID:file:function:line:column:)``
/// under the hood.
public struct InlineSnapshotSyntaxDescriptor: Hashable, Sendable {
    /// The default label describing an inline snapshot.
    public static let defaultTrailingClosureLabel = "matches"

    /// A list of trailing closure labels from deprecated interfaces.
    ///
    /// Useful for providing migration paths for custom snapshot functions.
    public var deprecatedTrailingClosureLabels: [String]

    /// The label of the trailing closure that returns the inline snapshot.
    public var trailingClosureLabel: String

    /// The offset of the trailing closure that returns the inline snapshot, relative to the first
    /// trailing closure.
    ///
    /// For example, a helper function with a few parameters and a single trailing closure has a
    /// trailing closure offset of 0:
    ///
    /// ```swift
    /// customInlineSnapshot(of: value, "Should match") {
    ///   // Inline snapshot...
    /// }
    /// ```
    ///
    /// While a helper function with a trailing closure preceding the snapshot closure has an offset
    /// of 1:
    ///
    /// ```swift
    /// customInlineSnapshot("Should match") {
    ///   // Some other parameter...
    /// } matches: {
    ///   // Inline snapshot...
    /// }
    /// ```
    public var trailingClosureOffset: Int

    /// Initializes an inline snapshot syntax descriptor.
    ///
    /// - Parameters:
    ///   - deprecatedTrailingClosureLabels: An array of deprecated labels to consider for the inline
    ///     snapshot.
    ///   - trailingClosureLabel: The label of the trailing closure that returns the inline snapshot.
    ///   - trailingClosureOffset: The offset of the trailing closure that returns the inline
    ///     snapshot, relative to the first trailing closure.
    public init(
        deprecatedTrailingClosureLabels: [String] = [],
        trailingClosureLabel: String = Self.defaultTrailingClosureLabel,
        trailingClosureOffset: Int = 0
    ) {
        self.deprecatedTrailingClosureLabels = deprecatedTrailingClosureLabels
        self.trailingClosureLabel = trailingClosureLabel
        self.trailingClosureOffset = trailingClosureOffset
    }

    /// Generates a test failure immediately and unconditionally at the described trailing closure.
    ///
    /// This method will attempt to locate the line of the trailing closure described by this type
    /// and call `XCTFail` with it. If the trailing closure cannot be located, the failure will be
    /// associated with the given line, instead.
    ///
    /// - Parameters:
    ///   - message: An optional description of the assertion, for inclusion in test results.
    ///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case
    ///     in which this function was called.
    ///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
    ///     which this function was called.
    ///   - line: The line number on which failure occurred. Defaults to the line number on which
    ///     this function was called.
    ///   - column: The column on which failure occurred. Defaults to the column on which this
    ///     function was called.
    public func fail(
        _ message: @autoclosure () -> String = "",
        fileID: StaticString,
        file filePath: StaticString,
        line: UInt,
        column: UInt
    ) {
        var trailingClosureLine: Int?
        if let testSource = try? failureTestSources.source(for: File(path: filePath)) {
            let visitor = SnapshotVisitor(
                functionCallLine: Int(line),
                functionCallColumn: Int(column),
                sourceLocationConverter: testSource.sourceLocationConverter,
                syntaxDescriptor: self
            )
            visitor.walk(testSource.sourceFile)
            trailingClosureLine = visitor.trailingClosureLine
        }
        recordIssue(
            message(),
            fileID: fileID,
            filePath: filePath,
            line: trailingClosureLine.map(UInt.init) ?? line,
            column: column
        )
    }

    func contains(_ label: String) -> Bool {
        self.trailingClosureLabel == label || self.deprecatedTrailingClosureLabels.contains(label)
    }
}

// MARK: - Private

@MainActor private let installTestObserver: Void = {
    XCTestObservationCenter.shared.addTestObserver(InlineSnapshotTestObserver())
    atexit {
        writeInlineSnapshots()
    }
}()

@_spi(Internals) public struct File: Hashable, Sendable {
    public let path: StaticString

    public init(path: StaticString) {
        self.path = path
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        "\(lhs.path)" == "\(rhs.path)"
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine("\(self.path)")
    }
}

@_spi(Internals) public struct InlineSnapshot: Hashable, Sendable {
    public var expected: String?
    public var actual: String?
    public var syntaxDescriptor: InlineSnapshotSyntaxDescriptor
    public var function: String
    public var line: UInt
    public var column: UInt

    /// The types that `function` can be declared in, from the outermost one to the innermost one. It is
    /// `nil` until the test ends, and empty if the types are not known.
    public var enclosingTypes: [[String]]?

    public init(
        expected: String?,
        actual: String?,
        syntaxDescriptor: InlineSnapshotSyntaxDescriptor,
        function: String,
        line: UInt,
        column: UInt,
        enclosingTypes: [[String]]? = nil
    ) {
        self.expected = expected
        self.actual = actual
        self.syntaxDescriptor = syntaxDescriptor
        self.function = function
        self.line = line
        self.column = column
        self.enclosingTypes = enclosingTypes
    }
}

@_spi(Internals) public let inlineSnapshotState: LockIsolated<[File: InlineSnapshotLog]> = LockIsolated([:])

private struct TestSource {
    let sourceFile: SourceFileSyntax
    let sourceLocationConverter: SourceLocationConverter
}

private func testSource(file: File) throws -> TestSource {
    let filePath = "\(file.path)"
    let source = try String(contentsOfFile: filePath, encoding: .utf8)
    let sourceFile = Parser.parse(source: source)
    return TestSource(
        sourceFile: sourceFile,
        sourceLocationConverter: SourceLocationConverter(fileName: filePath, tree: sourceFile)
    )
}

// NB: Parse each test file once when locating failures. Files are only rewritten at exit, which
//     reads them fresh.
private let failureTestSources = TestSourceCache()

private final class TestSourceCache: @unchecked Sendable {
    private var sources: [File: TestSource] = [:]
    private let lock = NSLock()

    func source(for file: File) throws -> TestSource {
        lock.lock()
        defer { lock.unlock() }
        if let source = sources[file] {
            return source
        }
        let source = try testSource(file: file)
        sources[file] = source
        return source
    }
}

func firstTrailingClosureOffset(in arguments: LabeledExprListSyntax) -> Int {
    arguments
        .enumerated()
        .reversed()
        .prefix { $0.element.expression.is(ClosureExprSyntax.self) }
        .last?.offset
        ?? arguments.count
}

private final class SnapshotVisitor: SyntaxVisitor {
    let functionCallColumn: Int
    let functionCallLine: Int
    let sourceLocationConverter: SourceLocationConverter
    let syntaxDescriptor: InlineSnapshotSyntaxDescriptor
    var trailingClosureLine: Int?

    init(
        functionCallLine: Int,
        functionCallColumn: Int,
        sourceLocationConverter: SourceLocationConverter,
        syntaxDescriptor: InlineSnapshotSyntaxDescriptor
    ) {
        self.functionCallColumn = functionCallColumn
        self.functionCallLine = functionCallLine
        self.sourceLocationConverter = sourceLocationConverter
        self.syntaxDescriptor = syntaxDescriptor
        super.init(viewMode: .all)
    }

    override func visit(_ functionCallExpr: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        let location = functionCallExpr.calledExpression
            .endLocation(converter: self.sourceLocationConverter, afterTrailingTrivia: true)
        guard self.functionCallLine == location.line,
              self.functionCallColumn == location.column else {
            return .visitChildren
        }

        let arguments = functionCallExpr.arguments
        let trailingClosureOffset =
            firstTrailingClosureOffset(in: arguments)
                + self.syntaxDescriptor.trailingClosureOffset

        let centeredTrailingClosureOffset = trailingClosureOffset - arguments.count

        switch centeredTrailingClosureOffset {
            case ..<0:
                let index = arguments.index(arguments.startIndex, offsetBy: trailingClosureOffset)
                self.trailingClosureLine =
                    arguments[index]
                        .startLocation(converter: self.sourceLocationConverter)
                        .line

            case 0:
                self.trailingClosureLine = functionCallExpr.trailingClosure.map {
                    $0
                        .startLocation(converter: self.sourceLocationConverter)
                        .line
                }

            case 1...:
                let index = functionCallExpr.additionalTrailingClosures.index(
                    functionCallExpr.additionalTrailingClosures.startIndex,
                    offsetBy: centeredTrailingClosureOffset - 1
                )
                if centeredTrailingClosureOffset - 1 < functionCallExpr.additionalTrailingClosures.count {
                    self.trailingClosureLine =
                        functionCallExpr.additionalTrailingClosures[index]
                            .startLocation(converter: self.sourceLocationConverter)
                            .line
                }

            default:
                break
        }
        return .skipChildren
    }
}

extension String {
    func indenting(by count: Int) -> String {
        self.indenting(with: String(repeating: " ", count: count))
    }

    func indenting(with prefix: String) -> String {
        guard !prefix.isEmpty else {
            return self
        }
        return self.replacingOccurrences(
            of: #"([^\n]+)"#,
            with: "\(prefix)$1",
            options: .regularExpression
        )
    }

    func hashCount(isMultiline: Bool) -> Int {
        let (quote, offset) = isMultiline ? ("\"\"\"", 2) : ("\"", 0)
        var substring = self[...]
        var hashCount = self.contains(#"\"#) ? 1 : 0
        let pattern = "(\(quote)[#]*)"
        while let range = substring.range(of: pattern, options: .regularExpression) {
            let count = substring.distance(from: range.lowerBound, to: range.upperBound) - offset
            hashCount = max(count, hashCount)
            substring = substring[range.upperBound...]
        }
        return hashCount
    }
}

@_spi(Internals) public final class LockIsolated<Value>: @unchecked Sendable {
    private var _value: Value
    private let lock = NSLock()
    init(_ value: @autoclosure @Sendable () throws -> Value) rethrows {
        self._value = try value()
    }

    @_spi(Internals) public func withLock<T: Sendable>(
        _ operation: @Sendable (inout Value) throws -> T
    ) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try operation(&_value)
    }
}
