import Foundation
import XCTest

// Deprecated after 1.18.9:

/// Asserts that a value matches a reference on disk, with the record mode given as a `Bool`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode.
@available(
    *, deprecated,
    message: "Use overload with 'record: SnapshotTestingConfiguration.Record?'"
)
@MainActor @_disfavoredOverload public func assertSnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    record recording: Bool? = nil,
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
        record: SnapshotTestingConfiguration.Record(recording),
        timeout: timeout,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

/// Asserts that a value matches one reference for each named strategy, with the record mode given
/// as a `Bool`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode.
@available(
    *, deprecated,
    message: "Use overload with 'record: SnapshotTestingConfiguration.Record?'"
)
@MainActor @_disfavoredOverload public func assertSnapshots<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [String: Snapshotting<Value, some Any>],
    record recording: Bool? = nil,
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
        record: SnapshotTestingConfiguration.Record(recording),
        timeout: timeout,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

/// Asserts that a value matches one reference for each strategy, with the record mode given as a
/// `Bool`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode.
@available(
    *, deprecated,
    message: "Use overload with 'record: SnapshotTestingConfiguration.Record?'"
)
@MainActor @_disfavoredOverload public func assertSnapshots<Value>(
    of value: @autoclosure () throws -> Value,
    as strategies: [Snapshotting<Value, some Any>],
    record recording: Bool? = nil,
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
        record: SnapshotTestingConfiguration.Record(recording),
        timeout: timeout,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

/// Verifies that a value matches a reference on disk, with the record mode given as a `Bool`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode. Returns a failure message, or `nil` if the value matches.
@available(
    *, deprecated,
    message: "Use overload with 'record: SnapshotTestingConfiguration.Record?'"
)
@MainActor @_disfavoredOverload public func verifySnapshot<Value>(
    of value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    record recording: Bool? = nil,
    snapshotDirectory: String? = nil,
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
        record: SnapshotTestingConfiguration.Record(recording),
        snapshotDirectory: snapshotDirectory,
        timeout: timeout,
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
    )
}

private extension SnapshotTestingConfiguration.Record {
    init?(_ recording: Bool?) {
        guard let recording else {
            return nil
        }
        self = recording ? .all : .missing
    }
}

// Deprecated after 1.11.1:

/// The older form of `assertSnapshot` that labels the value `matching:`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode. This overload does not forward the caller's file ID, so reference storage resolved
/// against the test target fails to find it.
@available(*, deprecated, renamed: "assertSnapshot(of:as:named:record:timeout:file:testName:line:)") @MainActor public func assertSnapshot<Value>(
    matching value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    record recording: Bool? = nil,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line
) {
    assertSnapshot(
        of: try value(),
        as: snapshotting,
        named: name,
        record: recording,
        timeout: timeout,
        file: file,
        testName: testName,
        line: line
    )
}

/// The older form of `assertSnapshots` for named strategies that labels the value `matching:`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode. This overload does not forward the caller's file ID, so reference storage resolved
/// against the test target fails to find it.
@available(
    *, deprecated, renamed: "assertSnapshots(of:as:named:record:timeout:file:testName:line:)"
) @MainActor public func assertSnapshots<Value>(
    matching value: @autoclosure () throws -> Value,
    as strategies: [String: Snapshotting<Value, some Any>],
    record recording: Bool? = nil,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line
) {
    assertSnapshots(
        of: try value(),
        as: strategies,
        record: recording,
        timeout: timeout,
        file: file,
        testName: testName,
        line: line
    )
}

/// The older form of `assertSnapshots` for a list of strategies that labels the value `matching:`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode. This overload does not forward the caller's file ID, so reference storage resolved
/// against the test target fails to find it.
@available(
    *, deprecated, renamed: "assertSnapshots(of:as:named:record:timeout:file:testName:line:)"
) @MainActor public func assertSnapshots<Value>(
    matching value: @autoclosure () throws -> Value,
    as strategies: [Snapshotting<Value, some Any>],
    record recording: Bool? = nil,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line
) {
    assertSnapshots(
        of: try value(),
        as: strategies,
        record: recording,
        timeout: timeout,
        file: file,
        testName: testName,
        line: line
    )
}

/// The older form of `verifySnapshot` that labels the value `matching:`.
///
/// `true` records every snapshot, `false` records only missing ones, and `nil` uses the configured
/// record mode. Returns a failure message, or `nil` if the value matches. This overload does not
/// forward the caller's file ID, so reference storage resolved against the test target fails to
/// find it.
@available(
    *, deprecated,
    renamed: "verifySnapshot(of:as:named:record:snapshotDirectory:timeout:file:testName:line:)"
) @MainActor public func verifySnapshot<Value>(
    matching value: @autoclosure () throws -> Value,
    as snapshotting: Snapshotting<Value, some Any>,
    named name: String? = nil,
    record recording: Bool? = nil,
    snapshotDirectory: String? = nil,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line
) -> String? {
    verifySnapshot(
        of: try value(),
        as: snapshotting,
        named: name,
        record: SnapshotTestingConfiguration.Record(recording),
        snapshotDirectory: snapshotDirectory,
        timeout: timeout,
        file: file,
        testName: testName,
        line: line
    )
}

/// The former name for test case classes. It is now `XCTestCase` itself.
@available(*, deprecated, renamed: "XCTestCase")
public typealias SnapshotTestCase = XCTestCase

/// The former name of `isRecording`. Reading returns whether the record mode records everything.
/// Setting `true` sets the global mode to record everything, and `false` to record only missing
/// snapshots.
@available(*, deprecated, renamed: "isRecording") public var record: Bool {
    get { isRecording }
    set { isRecording = newValue }
}
