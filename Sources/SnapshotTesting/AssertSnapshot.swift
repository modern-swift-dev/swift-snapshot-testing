import Foundation
import XCTest

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

#if canImport(Testing)
    import Testing
#endif

private struct GlobalState {
    var accessedSnapshotPaths: Set<URL> = []
    var diffTool: SnapshotTestingConfiguration.DiffTool = .default
    /// The mode set by the deprecated `isRecording`, which replaces the one of the environment.
    var record: SnapshotTestingConfiguration.Record?
}

private let globalState = LockIsolated(GlobalState())

/// The record mode of the `SNAPSHOT_TESTING_RECORD` environment variable, or `missing` without one.
private let environmentRecord: Result<SnapshotTestingConfiguration.Record, SnapshotError> = {
    let value = (ProcessInfo.processInfo.environment["SNAPSHOT_TESTING_RECORD"] ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else {
        return .success(.missing)
    }
    guard let record = SnapshotTestingConfiguration.Record(rawValue: value.lowercased()) else {
        return .failure(
            SnapshotError(
                """
                Unknown record mode '\(value)' in the environment variable SNAPSHOT_TESTING_RECORD. \
                Use 'all', 'failed', 'missing', or 'never'.
                """
            )
        )
    }
    return .success(record)
}()

/// The record mode of an assertion, from its own option or else from the surrounding configuration.
///
/// Throws an error if the mode comes from the environment and is unknown. Such a mistake must not
/// record references.
@_spi(Internals) public func resolvedRecord(
    _ record: SnapshotTestingConfiguration.Record?
) throws -> SnapshotTestingConfiguration.Record {
    try record ?? SnapshotTestingConfiguration.current?.record ?? configuredRecord ?? environmentRecord.get()
}

/// The record mode set by a trait or by the deprecated `isRecording`.
private var configuredRecord: SnapshotTestingConfiguration.Record? {
    #if canImport(Testing)
        if let test = Test.current {
            for trait in test.traits.reversed() {
                if let record = (trait as? _SnapshotsTestTrait)?.configuration.record {
                    return record
                }
            }
        }
    #endif
    return globalState.withLock { $0.record }
}

/// The deduplicated reference file URLs read by snapshot assertions in this process.
///
/// Call ``resetAccessedSnapshotPaths()`` before collecting paths for a new test run. Do not reset
/// this value while snapshot assertions are running.
public var accessedSnapshotPaths: Set<URL> {
    globalState.withLock { $0.accessedSnapshotPaths }
}

/// Clears the reference file URLs collected in ``accessedSnapshotPaths``.
public func resetAccessedSnapshotPaths() {
    globalState.withLock { $0.accessedSnapshotPaths.removeAll() }
}

/// Enhances failure messages with a command line diff tool expression that can be copied and pasted
/// into a terminal.
@available(
    *,
    deprecated,
    message: "Use 'withSnapshotTesting' to customize the diff tool. See the documentation for more information."
) public var diffTool: SnapshotTestingConfiguration.DiffTool {
    get {
        _diffTool
    }
    set { _diffTool = newValue }
}

@_spi(Internals) public var _diffTool: SnapshotTestingConfiguration.DiffTool {
    get {
        #if canImport(Testing)
            if let test = Test.current {
                for trait in test.traits.reversed() {
                    if let diffTool = (trait as? _SnapshotsTestTrait)?.configuration.diffTool {
                        return diffTool
                    }
                }
            }
        #endif
        return __diffTool
    }
    set {
        __diffTool = newValue
    }
}

@_spi(Internals) public var __diffTool: SnapshotTestingConfiguration.DiffTool {
    get { globalState.withLock { $0.diffTool } }
    set { globalState.withLock { $0.diffTool = newValue } }
}

/// Whether or not to record all new references.
@available(
    *,
    deprecated,
    message: "Use 'withSnapshotTesting' to customize the record mode. See the documentation for more information."
) public var isRecording: Bool {
    get { SnapshotTestingConfiguration.current?.record ?? _record == .all }
    set { _record = newValue ? .all : .missing }
}

@_spi(Internals) public var _record: SnapshotTestingConfiguration.Record {
    get { configuredRecord ?? (try? environmentRecord.get()) ?? .never }
    set { globalState.withLock { $0.record = newValue } }
}

/// Options that customize a snapshot assertion.
public struct SnapshotAssertionOptions: Sendable {
    /// The record mode for this assertion. When `nil`, the mode from `withSnapshotTesting` or the
    /// `snapshots` trait applies, then the `SNAPSHOT_TESTING_RECORD` environment variable, then
    /// ``SnapshotTestingConfiguration/Record-swift.struct/missing``.
    public var record: SnapshotTestingConfiguration.Record?
    /// The diff tool that formats the failure message. When `nil`, the configured tool applies, or
    /// ``SnapshotTestingConfiguration/DiffTool-swift.struct/default``.
    public var diffTool: SnapshotTestingConfiguration.DiffTool?
    /// The path of the directory that holds reference files, used as is. When `nil`, the configured
    /// ``SnapshotTestingConfiguration/ReferenceStorage-swift.enum`` applies, or
    /// `__Snapshots__/<test file name>` next to the test file.
    public var snapshotDirectory: String?
    /// The directory that receives the new output of a failed comparison. When `nil` or blank, the
    /// `SNAPSHOT_ARTIFACTS` environment variable applies, then the temporary directory.
    ///
    /// Each test file has a subdirectory, whose name is the file name and a code that differs for
    /// files with the same name in other folders. References are never overwritten.
    ///
    /// Setting a directory here also stops missing references, and references re-recorded by
    /// ``SnapshotTestingConfiguration/Record-swift.struct/failed``, from being written.
    public var artifactsDirectory: String?
    /// The number of seconds to wait for the strategy to produce the snapshot. Time in which other work
    /// keeps the main actor busy doesn't count.
    ///
    /// When a view that contains a `WKWebView` times out, a longer timeout often doesn't help. Use
    /// ``assertSnapshotAsync(of:as:named:options:fileID:file:testName:line:column:)``
    /// instead.
    public var timeout: TimeInterval

    /// Creates assertion options. A `nil` argument leaves the corresponding setting to the
    /// surrounding configuration or its default.
    ///
    /// - Parameters:
    ///   - record: The record mode.
    ///   - diffTool: The diff tool that formats failure messages.
    ///   - snapshotDirectory: The directory that holds reference files.
    ///   - artifactsDirectory: The directory that receives the output of failed comparisons.
    ///   - timeout: The number of seconds to wait for a snapshot.
    public init(
        record: SnapshotTestingConfiguration.Record? = nil,
        diffTool: SnapshotTestingConfiguration.DiffTool? = nil,
        snapshotDirectory: String? = nil,
        artifactsDirectory: String? = nil,
        timeout: TimeInterval = 5
    ) {
        self.record = record
        self.diffTool = diffTool
        self.snapshotDirectory = snapshotDirectory
        self.artifactsDirectory = artifactsDirectory
        self.timeout = timeout
    }

    /// Returns a copy with the given record mode. `nil` restores the inherited mode.
    public func recording(_ record: SnapshotTestingConfiguration.Record?) -> Self {
        var copy = self
        copy.record = record
        return copy
    }

    /// Returns a copy with the given diff tool. `nil` restores the inherited tool.
    public func usingDiffTool(_ diffTool: SnapshotTestingConfiguration.DiffTool?) -> Self {
        var copy = self
        copy.diffTool = diffTool
        return copy
    }

    /// Returns a copy that reads and records references in the given directory. See
    /// ``snapshotDirectory``.
    public func savingSnapshots(in snapshotDirectory: String?) -> Self {
        var copy = self
        copy.snapshotDirectory = snapshotDirectory
        return copy
    }

    /// Returns a copy that writes the output of failed comparisons to the given directory. See
    /// ``artifactsDirectory``.
    public func savingArtifacts(in artifactsDirectory: String?) -> Self {
        var copy = self
        copy.artifactsDirectory = artifactsDirectory
        return copy
    }

    /// Returns a copy that waits up to the given number of seconds for a snapshot.
    public func waiting(upTo timeout: TimeInterval) -> Self {
        var copy = self
        copy.timeout = timeout
        return copy
    }
}

/// Asserts that a given value matches a reference on disk.
///
/// This function blocks the main queue while it waits for the snapshot. For views that contain a
/// `WKWebView`, use
/// ``assertSnapshotAsync(of:as:named:options:fileID:file:testName:line:column:)``
/// in Swift Testing and in asynchronous XCTest tests, because WebKit needs that queue.
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - snapshotting: A strategy for serializing, deserializing, and comparing values.
///   - name: An optional description of the snapshot.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
@MainActor public func assertSnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    let failure = verifySnapshot(
        of: try value(),
        as: snapshotting,
        named: name,
        options: options,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
    guard let message = failure else {
        return
    }
    recordIssue(
        message,
        fileID: fileID,
        filePath: filePath,
        line: line,
        column: column
    )
}

/// Asserts that a value matches a reference on disk, with each option passed as a separate
/// argument.
///
/// The arguments are collected into ``SnapshotAssertionOptions`` and passed to
/// ``assertSnapshot(of:as:named:options:fileID:file:testName:line:column:)``.
@available(*, deprecated, message: "Use the 'options:' parameter instead.")
@MainActor @_disfavoredOverload public func assertSnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    record: SnapshotTestingConfiguration.Record? = nil,
    snapshotDirectory: String? = nil,
    artifactsDirectory: String? = nil,
    timeout: TimeInterval = 5,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    assertSnapshot(
        of: try value(),
        as: snapshotting,
        named: name,
        options: SnapshotAssertionOptions(
            record: record,
            snapshotDirectory: snapshotDirectory,
            artifactsDirectory: artifactsDirectory,
            timeout: timeout
        ),
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

/// Asserts that a given value matches references on disk.
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - strategies: A dictionary of names and strategies for serializing, deserializing, and
///     comparing values.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
@MainActor public func assertSnapshots<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [String: Snapshotting<Value, some Any>],
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    try? strategies.forEach { name, strategy in
        assertSnapshot(
            of: try value(),
            as: strategy,
            named: name,
            options: options,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
    }
}

/// Asserts that a value matches one reference for each named strategy, with each option passed as a
/// separate argument.
///
/// The options are collected into ``SnapshotAssertionOptions``. Each dictionary key names its
/// reference.
@available(*, deprecated, message: "Use the 'options:' parameter instead.")
@MainActor @_disfavoredOverload public func assertSnapshots<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [String: Snapshotting<Value, some Any>],
    record: SnapshotTestingConfiguration.Record? = nil,
    snapshotDirectory: String? = nil,
    timeout: TimeInterval = 5,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    assertSnapshots(
        of: try value(),
        as: strategies,
        options: SnapshotAssertionOptions(
            record: record,
            snapshotDirectory: snapshotDirectory,
            timeout: timeout
        ),
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

/// Asserts that a given value matches references on disk.
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - strategies: An array of strategies for serializing, deserializing, and comparing values.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
@MainActor public func assertSnapshots<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [Snapshotting<Value, some Any>],
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    try? strategies.enumerated().forEach { index, strategy in
        assertSnapshot(
            of: try value(),
            as: strategy,
            naming: .unnamed,
            options: options,
            caller: SnapshotCaller(
                fileID: fileID, filePath: filePath, testName: testName, line: line, column: column, index: index
            )
        )
    }
}

/// Asserts that a value matches one reference for each strategy, with each option passed as a
/// separate argument.
///
/// The options are collected into ``SnapshotAssertionOptions``. The references are unnamed, so they
/// follow the configured snapshot naming.
@available(*, deprecated, message: "Use the 'options:' parameter instead.")
@MainActor @_disfavoredOverload public func assertSnapshots<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [Snapshotting<Value, some Any>],
    record: SnapshotTestingConfiguration.Record? = nil,
    snapshotDirectory: String? = nil,
    timeout: TimeInterval = 5,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    assertSnapshots(
        of: try value(),
        as: strategies,
        options: SnapshotAssertionOptions(
            record: record,
            snapshotDirectory: snapshotDirectory,
            timeout: timeout
        ),
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

/// Verifies that a given value matches a reference on disk.
///
/// Third party snapshot assert helpers can be built on top of this function. Simply invoke
/// `verifySnapshot` with your own arguments, and then invoke `XCTFail` with the string returned if
/// it is non-`nil`. In a Swift Testing test, use `Issue.record` instead of `XCTFail`. For example, if
/// you want the snapshot directory to be determined by an environment variable, you can create your own
/// assert helper like so:
///
/// ```swift
/// @MainActor func myAssertSnapshot<Value, Format>(
///   of value: @autoclosure () throws -> Value,
///   as snapshotting: Snapshotting<Value, Format>,
///   named name: String? = nil,
///   record: SnapshotTestingConfiguration.Record? = nil,
///   timeout: TimeInterval = 5,
///   fileID: StaticString = #fileID,
///   file: StaticString = #filePath,
///   testName: String = #function,
///   line: UInt = #line,
///   column: UInt = #column
/// ) {
///   // One directory for each test file, such as "MyAppTests/FeatureTests.swift".
///   let snapshotDirectory = ProcessInfo.processInfo.environment["SNAPSHOT_REFERENCE_DIR"]! + "/\(fileID)"
///   let failure = verifySnapshot(
///     of: try value(),
///     as: snapshotting,
///     named: name,
///     options: SnapshotAssertionOptions(
///       record: record,
///       snapshotDirectory: snapshotDirectory,
///       timeout: timeout
///     ),
///     fileID: fileID,
///     file: file,
///     testName: testName,
///     line: line,
///     column: column
///   )
///   guard let message = failure else { return }
///   XCTFail(message, file: file, line: line)
/// }
/// ```
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - snapshotting: A strategy for serializing, deserializing, and comparing values.
///   - name: An optional description of the snapshot.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
/// - Returns: A failure message or, if the value matches, nil.
@MainActor public func verifySnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) -> String? {
    verifySnapshot(
        of: try value(),
        as: snapshotting,
        naming: SnapshotName(name),
        options: options,
        caller: SnapshotCaller(fileID: fileID, filePath: filePath, testName: testName, line: line, column: column)
    )
}

@MainActor private func verifySnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    naming name: SnapshotName,
    options: SnapshotAssertionOptions,
    caller: SnapshotCaller
) -> String? {
    do {
        let assertion = try SnapshotAssertion(naming: name, snapshotting: snapshotting, options: options, caller: caller)
        return withSnapshotTesting(record: assertion.record, diffTool: options.diffTool) {
            assertion.failure(of: Result { try takeSnapshot(of: value(), as: snapshotting, timeout: options.timeout) })
        }
    } catch {
        return failureMessage(for: error)
    }
}

/// Asserts a snapshot whose name is more than a string, like the snapshot of a preview.
@MainActor func assertSnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    naming name: SnapshotName,
    options: SnapshotAssertionOptions,
    caller: SnapshotCaller
) {
    guard let message = verifySnapshot(
        of: try value(), as: snapshotting, naming: name, options: options, caller: caller
    ) else {
        return
    }
    recordIssue(
        message, fileID: caller.fileID, filePath: caller.filePath, line: caller.line, column: caller.column
    )
}

