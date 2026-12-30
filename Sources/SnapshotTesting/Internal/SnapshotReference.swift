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
    /// The position of the snapshot among those of one assertion with several strategies.
    var index = 0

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
    let name: SnapshotName
    /// The test name as it appears in the file name.
    let testName: String
    /// Advice for a failure, if other snapshots use this reference or could take its number.
    let hint: String?
    /// Why a missing reference must not be recorded, if the snapshot may need another one next time.
    let recordingProblem: String?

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
        if isSwiftTesting {
            XCTestStartObserver.noteSwiftTestingIsRunning()
        } else {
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
        var recordingProblem: String?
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
                        let number = counter.next(for: .unnamed(directory: directory.path, testName: testName))
                        claimedName = .unnamed(number: number)
                        components = ["\(number)"]
                        recordingProblem = problemWithRecording(
                            number: number, directory: directory.path, testName: testName, caller: caller
                        )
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
        if claimedName == .unnamed(number: nil), counter.next(for: .unnumbered(path: url.path)) > 1 {
            throw SnapshotError(
                """
                Multiple unnamed snapshots would use the same reference: \(url.path)
                Name additional snapshots with 'named:' or use snapshot naming '.numbered'.\
                \(isMissingTrait ? "\nIf the test is repeated, add the '.snapshots' trait to it or to its suite." : "")
                """
            )
        }
        let otherTest = try SnapshotClaim(testName: caller.testName, name: claimedName).claim(url)
        return SnapshotReference(
            url: url,
            name: name,
            testName: testName,
            hint: (name == .unnamed ? parameterizedTestHint : nil) ?? otherTest.map {
                """
                The test '\($0)' uses the same reference. If the snapshots should differ, name them with \
                'named:', or rename a test.
                """
            },
            recordingProblem: recordingProblem
        )
    }

    /// Where a failed snapshot is saved, which differs for every reference.
    func artifactURL(in directory: URL, caller: SnapshotCaller) -> URL {
        // NB: Use a hash that is the same in every run (FNV-1a), unlike `Hasher`.
        let hash = "\(caller.filePath)\n\(url.deletingLastPathComponent().path)".utf8
            .reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        let fileName = URL(fileURLWithPath: "\(caller.filePath)").deletingPathExtension().lastPathComponent
        return directory
            .appendingPathComponent("\(fileName)-\(String(hash, radix: 16))", isDirectory: true)
            .appendingPathComponent(url.lastPathComponent)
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

    /// Whether a snapshot of this run uses the file as its reference.
    @MainActor static func isClaimed(_ url: URL) -> Bool {
        claims[key(for: url).path] != nil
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

private var counter: File.Counter {
    #if canImport(Testing)
        if Test.current != nil {
            return File.counter ?? unscopedCounter
        }
    #endif
    return _counter
}

private let _counter = File.Counter()

// MARK: - Swift Testing without the trait

// NB: Swift Testing doesn't say when a test starts, which repetition is running, or which argument a
//     test case has. Only the trait's scope does, and it can't be applied from an assertion. Without
//     it, numbers are counted until the process ends. They are only right if every run takes the same
//     snapshots in the same order, so a reference that exists is always used, but a new one is only
//     recorded if nothing suggests another order.

private let unscopedCounter = File.Counter()

/// Whether this is a Swift Testing test without the `.snapshots` trait, or a detached task.
private var isMissingTrait: Bool {
    isSwiftTesting && File.counter == nil
}

/// Whether the arguments of a parameterized test surely run in their order.
///
/// Swift Testing tells a test only about its own `.serialized` trait, not about the one of its suite.
private var isSerializedTest: Bool {
    #if canImport(Testing)
        Test.current?.traits.contains { $0 is ParallelizationTrait } == true
    #else
        false
    #endif
}

/// Whether `swift test` was asked to repeat the tests. Xcode doesn't tell.
private let isRepetitionRequested = CommandLine.arguments.contains {
    $0.hasPrefix("--repetitions") || $0.hasPrefix("--maximum-repetitions")
}

/// Advice for unnamed snapshots of a parameterized test, whose arguments can get each other's reference.
private var parameterizedTestHint: String? {
    guard isParameterizedTest else {
        return nil
    }
    guard isMissingTrait else {
        return "Every argument of this parameterized test uses the same name. Name each snapshot with 'named:'."
    }
    return isSerializedTest ? nil : """
    The arguments of a parameterized test can run in any order, so this unnamed snapshot can get the \
    number of another argument. Name each snapshot after its argument with 'named:'. If every argument has \
    the same snapshot, add the '.snapshots' trait to the test or to its suite instead, so that they share \
    one reference. If the arguments must run in their order, add the '.serialized' trait to the test itself.
    """
}

/// Explains why the number of an unnamed snapshot may differ in the next run, if it may.
private func problemWithRecording(
    number: Int,
    directory: String,
    testName: String,
    caller: SnapshotCaller
) -> String? {
    guard isMissingTrait else {
        return nil
    }
    let isReachedAgain = counter.next(
        for: .assertion(
            file: "\(caller.filePath)",
            line: caller.line,
            column: caller.column,
            index: caller.index,
            testName: testName,
            test: currentTestID
        )
    ) > 1
    let numberInTest = counter.next(for: .unnamedInTest(directory: directory, testName: testName, test: currentTestID))
    if let parameterizedTestHint {
        return parameterizedTestHint
    }
    // NB: The arguments of a serialized test reach its assertions again, too.
    let isRepeated = isReachedAgain && (!isParameterizedTest || isRepetitionRequested)
    if isRepeated {
        _ = counter.next(for: .repeated(directory: directory, testName: testName))
    }
    let isOwnName = isNameOfCurrentTest(testName)
    if isOwnName, numberInTest != number {
        return """
        Another test with the name '\(testName)' took unnamed snapshots in this run, so their numbers depend on \
        which of the tests run. Name the snapshots with 'named:', or rename a test.
        """
    }
    // NB: The repetitions of one test also take the numbers of the others that share a name.
    if isRepeated || !isOwnName && counter.hasCounted(.repeated(directory: directory, testName: testName)) {
        return """
        A test took this snapshot, or one that shares its numbers, more than once in this run. Without the \
        '.snapshots' trait, a repeated test can't be told apart from a new snapshot in a loop. Add the trait \
        to the test or to its suite, for example '@Test(.snapshots)', or name the snapshot with 'named:', \
        which a detached task always needs. If a helper of your own takes the snapshot, let it pass on \
        'fileID', 'file', 'testName', 'line' and 'column'.
        """
    }
    return nil
}

/// Whether a snapshot carries the name of its test, and not one that a helper or another test shares.
private func isNameOfCurrentTest(_ testName: String) -> Bool {
    #if canImport(Testing)
        Test.current.map { sanitizePathComponent($0.name) } == testName
    #else
        false
    #endif
}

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
    /// Numbers the unnamed snapshots of one test case, in the scope of the `.snapshots` trait.
    @TaskLocal static var counter: Counter?

    final class Counter: @unchecked Sendable {
        fileprivate enum Key: Hashable {
            /// The unnamed snapshots that share a test name.
            case unnamed(directory: String, testName: String)
            /// Those of them that one test took.
            case unnamedInTest(directory: String, testName: String, test: String?)
            /// The unnamed snapshots that use a reference without a number.
            case unnumbered(path: String)
            /// Those of them that a test took again with the same assertion.
            case repeated(directory: String, testName: String)
            /// The snapshots that one test took with an assertion.
            case assertion(file: String, line: UInt, column: UInt, index: Int, testName: String, test: String?)
        }

        private var counts: [Key: Int] = [:]
        private let lock = NSLock()

        init() {}

        fileprivate func next(for key: Key) -> Int {
            lock.lock()
            defer { lock.unlock() }
            counts[key, default: 0] += 1
            return counts[key, default: 0]
        }

        fileprivate func hasCounted(_ key: Key) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return counts[key] != nil
        }

        func reset() {
            lock.lock()
            defer { lock.unlock() }
            counts.removeAll()
        }
    }
}
