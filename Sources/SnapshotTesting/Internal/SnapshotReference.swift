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

/// What a snapshot is called in the code.
enum SnapshotName: Hashable, Sendable {
    case named(String)
    case unnamed
    case preview(PreviewSnapshotName)

    init(_ name: String?) {
        self = name.map(Self.named) ?? .unnamed
    }
}

/// The name of a preview snapshot, which is only unique together with its provider and configuration.
struct PreviewSnapshotName: Hashable, Sendable, CustomStringConvertible {
    let provider: String
    let providerID: ObjectIdentifier
    let configuration: String?
    let name: String
    /// How many earlier snapshots of the provider have the same name.
    let duplicates: Int

    /// The parts of the reference file name after the test name.
    var components: [String] {
        [configuration, name].compactMap(\.self)
    }

    var description: String {
        "snapshot \"\(name)\" of \(provider)"
            + (configuration.map { " on \"\($0)\"" } ?? "")
            + (duplicates > 0 ? " (number \(duplicates + 1) with this name)" : "")
    }
}

/// The reference file that one snapshot is compared with.
struct SnapshotReference {
    let url: URL
    let pathExtension: String?
    let name: SnapshotName
    /// The test name as it appears in the file name.
    let testName: String
    /// Advice for a failure, if other snapshots use this reference.
    let hint: String?

    /// Finds the reference of the next snapshot, and claims it for this snapshot.
    ///
    /// Unnamed snapshots are numbered in the order of these calls, so call it before anything that can
    /// fail.
    @MainActor static func reserve(
        naming name: SnapshotName,
        pathExtension: String?,
        options: SnapshotAssertionOptions,
        caller: SnapshotCaller
    ) throws -> SnapshotReference {
        if !isSwiftTesting {
            CleanCounterBetweenTestCases.registerIfNeeded()
        }

        let directory = try snapshotDirectoryURL(
            explicitPath: options.snapshotDirectory,
            referenceStorage: SnapshotTestingConfiguration.current?.referenceStorage,
            fileID: "\(caller.fileID)",
            filePath: URL(fileURLWithPath: "\(caller.filePath)", isDirectory: false).path
        )
        let testName = sanitizePathComponent(caller.testName)
        let claimedName: SnapshotClaim.Name
        let components: [String]
        switch name {
            case let .named(name):
                claimedName = .named(name)
                components = [name]
            case let .preview(name):
                claimedName = .preview(name)
                components = name.components
            case .unnamed:
                switch SnapshotTestingConfiguration.current?.snapshotNaming ?? .numbered {
                    case .numbered:
                        let number = counter.next(for: directory.appendingPathComponent(testName).absoluteString)
                        claimedName = .unnamed(number: number)
                        components = ["\(number)"]
                    case .testName:
                        claimedName = .unnamed(number: nil)
                        components = []
                }
        }

        var url = directory.appendingPathComponent(
            ([testName] + components.map(sanitizePathComponent)).joined(separator: ".")
        )
        if let pathExtension {
            url = url.appendingPathExtension(pathExtension)
        }
        if claimedName == .unnamed(number: nil), counter.next(for: "unnumbered:\(url.absoluteString)") > 1 {
            throw SnapshotError(
                """
                Multiple unnamed snapshots would use the same reference: \(url.path)
                Name additional snapshots with 'named:' or use snapshot naming '.numbered'.
                """
            )
        }
        let otherTest = try SnapshotClaim(testName: caller.testName, name: claimedName).claim(url)
        return SnapshotReference(
            url: url,
            pathExtension: pathExtension,
            name: name,
            testName: testName,
            hint: (name == .unnamed ? parameterizedTestHint : nil) ?? otherTest.map {
                """
                The test '\($0)' uses the same reference. If the snapshots should differ, name them with \
                'named:', or rename a test.
                """
            }
        )
    }