/// Verifies that a value matches a reference on disk, with each option passed as a separate
/// argument.
///
/// The arguments are collected into ``SnapshotAssertionOptions``. Returns a failure message, or
/// `nil` if the value matches. It does not record a test issue.
@available(*, deprecated, message: "Use the 'options:' parameter instead.")
@MainActor @_disfavoredOverload public func verifySnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    record: SnapshotTestingConfiguration.Record? = nil,
    diffTool: SnapshotTestingConfiguration.DiffTool? = nil,
    snapshotDirectory: String? = nil,
    artifactsDirectory: String? = nil,
    timeout: TimeInterval = 5,
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) -> String? {
    verifySnapshot(
        of: try value(),
        as: snapshotting,
        named: name,
        options: SnapshotAssertionOptions(
            record: record,
            diffTool: diffTool,
            snapshotDirectory: snapshotDirectory,
            artifactsDirectory: artifactsDirectory,
            timeout: timeout
        ),
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

/// Asserts that a given value matches a reference on disk, suspending while the snapshot is taken.
///
/// Prefer this function over ``assertSnapshot(of:as:named:options:fileID:file:testName:line:column:)``
/// in asynchronous tests. A synchronous assertion blocks the main actor while it waits for the
/// snapshot, so work that UIKit and SwiftUI schedule on the main queue cannot run before the
/// snapshot is taken. This function suspends instead, which lets that work run during a strategy's
/// settling delay.
///
/// Always use this function for views that contain a `WKWebView` in Swift Testing and in asynchronous
/// XCTest tests on iOS. WebKit needs the main queue to load a page and to take an image of it, so a
/// synchronous assertion times out there.
///
/// Asynchronous snapshots are taken one at a time, even when tests run in parallel, because they
/// share state like UIKit's animation setting. The timeout starts when it is the snapshot's turn.
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - snapshotting: A strategy for serializing, deserializing, and comparing values.
///   - name: An optional description of the snapshot.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
@MainActor public func assertSnapshotAsync<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) async {
    let failure = await verifySnapshotAsync(
        of: try value(),
        as: snapshotting,
        named: name,
        options: options,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
    guard let message = failure else {
        return
    }
    recordIssue(
        message,
        fileID: fileID,
        filePath: filePath,
        line: line,
        column: column
    )
}

/// Asserts that a given value matches references on disk, suspending while the snapshots are taken.
///
/// See ``assertSnapshotAsync(of:as:named:options:fileID:file:testName:line:column:)`` for when to use
/// it.
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - strategies: A dictionary of names and strategies for serializing, deserializing, and
///     comparing values.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
@MainActor public func assertSnapshotsAsync<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [String: Snapshotting<Value, some Any>],
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) async {
    for (name, strategy) in strategies {
        await assertSnapshotAsync(
            of: try value(),
            as: strategy,
            named: name,
            options: options,
            fileID: fileID,
            file: filePath,
            testName: testName,
            line: line,
            column: column
        )
    }
}

/// Asserts that a given value matches references on disk, suspending while the snapshots are taken.
///
/// See ``assertSnapshotAsync(of:as:named:options:fileID:file:testName:line:column:)`` for when to use
/// it.
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - strategies: An array of strategies for serializing, deserializing, and comparing values.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
@MainActor public func assertSnapshotsAsync<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [Snapshotting<Value, some Any>],
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) async {
    for (index, strategy) in strategies.enumerated() {
        let failure = await verifySnapshotAsync(
            of: try value(),
            as: strategy,
            naming: .unnamed,
            options: options,
            caller: SnapshotCaller(
                fileID: fileID, filePath: filePath, testName: testName, line: line, column: column, index: index
            )
        )
        if let failure {
            recordIssue(failure, fileID: fileID, filePath: filePath, line: line, column: column)
        }
    }
}

