#if canImport(Testing) && (os(macOS) || os(Linux))
    import Foundation

    /// A run of some of this target's Swift Testing tests in a process of its own.
    ///
    /// Use it for behavior that depends on the whole run, like repetitions, environment variables, and
    /// failures that belong to no test. The tests that it runs are fixtures, which are disabled in
    /// normal runs.
    struct ChildTestRun {
        let succeeded: Bool
        let output: String

        /// The directory given to the fixtures, or `nil` in a normal run.
        static let directory = ProcessInfo.processInfo.environment[directoryKey]
        private static let directoryKey = "SNAPSHOT_TESTING_CHILD_RUN_DIRECTORY"

        /// Whether this process was started in a way that can be repeated. Xcode's test host is not.
        static let isSupported = CommandLine.arguments.contains("--testing-library")

        /// Runs the tests that match a filter.
        init(
            filter: String,
            arguments: [String] = [],
            environment: [String: String] = [:],
            directory: TemporaryDirectory
        ) throws {
            let output = directory.url.appendingPathExtension("log")
            FileManager.default.createFile(atPath: output.path, contents: nil)
            defer { try? FileManager.default.removeItem(at: output) }
            let handle = try FileHandle(forWritingTo: output)
            defer { try? handle.close() }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
            process.arguments = Self.bundleArguments + ["--testing-library", "swift-testing", "--filter", filter] + arguments
            process.environment = ProcessInfo.processInfo.environment
                .merging(environment) { $1 }
                .merging([Self.directoryKey: directory.url.path]) { $1 }
            process.standardOutput = handle
            process.standardError = handle
            try process.run()
            process.waitUntilExit()

            self.succeeded = process.terminationStatus == 0
            self.output = try String(contentsOf: output, encoding: .utf8)
        }

        /// SwiftPM's test runner on macOS loads the tests from a bundle.
        private static var bundleArguments: [String] {
            let arguments = CommandLine.arguments
            guard let option = arguments.firstIndex(of: "--test-bundle-path"), option + 1 < arguments.count else {
                return []
            }
            return Array(arguments[option ... option + 1])
        }
    }
#endif