    /// Adds the reference to the failure of a preview snapshot, as one assertion takes many of them.
    func describe(_ failure: String?) -> String? {
        guard let failure, case .preview = name else {
            return failure
        }
        return "\(failure)\n\nReference: \(url.lastPathComponent)"
    }
}

/// The one snapshot that uses a reference during this run.
///
/// Names lose their punctuation in file names, so different names can lead to the same file. Taking
/// the same snapshot again, for example when a test is repeated, makes the same claim. So do two tests
/// that use one name.
struct SnapshotClaim: Hashable, CustomStringConvertible {
    enum Name: Hashable {
        case named(String)
        /// The number is `nil` if only the test name is used.
        case unnamed(number: Int?)
        case preview(PreviewSnapshotName)
    }

    private let testName: String
    private let name: Name

    @MainActor private static var claims: [String: (claim: SnapshotClaim, test: String?)] = [:]

    /// - Parameter testName: The name of the test. An empty argument list and the backticks of a raw
    ///   identifier are left out, because a name that is passed on purpose can lack them.
    init(testName: String, name: Name) {
        self.testName = (testName.hasSuffix("()") ? String(testName.dropLast(2)) : testName)
            .trimmingCharacters(in: CharacterSet(charactersIn: "`"))
        self.name = name
    }

    /// Identifies a reference file, however its path is written.
    private static func key(for url: URL) -> (path: String, ignoresCase: Bool) {
        // NB: The first snapshot creates the directory, so only its ancestors can be symbolic links.
        var ancestor = url.deletingLastPathComponent()
        var missingComponents = [url.lastPathComponent]
        while !FileManager.default.fileExists(atPath: ancestor.path), ancestor.pathComponents.count > 1 {
            missingComponents.insert(ancestor.lastPathComponent, at: 0)
            ancestor.deleteLastPathComponent()
        }
        let ignoresCase = ignoresCase(at: ancestor)
        let path = missingComponents.reduce(ancestor.resolvingSymlinksInPath()) { $0.appendingPathComponent($1) }.path
        return (ignoresCase ? path.lowercased() : path, ignoresCase)
    }

    /// Claims a reference file, or throws an error if a different snapshot has claimed it.
    ///
    /// - Returns: The other test that made the same claim last, if there is one.
    @MainActor func claim(_ url: URL) throws -> String? {
        let (key, ignoresCase) = Self.key(for: url)
        let earlier = Self.claims[key]
        guard let other = earlier?.claim, other != self else {
            Self.claims[key] = (self, currentTestID)
            return earlier?.test == currentTestID ? nil : earlier?.test
        }
        throw SnapshotError(
            """
            Two different snapshots use the same reference: \(url.path)

              • \(other)
              • \(self)

            File names leave out punctuation\(ignoresCase ? ", and this volume ignores case" : ""). \
            Rename a snapshot or a test, so that the file names differ.
            """
        )
    }

    var description: String {
        let snapshot = switch name {
            case let .named(name):
                "snapshot \"\(name)\""
            case let .unnamed(number):
                "unnamed snapshot" + (number.map { " \($0)" } ?? "")
            case let .preview(name):
                "\(name)"
        }
        return "\(snapshot) in test \"\(testName)\""
    }

    /// Whether file names that differ only in case mean the same file.
    private static func ignoresCase(at directory: URL) -> Bool {
        #if canImport(Darwin)
            let values = try? directory.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
            return values?.volumeSupportsCaseSensitiveNames != true
        #elseif os(Windows)
            true
        #else
            false
        #endif
    }
}

/// The suites and the name of the current Swift Testing test.
private var currentTestID: String? {
    #if canImport(Testing)
        Test.current?.id.nameComponents.joined(separator: "/")
    #else
        nil
    #endif
}

/// Advice for unnamed snapshots of a parameterized test, which share their references.
private var parameterizedTestHint: String? {
    isParameterizedTest
        ? "Every argument of this parameterized test uses the same name. Name each snapshot with 'named:'."
        : nil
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
