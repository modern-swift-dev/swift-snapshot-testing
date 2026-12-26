#if canImport(Testing)
    import Foundation
    @_spi(Internals) import SnapshotTesting
    import Testing

    extension BaseSuite {
        struct SnapshotsTraitTests {
            @MainActor @Test(arguments: ["first", "second"]) func `parameterized snapshot names`(argument: String) throws {
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: directory) }
                let options = SnapshotAssertionOptions(record: .missing, snapshotDirectory: directory.path)
                let hint = "Name each snapshot with 'named:'."

                let unnamed = verifySnapshot(of: argument, as: .lines, options: options)
                let named = verifySnapshot(of: argument, as: .lines, named: argument, options: options)

                #expect(try #require(unnamed).hasSuffix(hint))
                #expect(try !#require(named).contains(hint))
            }

            @Test(.snapshots(snapshotNaming: .testName)) func `snapshot naming`() {
                #expect(SnapshotTestingConfiguration.current?.snapshotNaming == .testName)
            }

            @Test(
                .snapshots(
                    referenceStorage: .directory("__Snapshots__", relativeTo: .testTarget)
                )
            ) func `reference storage`() {
                #expect(
                    SnapshotTestingConfiguration.current?.referenceStorage
                        == .directory("__Snapshots__", relativeTo: .testTarget)
                )
            }

            @Test(
                .snapshots(
                    locale: Locale(identifier: "fr_CA"),
                    timeZone: TimeZone(secondsFromGMT: 3600),
                    calendar: Calendar(identifier: .hebrew)
                )
            ) func `snapshot environment`() {
                #expect(SnapshotTestingConfiguration.current?.locale?.identifier == "fr_CA")
                #expect(SnapshotTestingConfiguration.current?.timeZone?.secondsFromGMT() == 3600)
                #expect(SnapshotTestingConfiguration.current?.calendar?.identifier == .hebrew)
            }

            @Test(.snapshots(diffTool: "ksdiff")) func `diff tool`() {
                #expect(
                    _diffTool(currentFilePath: "old.png", failedFilePath: "new.png")
                        == "ksdiff old.png new.png"
                )
            }

            @Suite(.snapshots(diffTool: "ksdiff")) struct OverrideDiffTool {
                @Test(.snapshots(diffTool: "difftool")) func `diff tool override`() {
                    #expect(
                        _diffTool(currentFilePath: "old.png", failedFilePath: "new.png")
                            == "difftool old.png new.png"
                    )
                }

                @Suite(.snapshots(record: .all)) struct OverrideRecord {
                    @Test func config() {
                        #expect(
                            _diffTool(currentFilePath: "old.png", failedFilePath: "new.png")
                                == "ksdiff old.png new.png"
                        )
                        #expect(_record == .all)
                    }

                    @Suite(.snapshots(record: .failed, diffTool: "diff")) struct OverrideDiffToolAndRecord {
                        @Test func config() {
                            #expect(
                                _diffTool(currentFilePath: "old.png", failedFilePath: "new.png")
                                    == "diff old.png new.png"
                            )
                            #expect(_record == .failed)
                        }
                    }
                }
            }
        }
    }
#endif