/// Verifies that a given value matches a reference on disk, suspending while the snapshot is taken.
///
/// This is the asynchronous counterpart of
/// ``verifySnapshot(of:as:named:options:fileID:file:testName:line:column:)``. See
/// ``assertSnapshotAsync(of:as:named:options:fileID:file:testName:line:column:)`` for when to use it.
///
/// - Parameters:
///   - value: A value to compare against a reference.
///   - snapshotting: A strategy for serializing, deserializing, and comparing values.
///   - name: An optional description of the snapshot.
///   - options: Options controlling recording, diffing, directories, and timeout.
///   - fileID: The file ID in which failure occurred. Defaults to the file ID of the test case in
///     which this function was called.
///   - filePath: The file in which failure occurred. Defaults to the file path of the test case in
///     which this function was called.
///   - testName: The name of the test in which failure occurred. Defaults to the function name of
///     the test case in which this function was called.
///   - line: The line number on which failure occurred. Defaults to the line number on which this
///     function was called.
///   - column: The column on which failure occurred. Defaults to the column on which this function
///     was called.
/// - Returns: A failure message or, if the value matches, nil.
@MainActor public func verifySnapshotAsync<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    options: SnapshotAssertionOptions = .init(),
    fileID: StaticString = #fileID,
    file filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) async -> String? {
    await verifySnapshotAsync(
        of: try value(),
        as: snapshotting,
        naming: SnapshotName(name),
        options: options,
        caller: SnapshotCaller(fileID: fileID, filePath: filePath, testName: testName, line: line, column: column)
    )
}

