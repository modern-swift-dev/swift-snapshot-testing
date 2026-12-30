#if canImport(Testing)
    import Foundation
    @_spi(Internals) import InlineSnapshotTesting
    import SnapshotTesting
    import Testing

    extension BaseSuite {
        /// Checks assertions that run several times before their snapshot is written.
        @MainActor @Suite(.serialized) struct InlineSnapshotRepetitionTests {
            @Test func `loop with one value`() throws {
                let (recordings, messages) = record {
                    for _ in 1 ... 3 {
                        assertInlineSnapshot(of: "same", as: .lines)
                    }
                }
                #expect(messages.count == 3)
                #expect(messages.allSatisfy { $0.contains("Automatically recorded a new snapshot.") })
                try expectOneSnapshot("same", from: recordings)
            }

            @Test(arguments: [["a", "b"], ["b", "a"]]) func `loop with different values`(values: [String]) throws {
                let (recordings, messages) = record {
                    for value in values {
                        assertInlineSnapshot(of: value, as: .lines)
                    }
                }
                #expect(messages.count == 2)
                #expect(messages.last?.hasSuffix(
                    """
                    No snapshot was recorded, because this assertion ran more than once with different values. Use a \
                    separate assertion for each value. Difference between the values: …

                      @@ −1,1 +1,1 @@
                      −\(values[0])
                      +\(values[1])
                    """
                ) == true)
                try expectNoSnapshot(from: recordings)
            }

            private static let parameterizedRecordings = LockedArray<InlineSnapshot>()

            @Test(arguments: [1, 2]) func `parameterized test with one value`(argument: Int) throws {
                let (recordings, _) = record {
                    assertInlineSnapshot(of: "same", as: .lines)
                }
                Self.parameterizedRecordings.append(contentsOf: recordings)
                if argument == 2 {
                    try expectOneSnapshot("same", from: Self.parameterizedRecordings.elements)
                }
            }

            /// Repeating a test runs it again in the same process, and `--skip-build` in a new one.
            @Test func `repeated test`() throws {
                func test() {
                    assertInlineSnapshot(of: "again", as: .lines)
                }
                let (recordings, _) = record {
                    test()
                    test()
                }
                try expectOneSnapshot("again", from: recordings)

                let (repeated, _) = record(test)
                let source = try rewrite(testSource, recordings).source
                let result = rewrite(source, repeated, changed: true)
                #expect(result.source == source)
                #expect(result.unplaced == [])
            }

            @Test(arguments: [["old", "new"], ["new", "old"]])
            func `failed mode with a passing and a failing run`(values: [String]) throws {
                let (recordings, messages) = record(mode: .failed) {
                    for value in values {
                        assertInlineSnapshot(of: value, as: .lines) {
                            """
                            old
                            """
                        }
                    }
                }
                #expect(messages.count == 1)
                try expectNoSnapshot(from: recordings)
            }

            /// Characters that look the same are a different snapshot.
            @Test func `loop with values that only differ in hidden characters`() throws {
                let (recordings, messages) = record {
                    for value in ["Caf\u{E9}", "Cafe\u{301}"] {
                        assertInlineSnapshot(of: value, as: .lines)
                    }
                }
                #expect(messages.last?.contains("No snapshot was recorded") == true)
                try expectNoSnapshot(from: recordings)
            }

            /// The same value is right for all runs, whatever they expected.
            @Test func `loop with one value and different expectations`() throws {
                for (mode, values) in [(SnapshotTestingConfiguration.Record.all, ["a", "b"]), (.failed, ["c", "a", "b"])] {
                    let (recordings, messages) = record(mode: mode) {
                        for value in values {
                            assertInlineSnapshot(of: "c", as: .lines) { value }
                        }
                    }
                    #expect(messages.count == 2)
                    #expect(messages.allSatisfy { $0.contains("recorded") && !$0.contains("No snapshot") })
                    let source = try testSource
                    let result = rewrite(source, recordings)
                    #expect(result.unplaced == [])
                    #expect(result.source == source.replacingOccurrences(
                        of: "as: .lines) { value }\n",
                        with: """
                        as: .lines) {
                                                        \"""
                                                        c
                                                        \"""
                                                    }

                        """
                    ))
                }
            }

            /// Looking at all earlier runs made a loop of passing assertions quadratic.
            @Test func `many runs keep two recordings`() {
                let (recordings, messages) = record(mode: .failed) {
                    for number in 1 ... 1000 {
                        assertInlineSnapshot(of: "\(number)", as: .lines) { "\(number)" }
                    }
                }
                #expect(messages == [])
                #expect(recordings.count <= 2)
            }

            /// The rewriter runs when the process exits, where a crash loses the recordings of other files.
            @Test func `unexpected input is returned`() {
                let sources = [
                    "",
                    "func testFoo() { assertInlineSnapshot(",
                    "func testFoo() { assertInlineSnapshot(of: 1, as: .json) { \"\"\" } }",
                    "}}} func testFoo() { assertInlineSnapshot { } is: \u{0} }",
                    "func testFoo() { " + String(repeating: "(", count: 1000)
                ]
                for source in sources {
                    for offset in [-1, 0, 1, 100] {
                        var unknown = recording(of: "a", at: "(", offset: offset, in: source)
                        unknown.line = .max
                        unknown.column = 0
                        for changed in [false, true] {
                            let result = rewrite(source, [unknown], changed: changed)
                            #expect(result.source == source)
                            #expect(result.unplaced.map(\.recording) == [unknown])
                            _ = rewrite(source, [recording(of: "a", offset: offset, in: source)], changed: changed)
                        }
                    }
                }
            }

            private var testSource: String {
                get throws { try String(contentsOfFile: #filePath, encoding: .utf8) }
            }

            private func expectOneSnapshot(
                _ value: String,
                from recordings: [InlineSnapshot],
                sourceLocation: SourceLocation = #_sourceLocation
            ) throws {
                let source = try testSource
                let result = rewrite(source, recordings)
                #expect(result.unplaced == [], sourceLocation: sourceLocation)

                let line = try Int(#require(recordings.first).line)
                let added = result.source.components(separatedBy: "\n")[line ..< line + 4]
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                #expect(added == [#"""""#, value, #"""""#, "}"], sourceLocation: sourceLocation)
                #expect(
                    result.source.components(separatedBy: "\n").count == source.components(separatedBy: "\n").count + 4,
                    sourceLocation: sourceLocation
                )
            }

            private func expectNoSnapshot(
                from recordings: [InlineSnapshot],
                sourceLocation: SourceLocation = #_sourceLocation
            ) throws {
                let source = try testSource
                let result = rewrite(source, recordings)
                #expect(result.source == source, sourceLocation: sourceLocation)
                #expect(!result.unplaced.isEmpty, sourceLocation: sourceLocation)
                #expect(result.unplaced.allSatisfy { $0.reason == .conflictingValues }, sourceLocation: sourceLocation)
            }
        }
    }

    /// Runs assertions that fail, and returns what they recorded instead of writing it into this file.
    @MainActor func record(
        mode: SnapshotTestingConfiguration.Record = .missing,
        _ assertions: () -> Void
    ) -> (recordings: [InlineSnapshot], messages: [String]) {
        let initialState = inlineSnapshotState.withLock { state in
            defer { state = [:] }
            return state
        }
        defer { inlineSnapshotState.withLock { $0 = initialState } }

        let messages = LockedArray<String>()
        withKnownIssue(isIntermittent: true) {
            withSnapshotTesting(record: mode, operation: assertions)
        } matching: { issue in
            messages.append(contentsOf: [issue.comments.map(\.rawValue).joined()])
            return true
        }
        return (inlineSnapshotState.withLock { $0.values.flatMap(\.recordings) }, messages.elements)
    }
#endif
