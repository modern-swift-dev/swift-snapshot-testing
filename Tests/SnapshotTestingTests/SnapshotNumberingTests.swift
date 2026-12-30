#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing

    extension BaseSuite {
        /// Unnamed snapshots keep their numbers, whatever happens to the snapshots before them.
        @MainActor struct SnapshotNumberingTests {
            enum Failure: CaseIterable {
                case error
                case timeout
            }

            @Test(arguments: Failure.allCases) func `synchronous failure in missing mode`(failure: Failure) throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                let options = options(record: .missing, directory: directory)

                let first = verifySnapshot(
                    of: try value(for: failure), as: strategy(for: failure), options: options, testName: "t"
                )
                let second = verifySnapshot(of: "B", as: .lines, options: options, testName: "t")

                #expect(first?.hasPrefix(message(for: failure)) == true)
                #expect(second?.contains("Automatically recorded snapshot") == true)
                #expect(try directory.files() == ["t.2.txt": "B"])
            }

            @Test(arguments: Failure.allCases) func `asynchronous failure in missing mode`(failure: Failure) async throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                let options = options(record: .missing, directory: directory)

                let first = await verifySnapshotAsync(
                    of: try value(for: failure), as: strategy(for: failure), options: options, testName: "t"
                )
                let second = await verifySnapshotAsync(of: "B", as: .lines, options: options, testName: "t")

                #expect(first?.hasPrefix(message(for: failure)) == true)
                #expect(second?.contains("Automatically recorded snapshot") == true)
                #expect(try directory.files() == ["t.2.txt": "B"])
            }

            @Test(arguments: Failure.allCases) func `synchronous failure in failed mode`(failure: Failure) throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "t.1.txt")
                try directory.write("B", to: "t.2.txt")
                let options = options(record: .failed, directory: directory)

                let first = verifySnapshot(
                    of: try value(for: failure), as: strategy(for: failure), options: options, testName: "t"
                )
                let second = verifySnapshot(of: "B", as: .lines, options: options, testName: "t")

                #expect(first?.hasPrefix(message(for: failure)) == true)
                #expect(second == nil)
                #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B"])
            }

            @Test(arguments: Failure.allCases) func `asynchronous failure in failed mode`(failure: Failure) async throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                try directory.write("A", to: "t.1.txt")
                try directory.write("B", to: "t.2.txt")
                let options = options(record: .failed, directory: directory)

                let first = await verifySnapshotAsync(
                    of: try value(for: failure), as: strategy(for: failure), options: options, testName: "t"
                )
                let second = await verifySnapshotAsync(of: "B", as: .lines, options: options, testName: "t")

                #expect(first?.hasPrefix(message(for: failure)) == true)
                #expect(second == nil)
                #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B"])
            }

            @Test func `synchronous and asynchronous assertions share one order`() async throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                let options = options(record: .missing, directory: directory)

                _ = verifySnapshot(of: "A", as: .lines, options: options, testName: "t")
                _ = await verifySnapshotAsync(of: "B", as: .lines, options: options, testName: "t")
                _ = verifySnapshot(of: "C", as: .lines, options: options, testName: "t")

                #expect(try directory.files() == ["t.1.txt": "A", "t.2.txt": "B", "t.3.txt": "C"])
            }

            @Test func `options apply while the value is created`() async throws {
                let directory = try TemporaryDirectory()
                defer { directory.remove() }
                var failures: [String?] = []
                func value() -> String {
                    // NB: Takes the record mode from the assertion around it.
                    failures.append(
                        verifySnapshot(
                            of: "A", as: .lines, named: "inner", options: .init(snapshotDirectory: directory.url.path)
                        )
                    )
                    return "A"
                }
                let options = options(record: .never, directory: directory)

                _ = verifySnapshot(of: value(), as: .lines, options: options, testName: "t")
                _ = await verifySnapshotAsync(of: value(), as: .lines, options: options, testName: "t")

                #expect(failures.count == 2)
                #expect(failures.allSatisfy { $0?.contains("recording is disabled") == true })
                #expect(try directory.files().isEmpty)
            }

            private struct ExpectedError: Error {}

            private func value(for failure: Failure) throws -> String {
                switch failure {
                    case .error:
                        throw ExpectedError()
                    case .timeout:
                        "A"
                }
            }

            private func strategy(for failure: Failure) -> Snapshotting<String, String> {
                switch failure {
                    case .error:
                        .lines
                    case .timeout:
                        // NB: Never calls back.
                        Snapshotting(pathExtension: "txt", diffing: .lines, asyncSnapshot: { _ in Async { _ in } })
                }
            }

            private func message(for failure: Failure) -> String {
                switch failure {
                    case .error:
                        "Threw error: ExpectedError()"
                    case .timeout:
                        "Exceeded timeout of 0.1 seconds"
                }
            }

            private func options(
                record: SnapshotTestingConfiguration.Record,
                directory: TemporaryDirectory
            ) -> SnapshotAssertionOptions {
                SnapshotAssertionOptions(record: record, snapshotDirectory: directory.url.path, timeout: 0.1)
            }
        }
    }
#endif