@MainActor private func verifySnapshotAsync<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    naming name: SnapshotName,
    options: SnapshotAssertionOptions,
    caller: SnapshotCaller
) async -> String? {
    do {
        let assertion = try SnapshotAssertion(naming: name, snapshotting: snapshotting, options: options, caller: caller)
        return await withSnapshotTesting(record: assertion.record, diffTool: options.diffTool) {
            do {
                return try await assertion.failure(
                    of: .success(takeSnapshotAsync(of: value, as: snapshotting, timeout: options.timeout))
                )
            } catch {
                return assertion.failure(of: .failure(error))
            }
        }
    } catch {
        return failureMessage(for: error)
    }
}

// MARK: - Private

/// The steps that synchronous and asynchronous assertions share, before and after they take the snapshot.
@MainActor private struct SnapshotAssertion<Format> {
    let record: SnapshotTestingConfiguration.Record
    private let reference: SnapshotReference
    private let diffing: Diffing<Format>
    private let options: SnapshotAssertionOptions
    private let caller: SnapshotCaller

    init(
        naming name: SnapshotName,
        snapshotting: Snapshotting<some Any, Format>,
        options: SnapshotAssertionOptions,
        caller: SnapshotCaller
    ) throws {
        // NB: Reserve the reference first, so that a failure doesn't shift the numbers of later snapshots.
        reference = try .reserve(
            naming: name, pathExtension: snapshotting.pathExtension, options: options, caller: caller
        )
        record = try resolvedRecord(options.record)
        diffing = snapshotting.diffing
        self.options = options
        self.caller = caller
    }

