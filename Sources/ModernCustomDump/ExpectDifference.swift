import Foundation
import IssueReporting

/// Expects that a value has a set of changes.
///
/// This function evaluates a given expression before and after a given operation and then compares
/// the results. The comparison is done by invoking the `changes` closure with a mutable version of
/// the initial value, and then asserting that the modifications made match the final value using
/// ``expectNoDifference(_:_:_:fileID:filePath:line:column:)``.
///
/// For example, given a very simple counter structure, we can write a test against its incrementing
/// functionality:
/// ```swift
/// struct Counter: Equatable {
///   var count = 0
///   var isOdd = false
///   mutating func increment() {
///     self.count += 1
///     self.isOdd.toggle()
///   }
/// }
///
/// var counter = Counter()
/// expectDifference(counter) {
///   counter.increment()
/// } changes: {
///   $0.count = 1
///   $0.isOdd = true
/// }
/// ```
///
/// If the `changes` does not exhaustively describe all changed fields, the assertion will fail.
///
/// To write a "non-exhaustive" assertion against a value, perform the mutating work up front, and
/// describe just the fields you want to assert against in the `changes` closure:
///
/// ```swift
/// counter.increment()
/// expectDifference(counter) {
///   $0.count = 1
///   // Don't need to further describe how `isOdd` has changed
/// }
/// ```
///
/// ## Classes
///
/// The value must be a copy that `changes` can modify, so this function does not support classes: a
/// copy of a reference is the same object. It reports an issue for an object, without running
/// `operation` or `changes`. Compare a struct with the values of the object instead.
///
/// It can't detect an object inside a struct, an enum, or a collection. A property of such an object
/// that you modify in `changes` also changes in the value under test, so the expectation passes
/// although it is wrong. Assign a new object in `changes` instead.
///
/// - Parameters:
///   - expression: An expression that is evaluated before and after `operation`, and then compared.
///   - message: An optional description of a failure.
///   - operation: An optional operation that is performed in between an initial and final
///     evaluation of `operation`. By omitting this operation, you can write a "non-exhaustive"
///     assertion against an already-changed value by describing just the fields you want to assert
///     against in the `changes` closure.
///   - updateExpectingResult: A closure that asserts how the expression changed by supplying a
///     mutable version of the initial value. This value must be modified to match the final value.
///   - fileID: The file ID where the failure occurs. The default is the file ID of the test case
///     where you call this function.
///   - filePath: The file path where the failure occurs. The default is the file path of the test
///     case where you call this function.
///   - line: The line number where the failure occurs. The default is the line number where you
///     call this function.
///   - column: The column where the failure occurs. The default is the column where you call this
///     function.
public func expectDifference<T: Equatable>(
    _ expression: @autoclosure () throws -> T,
    _ message: @autoclosure () -> String? = nil,
    operation: (() throws -> Void)? = nil,
    changes updateExpectingResult: (inout T) throws -> Void,
    fileID: StaticString = #fileID,
    filePath: StaticString = #filePath,
    line: UInt = #line,
    column: UInt = #column
) {
    do {
        let original = try expression()
        guard !isObject(original) else {
            reportObjectIssue(
                original,
                message: message(),
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
            return
        }
        try operation?()
        var expected = original
        try updateExpectingResult(&expected)
        let actual = try expression()
        expectDifferenceHelp(
            original: original,
            expected: expected,
            actual: actual,
            isExhaustive: operation != nil,
            message: expected != actual || operation != nil ? message() : nil,
            fileID: fileID,
            filePath: filePath,
            line: line,
            column: column
        )
    } catch {
        reportIssue(error, fileID: fileID, filePath: filePath, line: line, column: column)
    }
}

/// Expects that a value has a set of changes.
///
/// An async version of
/// ``expectDifference(_:_:operation:changes:fileID:filePath:line:column:)-8wdc1``.
public nonisolated(nonsending) func expectDifference<T: Equatable>(
    _ expression: @autoclosure () throws -> T,
    _ message: @autoclosure () -> String? = nil,
    operation: () async throws -> Void,
    changes updateExpectingResult: (inout T) throws -> Void,
    fileID: StaticString = #fileID,
    filePath: StaticString = #filePath,
    line: UInt = #line,
    column: UInt = #column
) async {
    do {
        let original = try expression()
        guard !isObject(original) else {
            reportObjectIssue(
                original,
                message: message(),
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
            return
        }
        try await operation()
        var expected = original
        try updateExpectingResult(&expected)
        let actual = try expression()
        expectDifferenceHelp(
            original: original,
            expected: expected,
            actual: actual,
            isExhaustive: true,
            message: expected != actual ? message() : nil,
            fileID: fileID,
            filePath: filePath,
            line: line,
            column: column
        )
    } catch {
        reportIssue(error, fileID: fileID, filePath: filePath, line: line, column: column)
    }
}

/// Whether the value is a class instance, also inside an optional.
private func isObject(_ value: Any) -> Bool {
    let mirror = Mirror(reflecting: value)
    if mirror.displayStyle == .optional, let wrapped = mirror.children.first?.value {
        return isObject(wrapped)
    }
    return type(of: value) is AnyClass
}

private func reportObjectIssue(
    _ object: Any,
    message: String?,
    fileID: StaticString,
    filePath: StaticString,
    line: UInt,
    column: UInt
) {
    reportIssue(
        """
        \(message?.appending(" - ") ?? "")\
        expectDifference does not support classes, but \(typeName(type(of: object))) is a class. The \
        expected changes would modify the object under test instead of a copy, so the check would \
        prove nothing. Compare a struct with the values of the object instead.
        """,
        fileID: fileID,
        filePath: filePath,
        line: line,
        column: column
    )
}

private func expectDifferenceHelp<T: Equatable>(
    original: T,
    expected: T,
    actual: T,
    isExhaustive: Bool,
    message: String?,
    fileID: StaticString = #fileID,
    filePath: StaticString = #filePath,
    line: UInt = #line,
    column: UInt = #column
) {
    guard expected != actual else {
        if isExhaustive, original == actual {
            reportIssue(
                """
                \(message?.appending(" - ") ?? "")No difference detected after applying changes.
                """,
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
        }
        return
    }
    let format = DiffFormat.proportional
    guard let difference = diff(expected, actual, format: format) else {
        reportIssue(
            """
            \(message?.appending(" - ") ?? "")\
            ("\(expected)" is not equal to ("\(actual)"), but no difference was detected.
            """,
            fileID: fileID,
            filePath: filePath,
            line: line,
            column: column
        )
        return
    }
    reportIssue(
        """
        \(message?.appending(" - ") ?? "")Difference: …

        \(difference.indenting(by: 2))

        (Expected: \(format.first), Actual: \(format.second))
        """,
        fileID: fileID,
        filePath: filePath,
        line: line,
        column: column
    )
}
