#if canImport(Testing)
    import Foundation
    @_spi(Internals) import InlineSnapshotTesting
    @_spi(Internals) import SnapshotTesting
    import Testing

    /// Checks that recording changes nothing but the snapshot in the user's files.
    struct InlineSnapshotFileTests {
        // MARK: Source text

        @Test func `comments and code after the call`() {
            let source = #"""
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json) // Comment 1
                assertInlineSnapshot(of: 2, as: .json) /* Comment 2 */; other()
                #expect(value == true)
                assertCustom(of: 3) == true
                assertInlineSnapshot(of: 4, as: .json) /* Before */ { // Brace
                    // Above
                      """
                      Old
                      """ // After
                    // Below
                } // Comment 4
                assertInlineSnapshot(of: 5, as: .json, matches: { /* Why */ "Old" }) // Comment 5
                assertDefault(/* Comment 6 */)
                assertDefault()
            }

            """#
            let result = rewrite(source, [
                recording(of: "1", in: source),
                recording(of: "2", occurrence: 2, in: source),
                recording(of: "3", at: "assertCustom", in: source),
                recording(of: "4", expected: "Old", occurrence: 3, in: source),
                recording(of: "5", expected: "Old", occurrence: 4, in: source),
                recording(of: "6", at: "assertDefault", in: source),
                recording(of: "7", at: "assertDefault", occurrence: 2, in: source)
            ])
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json) {
                    """
                    1
                    """
                } // Comment 1
                assertInlineSnapshot(of: 2, as: .json) {
                    """
                    2
                    """
                } /* Comment 2 */; other()
                #expect(value == true)
                assertCustom(of: 3) {
                    """
                    3
                    """
                } == true
                assertInlineSnapshot(of: 4, as: .json) /* Before */ { // Brace
                    // Above
                      """
                      4
                      """ // After
                    // Below
                } // Comment 4
                assertInlineSnapshot(of: 5, as: .json, matches: { /* Why */ """
                    5
                    """ }) // Comment 5
                assertDefault(/* Comment 6 */) {
                    """
                    6
                    """
                }
                assertDefault {
                    """
                    7
                    """
                }
            }

            """#)
        }

        @Test func `closure with comments and a return statement`() {
            let source = #"""
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json) { // Why
                    return "old"
                }
                assertInlineSnapshot(of: 2, as: .json) { return "old" } // Comment 2
                assertInlineSnapshot(of: 3, as: .json, matches: {
                    // Why
                    return """
                    old
                    """ // After
                })
            }

            """#
            let result = rewrite(source, (1 ... 3).map { recording(of: "\($0)", expected: "old", occurrence: $0, in: source) })
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json) { // Why
                    return """
                    1
                    """
                }
                assertInlineSnapshot(of: 2, as: .json) { return """
                    2
                    """ } // Comment 2
                assertInlineSnapshot(of: 3, as: .json, matches: {
                    // Why
                    return """
                    3
                    """ // After
                })
            }

            """#)
            // The value is known, so it is compared when the file has changed.
            for (expected, reason) in [("old", UnplacedInlineSnapshot.Reason.ambiguous), ("older", .expectationChanged)] {
                let recording = recording(of: "1", expected: expected, in: source)
                #expect(rewrite("\n" + source, [recording], changed: true).unplaced.map(\.reason) == [reason])
            }
        }

        @Test(arguments: [
            ("{ // Why\n        makeExpected()\n    }", "new"),
            ("{\n        let text = \"old\" /* Why */\n        return text\n    }", "new"),
            ("{ // Why\n        \"old\"\n    }", nil),
            ("/* Why */ { \"old\" }", nil),
            ("{ /* Why */ [\"a\", \"b\"].joined() }", "new"),
            ("{ [\"a\", \"b\"].joined() /* Why */ } // After", "new")
        ]) func `comments that can not be kept`(closure: String, value: String?) {
            let source = "func testFoo() {\n    assertInlineSnapshot(of: value, as: .lines) \(closure)\n}\n"
            let recording = recording(of: value, expected: "old", in: source)
            let result = rewrite(source, [recording])
            #expect(result.source == source)
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: recording, reason: .comments)])
        }

        /// Only the text that is replaced can lose comments.
        @Test(arguments: [
            (" { \"old\" } // After", nil, " // After"),
            (" { \"old\" } /* After */", nil, " /* After */"),
            (" { \"old\" }\n    // After", nil, "\n    // After"),
            (
                " { [\"a\", \"b\"].joined() } // After", "new",
                " {\n        \"\"\"\n        new\n        \"\"\"\n    } // After"
            )
        ]) func `comments after the closure`(closure: String, value: String?, expected: String) {
            let call = "func testFoo() {\n    // Before\n    assertInlineSnapshot(of: value, /* Which */ as: .lines)"
            let source = call + closure + "\n}\n"
            let result = rewrite(source, [recording(of: value, expected: "old", in: source)])
            #expect(result.source == call + expected + "\n}\n")
            #expect(result.unplaced == [])
        }

        /// Removing an argument, or moving the other closures into the parentheses, keeps comments next to it.
        @Test func `comments next to a removed closure`() {
            for (call, expected) in [
                (
                    "assertResponse(to: request, head: { \"old\" } /* After */, body: { \"body\" }) // End",
                    "assertResponse(to: request /* After */, body: { \"body\" }) // End"
                ),
                ("assertResponse(to: request /* Which */, head: { \"old\" }) // End", nil),
                (
                    "assertResponse(to: request) { \"old\" } body: { /* Why */ \"body\" } // End",
                    "assertResponse(to: request, body: { /* Why */ \"body\" }) // End"
                ),
                ("assertResponse(to: request) { \"old\" } /* After */ body: { \"body\" } // End", nil)
            ] as [(String, String?)] {
                let source = "func testFoo() {\n    \(call)\n}\n"
                let recording = recording(
                    of: nil, expected: "old", at: "assertResponse", label: "head", offset: 0, function: "testFoo()", in: source
                )
                let result = rewrite(source, [recording])
                #expect(result.source == "func testFoo() {\n    \(expected ?? call)\n}\n")
                #expect(result.unplaced.map(\.reason) == (expected == nil ? [.comments] : []))
            }
        }

        @Test func `line endings and byte order mark`() throws {
            let source = """
            func testFoo() {\r
                assertInlineSnapshot(of: 1, as: .lines)\r
                assertInlineSnapshot(of: 2, as: .lines) {\r
                    \"""\r
                    Old\r
                    line\r
                    \"""\r
                }\r
            }\r

            """
            let file = try TemporarySourceFile("\u{FEFF}" + source)
            defer { file.remove() }
            #expect(try Data(contentsOf: file.url).prefix(3) == Data([0xEF, 0xBB, 0xBF]))

            let errors = file.write([
                recording(of: "a\nb", in: source),
                recording(of: "New\r\nline", expected: "Old\nline", occurrence: 2, in: source)
            ])
            #expect(errors == [])
            #expect(try Data(contentsOf: file.url) == Data([0xEF, 0xBB, 0xBF]) + Data("""
            func testFoo() {\r
                assertInlineSnapshot(of: 1, as: .lines) {\r
                    \"""\r
                    a\r
                    b\r
                    \"""\r
                }\r
                assertInlineSnapshot(of: 2, as: .lines) {\r
                    \"""\r
                    New\\r\r
                    line\r
                    \"""\r
                }\r
            }\r

            """.utf8))
        }

        // MARK: Files

        private static let source = "func testFoo() {\n    assertInlineSnapshot(of: value, as: .lines)\n}\n"
        private static let recordedSource = """
        func testFoo() {
            assertInlineSnapshot(of: value, as: .lines) {
                \"""
                Hello
                \"""
            }
        }

        """
        private let recordings = [recording(of: "Hello", in: Self.source)]

        @Test func `files that can not be used do not affect the others`() throws {
            let readOnly = try TemporarySourceFile(Self.source)
            let notText = try TemporarySourceFile(Self.source)
            let directory = FileManager.default.temporaryDirectory.path
            let writable = try TemporarySourceFile(Self.source)
            defer { [readOnly, notText, writable].forEach { $0.remove() } }
            try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: readOnly.path)
            let invalidText = Data("// \u{1}\n".utf8) + Data([0xFF, 0xFE])
            try invalidText.write(to: notText.url)
            // The name that '#sourceLocation(file:line:)' gives a file does not have to exist.
            let missing = "/missing/Renamed.swift"

            let errors = writeInlineSnapshots([missing, readOnly.path, notText.path, directory, writable.path].map {
                InlineSnapshotRecordings(path: $0, buildDate: nil, recordings: recordings)
            })
            #expect(errors.count == 4)
            for (error, path) in zip(errors, [missing, readOnly.path, notText.path, directory]) {
                #expect(error.hasPrefix(
                    #"\#(path):2:25: error: The inline snapshot recorded by "testFoo()" was not written. "#
                ))
            }
            #expect(try readOnly.source == Self.source)
            #expect(try Data(contentsOf: notText.url) == invalidText)
            #expect(try writable.source == Self.recordedSource)
            #expect(!FileManager.default.fileExists(atPath: missing))
        }

        @Test func `symbolic link`() throws {
            let file = try TemporarySourceFile(Self.source)
            let link = file.url.deletingLastPathComponent().appendingPathComponent("\(UUID().uuidString).swift")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file.url)
            defer {
                try? FileManager.default.removeItem(at: link)
                file.remove()
            }
            let errors = writeInlineSnapshots([
                InlineSnapshotRecordings(path: link.path, buildDate: file.buildDate, recordings: recordings)
            ])
            #expect(errors == [])
            #expect(try file.source == Self.recordedSource)
            #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == file.path)
        }

        @Test func `file permissions`() throws {
            let file = try TemporarySourceFile(Self.source)
            defer { file.remove() }
            try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: file.path)
            #expect(file.write(recordings) == [])
            #expect(try file.source == Self.recordedSource)
            let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
            #expect(permissions == 0o640)
        }
    }

    extension BaseSuite {
        @MainActor struct InlineSnapshotMessageTests {
            @Test(arguments: [
                (SnapshotTestingConfiguration.Record.missing, "Automatically recorded a new snapshot."),
                (.all, "Automatically recorded a new snapshot."),
                (.never, "No expected value to assert against.")
            ]) func `custom message without an expectation`(mode: SnapshotTestingConfiguration.Record, failure: String) {
                let (_, messages) = record(mode: mode) {
                    assertInlineSnapshot(of: "value", as: .lines, message: "Custom message")
                }
                #expect(messages.count == 1)
                #expect(messages.first?.hasPrefix("Custom message\n\n\(failure)") == true)
            }

            @Test func `custom message in other failures`() {
                struct ValueError: Error {}
                func value() throws -> String {
                    throw ValueError()
                }
                func assertThrowingValue() {
                    assertInlineSnapshot(of: try value(), as: .lines, message: "Custom error") { "old" }
                }
                let neverCompletes = Snapshotting<Void, String>(
                    pathExtension: "txt",
                    diffing: .lines,
                    asyncSnapshot: { _ in Async { _ in } }
                )
                let (_, messages) = record {
                    assertInlineSnapshot(of: "new", as: .lines, message: "Custom mismatch") { "old" }
                    assertThrowingValue()
                    assertInlineSnapshot(of: (), as: neverCompletes, message: "Custom timeout", options: .init(timeout: 0.01)) { "old" }
                    for value in ["a", "b"] {
                        assertInlineSnapshot(of: value, as: .lines, message: "Custom \(value)")
                    }
                }
                #expect(messages.count == 5)
                let timeoutError = #expect(throws: SnapshotTimeoutError.self) {
                    try takeSnapshot(of: (), as: neverCompletes, timeout: 0.01)
                }
                for (message, prefix) in zip(messages, [
                    "Custom mismatch\n\n  @@",
                    "Custom error\n\nThrew error: ValueError()",
                    "Custom timeout\n\n" + (timeoutError?.localizedDescription ?? ""),
                    "Custom a\n\nAutomatically recorded",
                    "Custom b\n\nNo snapshot was recorded, because"
                ]) {
                    #expect(message.hasPrefix(prefix))
                }
            }
        }
    }

    extension TemporarySourceFile {
        /// Writes recordings as a test that was built from the file does, and returns the errors.
        func write(_ recordings: [InlineSnapshot]) -> [String] {
            writeInlineSnapshots([InlineSnapshotRecordings(path: path, buildDate: buildDate, recordings: recordings)])
        }
    }
#endif