    /// The failure message of the assertion or, if the snapshot matches its reference, nil.
    func failure(of snapshot: Result<Format, any Error>) -> String? {
        do {
            return try reference.describe(
                compare(snapshot.get(), with: reference, diffing: diffing, record: record, options: options, caller: caller)
            )
        } catch {
            return reference.describe(failureMessage(for: error))
        }
    }
}

/// Compares a snapshot with its reference, and records it if the record mode asks for it.
///
/// - Returns: A failure message or, if the snapshot matches, nil.
@MainActor private func compare<Format>(
    _ snapshot: Format,
    with reference: SnapshotReference,
    diffing: Diffing<Format>,
    record: SnapshotTestingConfiguration.Record,
    options: SnapshotAssertionOptions,
    caller: SnapshotCaller
) throws -> String? {
    var diffable = snapshot
    let testName = reference.testName
    let explicitArtifactsDirectory = options.artifactsDirectory.flatMap {
        $0.allSatisfy(\.isWhitespace) ? nil : $0
    }
    let hint = reference.hint.map { "\n\n\($0)" } ?? ""

    // NB: Encoding can be expensive (e.g. PNG), so encode the snapshot at most once.
    var cachedSnapshotData: Data?
    @MainActor func encodedSnapshot() -> Data {
        if let cachedSnapshotData {
            return cachedSnapshotData
        }
        let data = diffing.toData(diffable)
        cachedSnapshotData = data
        return data
    }

    // NB: A problem with writing a file must not hide why the assertion fails, so add it to the message.
    var problems = ""

    // Returns whether the snapshot is the reference now.
    @MainActor func recordReference() -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: reference.url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try encodedSnapshot().write(to: reference.url)
            return true
        } catch {
            problems += "\n\nThe snapshot could not be recorded: \(failureMessage(for: error))"
            return false
        }
    }

    @MainActor func saveArtifact() -> URL? {
        let url = reference.artifactURL(in: snapshotArtifactsDirectory(explicitArtifactsDirectory), caller: caller)
        do {
            guard !SnapshotClaim.isClaimed(url) else {
                throw SnapshotError("'\(url.path)' is the reference of another snapshot.")
            }
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try encodedSnapshot().write(to: url)
            return url
        } catch {
            problems += "\n\nThe new snapshot could not be saved: \(failureMessage(for: error))"
            return nil
        }
    }

    let hasReference = FileManager.default.fileExists(atPath: reference.url.path)
    let recordingProblem = hasReference ? nil : reference.recordingProblem

    if record == .all, recordingProblem == nil {
        let isRecorded = recordReference()
        attachSnapshot(encodedSnapshot(), of: reference, caller: caller)
        guard isRecorded else {
            return "Record mode is on.\(problems)"
        }
        return """
        Record mode is on. Automatically recorded snapshot: …

        open "\(reference.url.absoluteString)"

        Turn record mode off and re-run "\(testName)" to assert against the newly-recorded snapshot\(hint)
        """
    }

    guard hasReference else {
        let isRecorded = record != .never && recordingProblem == nil && explicitArtifactsDirectory == nil
            && recordReference()
        attachSnapshot(encodedSnapshot(), of: reference, caller: caller)
        if explicitArtifactsDirectory != nil {
            _ = saveArtifact()
        }

        if let recordingProblem {
            return """
            No reference was found on disk: \(reference.url.path)

            The new snapshot was not recorded. \(recordingProblem)\(problems)
            """
        } else if record == .never {
            return """
            No reference was found on disk. New snapshot was not recorded because recording is disabled\(problems)
            """
        } else if explicitArtifactsDirectory != nil {
            return """
            No reference was found on disk. Snapshot was not recorded because an artifacts directory is configured.\(problems)
            """
        } else if isRecorded {
            return """
            No reference was found on disk. Automatically recorded snapshot: …

            open "\(reference.url.absoluteString)"

            Re-run "\(testName)" to assert against the newly-recorded snapshot.\(hint)
            """
        } else {
            return "No reference was found on disk.\(problems)"
        }
    }

    let referenceFileUrl = reference.url
    _ = globalState.withLock { $0.accessedSnapshotPaths.insert(referenceFileUrl) }

    var headline: String
    let difference: String
    switch Result(catching: { try Data(contentsOf: referenceFileUrl) }).map(diffing.fromDataOptional) {
        case let .success(referenceValue?):
            #if os(iOS) || os(tvOS)
                // If the image generation fails for the diffable part and the reference was empty, use the reference
                if let localDiff = diffable as? UIImage,
                   let refImage = referenceValue as? UIImage,
                   localDiff.size == .zero, refImage.size == .zero {
                    diffable = referenceValue
                }
            #endif

            guard let (failure, attachments) = diffing.diffV2(referenceValue, diffable) else {
                return nil
            }
            recordFailureAttachments(attachments, caller: caller)
            difference = "\n\n\(failure.trimmingCharacters(in: .whitespacesAndNewlines))\(hint)"
            headline = switch reference.name {
                case let .named(name):
                    "Snapshot \"\(name)\" does not match reference."
                case let .preview(preview):
                    "Snapshot \"\(preview.name)\" does not match reference."
                case .unnamed:
                    "Snapshot does not match reference."
            }
        case .success(nil):
            headline = "Failed to serialize \(reference.url) as \(Format.self)."
            difference = ""
        case let .failure(error):
            headline = "The reference could not be read: \(failureMessage(for: error))"
            difference = ""
    }

    let artifact = saveArtifact()
    let diffMessage = artifact.map {
        "\n\n" + (SnapshotTestingConfiguration.current?.diffTool ?? _diffTool)(
            currentFilePath: reference.url.path,
            failedFilePath: $0.path
        )
    } ?? "\n\nReference: \(reference.url.path)"

    if record == .failed {
        if explicitArtifactsDirectory == nil, recordReference() {
            headline += " A new snapshot was automatically recorded."
        }
        attachSnapshot(encodedSnapshot(), of: reference, caller: caller)
    }

    return headline + diffMessage + difference + problems
}

