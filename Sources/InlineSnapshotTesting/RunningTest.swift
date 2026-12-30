import Foundation
import XCTest

#if canImport(Testing)
    import Testing
#endif

/// A test function and the types that it can be declared in.
///
/// Two tests in a file can have the same function name, so the type tells which one recorded a snapshot.
@_spi(Internals) public struct RunningTest: Sendable {
    private let function: String
    private let types: [[String]]

    /// A test that XCTest runs. A subclass inherits tests, so the superclasses can also declare it.
    public init(_ testCase: XCTestCase) {
        // NB: The name is '-[FooTests testFoo]' or, on Linux, 'FooTests.testFoo'.
        let method = testCase.name.split { " .]".contains($0) }.last ?? ""
        self.function = "\(method)()"

        var types: [[String]] = []
        var mirror: Mirror? = Mirror(reflecting: testCase)
        while let type = mirror?.subjectType, type != XCTestCase.self {
            // NB: The name is 'Module.Outer.FooTests'. A private type has '(unknown context at …)' in it.
            types.append(
                String(reflecting: type).split(separator: ".").dropFirst()
                    .filter { !$0.hasPrefix("(") }
                    .map(\.withoutBackticks)
            )
            mirror = mirror?.superclassMirror
        }
        self.types = types
    }

    #if canImport(Testing)
        /// A test that Swift Testing runs.
        public init(_ test: Test) {
            self.function = test.name.withoutBackticks

            // NB: The suite is only in the test's ID, as in 'Module.Outer/FooTests/testFoo()/File.swift:1:2'.
            let id = "\(test.id)"
            if let name = id.range(of: "\(test.name)/", options: .backwards), let module = id.firstIndex(of: ".") {
                let suite = id[..<name.lowerBound].dropFirst(id.distance(from: id.startIndex, to: module) + 1)
                self.types = [suite.split(separator: "/").map(\.withoutBackticks)]
            } else {
                self.types = []
            }
        }
    #endif

    /// The running test, or `nil` if XCTest runs it.
    static var current: RunningTest? {
        #if canImport(Testing)
            Test.current.map(RunningTest.init)
        #else
            nil
        #endif
    }

    /// The types that can declare a function, from the outermost type to the innermost one.
    ///
    /// The result is empty if the function is not the test itself. A helper can be in any type.
    public func types(declaring function: String) -> [[String]] {
        function == self.function ? types : []
    }
}

private extension StringProtocol {
    var withoutBackticks: String {
        String(filter { $0 != "`" })
    }
}

/// Adds the running test to the recordings of XCTest.
///
/// XCTest only tells which test runs when it starts or ends, and the first assertion of a process
/// already runs in a test.
final class InlineSnapshotTestObserver: NSObject, XCTestObservation {
    func testCaseDidFinish(_ testCase: XCTestCase) {
        addRunningTest(RunningTest(testCase))
    }
}

/// Adds a test to the recordings that were made since the previous test.
@_spi(Internals) public func addRunningTest(_ test: RunningTest) {
    inlineSnapshotState.withLock { state in
        for file in Array(state.keys) {
            for index in state[file, default: []].indices.reversed() {
                guard let recording = state[file]?[index], recording.enclosingTypes == nil else {
                    break
                }
                state[file]?[index].enclosingTypes = test.types(declaring: recording.function)
            }
        }
    }
}
