#if canImport(SwiftUI) && !os(watchOS)
    import SnapshotPreviews
    import SnapshotTesting
    import SwiftUI
    import XCTest

    /// Preview snapshots whose names lead to the same reference file.
    @MainActor final class PreviewCollisionTests: XCTestCase {
        private var directory: TemporaryDirectory!

        override func setUp() async throws {
            directory = try TemporaryDirectory()
        }

        override func tearDown() async throws {
            directory.remove()
        }

        func testNamesThatDifferOnlyInPunctuation() throws {
            let failures = failures {
                assertSnapshots(of: PunctuationProvider.self, assertionOptions: options(), testName: "t")
            }

            XCTAssertEqual(failures.count, 2)
            XCTAssertTrue((failures.first ?? "").contains("Automatically recorded snapshot"))
            XCTAssertTrue((failures.last ?? "").contains("snapshot \"a b\" of PunctuationProvider"))
            XCTAssertTrue((failures.last ?? "").contains("snapshot \"a-b\" of PunctuationProvider"))
            XCTAssertEqual(try references(), ["t.a-b.png"])
        }

        func testEqualNamesInOneProvider() {
            let failures = failures {
                assertSnapshots(of: DuplicateProvider.self, assertionOptions: options(), testName: "t")
            }

            XCTAssertEqual(failures.count, 2)
            XCTAssertTrue((failures.last ?? "").contains("Two different snapshots use the same reference:"))
        }

        func testEqualNamesInTwoProviders() {
            let failures = failures {
                assertSnapshots(of: FirstProvider.self, assertionOptions: options(), testName: "t")
                assertSnapshots(of: SecondProvider.self, assertionOptions: options(), testName: "t")
            }

            XCTAssertEqual(failures.count, 2)
            XCTAssertTrue((failures.last ?? "").contains("snapshot \"view\" of FirstProvider"))
            XCTAssertTrue((failures.last ?? "").contains("snapshot \"view\" of SecondProvider"))
        }

        func testRepeatedProvider() {
            let failures = failures {
                for _ in 1 ... 3 {
                    assertSnapshots(of: FirstProvider.self, assertionOptions: options(), testName: "t")
                }
            }

            XCTAssertEqual(failures.count, 1)
            XCTAssertTrue((failures.first ?? "").contains("Automatically recorded snapshot"))
        }

        #if os(iOS) || os(tvOS)
            private let configurations = [
                NamedViewImageConfig(name: "small", device: ViewImageConfig(size: .init(width: 10, height: 10)))
            ]

            func testMatrixFailuresNameTheReference() {
                for record in [SnapshotTestingConfiguration.Record.never, .missing] {
                    let failures = failures {
                        assertSnapshots(
                            of: FirstProvider.self,
                            configurations: configurations,
                            assertionOptions: options(record: record),
                            testName: "t"
                        )
                    }

                    XCTAssertEqual(failures.count, 1)
                    XCTAssertTrue((failures.first ?? "").contains("Reference: t.small.view.png"))
                }
            }

            func testMatrixNamesThatDifferOnlyInPunctuation() throws {
                let failures = failures {
                    assertSnapshots(
                        of: PunctuationProvider.self,
                        configurations: configurations,
                        assertionOptions: options(),
                        testName: "t"
                    )
                }

                XCTAssertEqual(failures.count, 2)
                XCTAssertTrue((failures.last ?? "").contains("snapshot \"a b\" of PunctuationProvider on \"small\""))
                XCTAssertTrue((failures.last ?? "").contains("snapshot \"a-b\" of PunctuationProvider on \"small\""))
                XCTAssertEqual(try references(), ["t.small.a-b.png"])
            }

            func testMatrixNamesThatDifferOnlyInCase() throws {
                let ignoresCase = try directory.ignoresCase()

                let failures = failures {
                    assertSnapshots(
                        of: CaseProvider.self,
                        configurations: configurations,
                        assertionOptions: options(),
                        testName: "t"
                    )
                }

                XCTAssertEqual(failures.count, 2)
                XCTAssertEqual(
                    (failures.last ?? "").contains("Two different snapshots use the same reference:"), ignoresCase
                )
            }

            func testRepeatedMatrixWithTestNameSnapshotNaming() {
                let failures = failures {
                    withSnapshotTesting(snapshotNaming: .testName) {
                        for _ in 1 ... 2 {
                            assertSnapshots(
                                of: FirstProvider.self,
                                configurations: configurations,
                                assertionOptions: options(),
                                testName: "t"
                            )
                        }
                    }
                }

                XCTAssertEqual(failures.count, 1)
                XCTAssertTrue((failures.first ?? "").contains("Automatically recorded snapshot"))
            }
        #endif

        private func options(record: SnapshotTestingConfiguration.Record = .missing) -> SnapshotAssertionOptions {
            SnapshotAssertionOptions(record: record, snapshotDirectory: directory.url.path)
        }

        private func references() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: directory.url.path).sorted()
        }

        /// The messages of the failures recorded by the operation.
        private func failures(in operation: () -> Void) -> [String] {
            let options = XCTExpectedFailure.Options()
            options.isStrict = false
            var failures: [String] = []
            options.issueMatcher = { issue in
                failures.append(issue.compactDescription)
                return true
            }
            XCTExpectFailure("The assertions fail on purpose.", options: options, failingBlock: operation)
            return failures
        }
    }

    private func square(_ name: String) -> PreviewSnapshot {
        PreviewSnapshot(name, layout: .fixed(width: 10, height: 10)) { Color.red }
    }

    @MainActor private enum PunctuationProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            [square("a b"), square("a-b")]
        }
    }

    @MainActor private enum CaseProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            [square("view"), square("View")]
        }
    }

    @MainActor private enum DuplicateProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            [square("view"), square("view")]
        }
    }

    @MainActor private enum FirstProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            [square("view")]
        }
    }

    @MainActor private enum SecondProvider: SnapshotProvider {
        static var snapshots: [PreviewSnapshot] {
            [square("view")]
        }
    }
#endif