// NB: `localizedDescription` hides the details of errors that do not conform to `LocalizedError`.
private func failureMessage(for error: any Error) -> String {
    (error as? any LocalizedError)?.errorDescription ?? "Threw error: \(error)"
}

/// Attaches a new snapshot to the test results.
@MainActor private func attachSnapshot(_ data: Data, of reference: SnapshotReference, caller: SnapshotCaller) {
    if isSwiftTesting {
        recordSwiftTestingAttachment(data, named: reference.url.lastPathComponent, sourceLocation: caller.sourceLocation)
    } else {
        #if !os(Android) && !os(Linux) && !os(Windows)
            addXCTAttachments([.data(data, name: reference.url.lastPathComponent)], named: "Attached Recorded Snapshot")
        #endif
    }
}

@MainActor private func recordFailureAttachments(
    _ attachments: [DiffAttachment],
    caller: SnapshotCaller
) {
    guard !attachments.isEmpty else {
        return
    }
    if isSwiftTesting {
        for attachment in attachments {
            switch attachment {
                case .xcTest:
                    break
                case let .data(data, name):
                    recordSwiftTestingAttachment(data, named: name, sourceLocation: caller.sourceLocation)
            }
        }
    } else {
        #if !os(Linux) && !os(Android) && !os(Windows)
            addXCTAttachments(attachments, named: "Attached Failure Diff")
        #endif
    }
}

