import XCTest

#if canImport(Testing)
    import Testing
#endif

/// Whether a Swift Testing test is running, even if a detached task hides it.
var isSwiftTesting: Bool {
    #if canImport(Testing)
        Test.current != nil || isSwiftTestingProcess || XCTestStartObserver.isSwiftTestingRunning
    #else
        false
    #endif
}

/// Whether SwiftPM started this process for Swift Testing. It runs XCTest tests in another process.
private let isSwiftTestingProcess: Bool = {
    let arguments = CommandLine.arguments
    guard let option = arguments.firstIndex(of: "--testing-library") else {
        return false
    }
    return arguments.dropFirst(option + 1).first == "swift-testing"
}()

/// Remembers that Swift Testing runs tests, until XCTest starts a test case.
///
/// Xcode runs the tests of both libraries in one process. There, an asynchronous XCTest test looks the
/// same as a detached task of a Swift Testing test.
final class XCTestStartObserver: NSObject, XCTestObservation {
    private static let state = LockIsolated(false)
    @MainActor private static var isRegistered = false

    static var isSwiftTestingRunning: Bool {
        state.withLock { $0 }
    }

    @MainActor static func noteSwiftTestingIsRunning() {
        if !isRegistered {
            isRegistered = true
            XCTestObservationCenter.shared.addTestObserver(XCTestStartObserver())
        }
        state.withLock { $0 = true }
    }

    func testCaseWillStart(_ testCase: XCTestCase) {
        Self.state.withLock { $0 = false }
    }
}

var isParameterizedTest: Bool {
    #if canImport(Testing)
        Test.Case.current?.isParameterized == true
    #else
        false
    #endif
}

@_spi(Internals) public func recordIssue(
    _ message: @autoclosure () -> String,
    fileID: StaticString,
    filePath: StaticString,
    line: UInt,
    column: UInt
) {
    #if canImport(Testing)
        if isSwiftTesting {
            Issue.record(
                Comment(rawValue: message()),
                sourceLocation: SourceLocation(
                    fileID: fileID.description,
                    filePath: filePath.description,
                    line: Int(line),
                    column: Int(column)
                )
            )
        } else {
            XCTFail(message(), file: filePath, line: line)
        }
    #else
        XCTFail(message(), file: filePath, line: line)
    #endif
}
