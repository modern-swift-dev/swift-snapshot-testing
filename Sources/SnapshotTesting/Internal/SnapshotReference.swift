import Foundation
import XCTest

#if canImport(Testing)
    import Testing
#endif

/// The assertion that takes a snapshot.
struct SnapshotCaller {
    let fileID: StaticString
    let filePath: StaticString
    let testName: String
    let line: UInt
    let column: UInt

    #if canImport(Testing)
        var sourceLocation: SourceLocation {
            SourceLocation(
                fileID: fileID.description,
                filePath: filePath.description,
                line: Int(line),
                column: Int(column)
            )
        }
    #endif
}

/// The reference file that one snapshot is compared with.
struct SnapshotReference {
    let url: URL
    let pathExtension: String?
    /// The name given to the snapshot, or `nil` if it is unnamed.
    let name: String?
    /// The test name as it appears in the file name.
    let testName: String
    /// Whether every argument of a parameterized test uses this reference.
    let isShared: Bool

    /// Finds the reference of the next snapshot.
    ///
    /// Unnamed snapshots are numbered in the order of these calls, so call it before anything that can
    /// fail.
    @MainActor static func reserve(
        named name: String?,
        pathExtension: String?,
        options: SnapshotAssertionOptions,
        caller: SnapshotCaller
    ) throws -> SnapshotReference {
        #if canImport(Testing)
            if Test.current == nil {
                CleanCounterBetweenTestCases.registerIfNeeded()
            }
        #else
            CleanCounterBetweenTestCases.registerIfNeeded()
        #endif

        let directory = try snapshotDirectoryURL(
            explicitPath: options.snapshotDirectory,
            referenceStorage: SnapshotTestingConfiguration.current?.referenceStorage,
            fileID: "\(caller.fileID)",
            filePath: URL(fileURLWithPath: "\(caller.filePath)", isDirectory: false).path
        )
        let testName = sanitizePathComponent(caller.testName)
        let snapshotNaming = SnapshotTestingConfiguration.current?.snapshotNaming ?? .numbered
        let pathComponent: String
        if let components = SegmentedSnapshotName.components {
            pathComponent = ([testName] + components.map(sanitizePathComponent)).joined(separator: ".")
        } else if let name {
            pathComponent = "\(testName).\(sanitizePathComponent(name))"
        } else {
            let identifier = snapshotNaming == .numbered
                ? ".\(counter.next(for: directory.appendingPathComponent(testName).absoluteString))"
                : ""
            pathComponent = "\(testName)\(identifier)"
        }

        var url = directory.appendingPathComponent(pathComponent)
        if let pathExtension {
            url = url.appendingPathExtension(pathExtension)
        }
        if name == nil, snapshotNaming == .testName, counter.next(for: "unnumbered:\(url.absoluteString)") > 1 {
            throw SnapshotError(
                """
                Multiple unnamed snapshots would use the same reference: \(url.path)
                Name additional snapshots with 'named:' or use snapshot naming '.numbered'.
                """
            )
        }
        return SnapshotReference(
            url: url,
            pathExtension: pathExtension,
            name: name,
            testName: testName,
            isShared: name == nil && SegmentedSnapshotName.components == nil && isParameterizedTest
        )
    }
}

private var counter: File.Counter {
    #if canImport(Testing)
        if Test.current != nil {
            File.counter
        } else {
            _counter
        }
    #else
        _counter
    #endif
}

private let _counter = File.Counter()

/// We need to clean counter between tests executions in order to support test-iterations.
private class CleanCounterBetweenTestCases: NSObject, XCTestObservation {
    @MainActor private static var registered = false

    @MainActor static func registerIfNeeded() {
        guard !registered else {
            return
        }
        defer { registered = true }
        XCTestObservationCenter.shared.addTestObserver(CleanCounterBetweenTestCases())
    }

    func testCaseDidFinish(_ testCase: XCTestCase) {
        _counter.reset()
    }
}

enum File {
    @TaskLocal static var counter = Counter()

    final class Counter: @unchecked Sendable {
        private var counts: [String: Int] = [:]
        private let lock = NSLock()

        init() {}

        func next(for key: String) -> Int {
            lock.lock()
            defer { lock.unlock() }
            counts[key, default: 0] += 1
            return counts[key, default: 0]
        }

        func reset() {
            lock.lock()
            defer { lock.unlock() }
            counts.removeAll()
        }
    }
}