#if !os(Linux) && !os(Android) && !os(Windows)
    @MainActor private func addXCTAttachments(_ attachments: [DiffAttachment], named name: String) {
        guard ProcessInfo.processInfo.environment.keys.contains("__XCODE_BUILT_PRODUCTS_DIR_PATHS") else {
            return
        }
        XCTContext.runActivity(named: name) { activity in
            for attachment in attachments {
                activity.add(attachment.xcTestAttachment)
            }
        }
    }
#endif

func sanitizePathComponent(_ string: String) -> String {
    string
        .replacingOccurrences(of: "\\W+", with: "-", options: .regularExpression)
        .replacingOccurrences(of: "^-|-$", with: "", options: .regularExpression)
}

enum SnapshotReferenceStorageError: Error, Equatable, LocalizedError {
    case invalidDirectory(String)
    case testTargetNotFound(module: String, filePath: String)

    var errorDescription: String? {
        switch self {
            case let .invalidDirectory(directory):
                "Reference storage directory '\(directory)' must be a non-empty relative path without '.' or '..' components."
            case let .testTargetNotFound(module, filePath):
                "Could not locate test target directory '\(module)' in source path '\(filePath)'. Use an explicit snapshot directory for custom source layouts."
        }
    }
}

func snapshotDirectoryURL(
    explicitPath: String?,
    referenceStorage: SnapshotTestingConfiguration.ReferenceStorage?,
    fileID: String,
    filePath: String,
    androidBaseURL: URL? = defaultAndroidSnapshotsBaseURL
) throws -> URL {
    if let explicitPath {
        return URL(fileURLWithPath: explicitPath, isDirectory: true)
    }

    let fileURL = URL(fileURLWithPath: filePath, isDirectory: false)
    let fileName = fileURL.deletingPathExtension().lastPathComponent
    guard let referenceStorage else {
        let baseURL = androidBaseURL ?? fileURL.deletingLastPathComponent()
        return baseURL
            .appendingPathComponent("__Snapshots__", isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: true)
    }

    switch referenceStorage {
        case let .directory(directory, relativeTo: .testTarget):
            let directoryComponents = try validatedRelativePathComponents(directory)
            let module = fileID.split(separator: "/", maxSplits: 1).first.map(String.init) ?? ""
            let sourceDirectory = fileURL.deletingLastPathComponent().standardizedFileURL
            guard !module.isEmpty,
                  let targetDirectory = nearestAncestor(named: module, from: sourceDirectory) else {
                throw SnapshotReferenceStorageError.testTargetNotFound(
                    module: module,
                    filePath: filePath
                )
            }

            let targetComponents = targetDirectory.pathComponents
            let sourceComponents = sourceDirectory.pathComponents
            let relativeSourceComponents = sourceComponents.dropFirst(targetComponents.count)
            var storageURL = androidBaseURL ?? targetDirectory
            for component in directoryComponents {
                storageURL.appendPathComponent(component, isDirectory: true)
            }
            for component in relativeSourceComponents {
                storageURL.appendPathComponent(component, isDirectory: true)
            }
            storageURL.appendPathComponent(fileName, isDirectory: true)
            return storageURL
    }
}

private func validatedRelativePathComponents(_ path: String) throws -> [String] {
    let isAbsolute = (path as NSString).isAbsolutePath
    let components = path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).map(String.init)
    guard !path.allSatisfy(\.isWhitespace),
          !isAbsolute,
          !components.isEmpty,
          components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
        throw SnapshotReferenceStorageError.invalidDirectory(path)
    }
    return components
}

private func nearestAncestor(named name: String, from directory: URL) -> URL? {
    var candidate = directory
    while true {
        if candidate.lastPathComponent == name {
            return candidate
        }
        let parent = candidate.deletingLastPathComponent()
        guard parent.path != candidate.path else {
            return nil
        }
        candidate = parent
    }
}

private let defaultAndroidSnapshotsBaseURL: URL? = {
    #if os(Android)
        // Android CI copies snapshot references beneath this staging directory.
        URL(fileURLWithPath: "/data/local/tmp/android-xctest", isDirectory: true)
    #else
        nil
    #endif
}()

func snapshotArtifactsDirectory(
    _ explicitPath: String? = nil,
    environmentPath: String? = ProcessInfo.processInfo.environment["SNAPSHOT_ARTIFACTS"]
) -> URL {
    let explicitPath = explicitPath.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
    let environmentPath = environmentPath.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
    let path = explicitPath ?? environmentPath ?? NSTemporaryDirectory()
    return URL(fileURLWithPath: path, isDirectory: true)
}

#if !os(Android) && !os(Linux) && !os(Windows)
    import UniformTypeIdentifiers

    func uniformTypeIdentifier(fromExtension pathExtension: String) -> String? {
        UTType(filenameExtension: pathExtension)?.identifier
    }
#endif

#if canImport(Testing)
    private func recordSwiftTestingAttachment(
        _ data: Data,
        named name: String,
        sourceLocation: SourceLocation
    ) {
        // NB: Xcode crashes if an attachment belongs to no test, as in a detached task.
        guard Test.current != nil else {
            return
        }
        Attachment.record(SnapshotAttachment(data: data), named: name, sourceLocation: sourceLocation)
    }

    private struct SnapshotAttachment: Attachable, Sendable {
        let data: Data

        borrowing func withUnsafeBytes<R>(
            for attachment: borrowing Attachment<Self>,
            _ body: (UnsafeRawBufferPointer) throws -> R
        ) throws -> R {
            try data.withUnsafeBytes { buffer in
                try body(buffer)
            }
        }
    }
#endif
