#if canImport(Testing)
    import Foundation
    @_spi(Internals) import InlineSnapshotTesting
    import SnapshotTesting
    import SwiftParser
    import SwiftSyntax
    import Testing

    /// Checks that recording updates the expectation in the form it is written in.
    struct InlineSnapshotExpectationTests {
        // MARK: Arguments

        @Test func `closure before other arguments`() throws {
            try expect(
                #"assertInlineSnapshot(of: value, as: .lines, matches: { OLD }, file: file, line: line)"#,
                recording: [Recorded("NEW", expected: "OLD")],
                becomes: #"assertInlineSnapshot(of: value, as: .lines, matches: { NEW }, file: file, line: line)"#
            )
        }

        @Test(arguments: ["expected", "makeExpected()", "nil", "{ OLD } as () -> String"])
        func `expectation that is not a closure`(expression: String) throws {
            let source = "assertInlineSnapshot(of: value, as: .lines, matches: \(expression), line: line)"
            try expect(
                source,
                recording: [Recorded("NEW", expected: expression == "nil" ? nil : "OLD")],
                becomes: source,
                unplaced: [.notRewritable]
            )
        }

        @Test func `deprecated and custom labels`() throws {
            try expect(
                "assertCustom(of: { value }, matches: { OLD }, line: line)",
                recording: [Recorded("NEW", expected: "OLD", label: "is", offset: 1, deprecatedLabels: ["matches"])],
                becomes: "assertCustom(of: { value }, is: { NEW }, line: line)"
            )
            try expect(
                "assertCustom({ value }, { OLD })",
                recording: [Recorded("NEW", expected: "OLD", label: "is", offset: 1)],
                becomes: "assertCustom({ value }, { NEW })"
            )
            // Another label is another parameter, also if its closure has the same text.
            try expect(
                "assertCustom(expected: { OLD })",
                recording: [Recorded("NEW", expected: "OLD", label: "is", offset: 1)],
                becomes: "assertCustom(expected: { OLD })",
                unplaced: [.anotherClosure]
            )
        }

        /// Swift takes no trailing closure after the arguments that pass on the source location.
        @Test func `new closure before the source location`() throws {
            for location in ["line: line", "fileID: fileID, file: file, line: line, column: column", "file: file, line: line"] {
                try expect(
                    "assertInlineSnapshot(of: value, as: .lines, \(location))",
                    recording: [Recorded("NEW")],
                    becomes: "assertInlineSnapshot(of: value, as: .lines, matches: { NEW }, \(location))"
                )
            }
            try expect(
                "assertCustom(file: file)",
                recording: [Recorded("NEW")],
                becomes: "assertCustom(file: file) { NEW }"
            )
        }

        // MARK: Helpers

        /// For example, a helper that trims the expectation.
        @Test func `helper that changes the expectation`() throws {
            for (call, label, offset) in [
                ("assertCustom(of: value) { OLD }", "matches", 0),
                ("assertCustom(of: value, matches: { OLD }, line: line)", "matches", 0),
                ("assertCustom { value } is: { OLD }", "is", 1),
                ("assertCustom({ value }, { OLD })", "is", 1)
            ] {
                let recorded = Recorded("NEW", expected: "old", label: label, offset: offset)
                try expect(call, recording: [recorded], becomes: call.replacingOccurrences(of: "OLD", with: "NEW"))
                // A changed file can have another assertion there.
                try expect(
                    "assertInline" + call,
                    recording: [recorded],
                    becomes: "assertInline" + call,
                    unplaced: [.assertionNotFound],
                    changed: true
                )
            }
            // The first closure is the code of the helper, but the descriptor has the default offset.
            try expect(
                "assertCustom({ makeValue() }, { OLD })",
                recording: [Recorded("NEW", expected: "old")],
                becomes: "assertCustom({ makeValue() }, { OLD })",
                unplaced: [.anotherClosure]
            )
        }

        @Test func `helper without its first closure`() throws {
            try expect(
                "assertCustom(of: value)",
                recording: [Recorded("NEW", label: "is", offset: 1)],
                becomes: "assertCustom(of: value, is: { NEW })"
            )
            // The closure can also be the first one.
            try expect(
                "assertCustom(of: value) { OLD }",
                recording: [Recorded("NEW", expected: "OLD", label: "is", offset: 1)],
                becomes: "assertCustom(of: value) { OLD }",
                unplaced: [.anotherClosure]
            )
        }

        @Test func `helper with functions instead of closures`() throws {
            try expect(
                "assertCustom(of: makeValue, is: { OLD })",
                recording: [Recorded("NEW", expected: "OLD", label: "is", offset: 1)],
                becomes: "assertCustom(of: makeValue, is: { NEW })"
            )
            try expect(
                "assertCustom(of: makeValue)",
                recording: [Recorded("NEW", label: "is", offset: 1)],
                becomes: "assertCustom(of: makeValue, is: { NEW })"
            )
            try expect(
                "assertCustom(of: makeValue, is: makeExpected)",
                recording: [Recorded("NEW", expected: "OLD", label: "is", offset: 1)],
                becomes: "assertCustom(of: makeValue, is: makeExpected)",
                unplaced: [.notRewritable]
            )
        }

        @Test func `helper whose earlier closure returns nil`() throws {
            for changed in [false, true] {
                try expect(
                    "assertResponse(to: request) { nil } body: { OLD }",
                    recording: [
                        Recorded("NEW", label: "head", offset: 0),
                        Recorded("OLD", expected: "OLD", label: "body", offset: 1)
                    ],
                    becomes: "assertResponse(to: request) { NEW } body: { OLD }",
                    changed: changed
                )
            }
        }

        /// A trailing closure without a label would be the head.
        @Test func `helper whose earlier closure is missing`() throws {
            let head = Recorded(nil, label: "head", offset: 0)
            let body = Recorded("NEW", label: "body", offset: 1)
            try expect(
                "assertResponse(to: request)",
                recording: [head, body],
                becomes: "assertResponse(to: request, body: { NEW })"
            )
            try expect(
                "assertResponse(to: request, line: line)",
                recording: [head, body],
                becomes: "assertResponse(to: request, body: { NEW }, line: line)"
            )
            try expect("assertResponse()", recording: [head, body], becomes: "assertResponse(body: { NEW })")
            try expect("assertResponse(line: line)", recording: [head, body], becomes: "assertResponse(body: { NEW }, line: line)")
        }

        @Test(arguments: [false, true]) func `helper whose later closure is new`(changed: Bool) throws {
            try expect(
                "assertResponse(to: request) { OLD }",
                recording: [
                    Recorded("NEW", expected: "OLD", label: "head", offset: 0),
                    Recorded("NEW", label: "body", offset: 1)
                ],
                becomes: "assertResponse(to: request) { NEW } body: { NEW }",
                changed: changed
            )
        }

        /// Another process can have written the closure since the test was built.
        @Test func `closure that was written since the build`() throws {
            for (call, offset) in [
                ("assertInlineSnapshot(of: value) { NEW }", 0),
                ("assertInlineSnapshot(of: value, matches: { NEW })", 1),
                ("assertInlineSnapshot { value } matches: { NEW }", 1)
            ] {
                for value in ["NEW", "OTHER"] {
                    try expect(
                        call,
                        recording: [Recorded(value, offset: offset)],
                        becomes: call,
                        unplaced: value == "NEW" ? [] : [.expectationChanged],
                        changed: true
                    )
                }
            }
            // This closure can also be the first one.
            try expect(
                "assertInlineSnapshot(of: value) { NEW }",
                recording: [Recorded("NEW", offset: 1)],
                becomes: "assertInlineSnapshot(of: value) { NEW }",
                unplaced: [.anotherClosure],
                changed: true
            )
        }

        // MARK: Other closures

        /// Calls of helpers whose snapshot is the first or the second closure, and what a first recording
        /// changes them to.
        private static let callsWithoutExpectation: [(offset: Int, call: String, recorded: String)] = [
            (0, "assertInlineSnapshot(of: value)", "assertInlineSnapshot(of: value) { NEW }"),
            (0, "assertInlineSnapshot(of: value, setUp: { setUp() })", "assertInlineSnapshot(of: value, setUp: { setUp() }, matches: { NEW })"),
            (0, "assertInlineSnapshot(setUp: { setUp() }, of: value)", "assertInlineSnapshot(setUp: { setUp() }, of: value, matches: { NEW })"),
            (0, "assertInlineSnapshot(of: value, line: line)", "assertInlineSnapshot(of: value, matches: { NEW }, line: line)"),
            (1, "assertInlineSnapshot(of: value)", "assertInlineSnapshot(of: value, matches: { NEW })"),
            (1, "assertInlineSnapshot()", "assertInlineSnapshot(matches: { NEW })"),
            (1, "assertInlineSnapshot { INPUT }", "assertInlineSnapshot { INPUT } matches: { NEW }"),
            (1, "assertInlineSnapshot() { INPUT }", "assertInlineSnapshot() { INPUT } matches: { NEW }"),
            (1, "assertInlineSnapshot { makeInput() }", "assertInlineSnapshot { makeInput() } matches: { NEW }"),
            (1, "assertInlineSnapshot(of: value) { INPUT }", "assertInlineSnapshot(of: value) { INPUT } matches: { NEW }"),
            (1, "assertInlineSnapshot({ INPUT })", "assertInlineSnapshot({ INPUT }, matches: { NEW })"),
            (1, "assertInlineSnapshot(input: { INPUT })", "assertInlineSnapshot(input: { INPUT }, matches: { NEW })"),
            (1, "assertInlineSnapshot({ INPUT }, line: line)", "assertInlineSnapshot({ INPUT }, matches: { NEW }, line: line)"),
            (1, "assertInlineSnapshot(tearDown: { INPUT })", "assertInlineSnapshot(tearDown: { INPUT }, matches: { NEW })"),
            (1, "assertInlineSnapshot { INPUT } tearDown: { INPUT }", "assertInlineSnapshot { INPUT } matches: { NEW } tearDown: { INPUT }")
        ]

        private static let callsWithExpectation: [(offset: Int, call: String)] = [
            (0, "assertInlineSnapshot(of: value) { OLD }"),
            (0, "assertInlineSnapshot { OLD }"),
            (0, "assertInlineSnapshot(of: value, { OLD })"),
            (0, "assertInlineSnapshot(of: value, matches: { OLD })"),
            (0, "assertInlineSnapshot(of: value, setUp: { INPUT }, matches: { OLD })"),
            (0, "assertInlineSnapshot(setUp: { INPUT }, of: value) { OLD }"),
            (0, "assertInlineSnapshot(of: value) { OLD } tearDown: { INPUT }"),
            (1, "assertInlineSnapshot(of: value, matches: { OLD })"),
            (1, "assertInlineSnapshot { INPUT } matches: { OLD }"),
            (1, "assertInlineSnapshot { makeInput() } matches: { OLD }"),
            (1, "assertInlineSnapshot({ INPUT }) { OLD }"),
            (1, "assertInlineSnapshot(input: { INPUT }) { OLD }"),
            (1, "assertInlineSnapshot({ INPUT }, { OLD })"),
            (1, "assertInlineSnapshot({ INPUT }, matches: { OLD }, line: line)"),
            (1, "assertInlineSnapshot { INPUT } matches: { OLD } tearDown: { INPUT }")
        ]

        /// The other closures of a call belong to the user. Whatever the test ran with, they stay the same.
        @Test(arguments: [false, true]) func `only the expectation changes`(changed: Bool) throws {
            for (offset, call, recorded) in Self.callsWithoutExpectation {
                // Every record mode writes a missing expectation.
                try expect(call, recording: [Recorded("NEW", offset: offset)], becomes: recorded, changed: changed)
                // A parameter can have a default value, or the helper can use the input as the expectation.
                for expected in ["", "INPUT", "OLD"] {
                    for actual in ["NEW", nil] {
                        try expectReport(
                            call,
                            recording: Recorded(actual, expected: expected, offset: offset),
                            changed: changed,
                            // Without a closure, a changed call can be one whose expectation was removed.
                            isOptional: changed && actual == nil && !call.contains("{")
                        )
                    }
                    // In the mode that records everything, the same value can be recorded again.
                    try expect(call, recording: [Recorded(expected, expected: expected, offset: offset)], becomes: call, changed: changed)
                }
            }
            for (offset, call) in Self.callsWithExpectation {
                try expect(
                    call,
                    recording: [Recorded("NEW", expected: "OLD", offset: offset)],
                    becomes: call.replacingOccurrences(of: "OLD", with: "NEW"),
                    changed: changed
                )
                try expect(call, recording: [Recorded("OLD", expected: "OLD", offset: offset)], becomes: call, changed: changed)
                // Another closure can have the same text as the expectation.
                let sameText = call.replacingOccurrences(of: "INPUT", with: "OLD")
                let label = call.contains("matches: { OLD }") ? "matches: " : ""
                let last = try #require(sameText.range(of: "\(label){ OLD }", options: call.contains("} tearDown") ? [] : .backwards))
                try expect(
                    sameText,
                    recording: [Recorded("NEW", expected: "OLD", offset: offset)],
                    becomes: sameText.replacingCharacters(in: last, with: "\(label){ NEW }"),
                    changed: changed
                )
            }
        }

        /// Checks that a call stays the same, and that the recording is reported.
        private func expectReport(
            _ call: String,
            recording: Recorded,
            changed: Bool,
            isOptional: Bool,
            sourceLocation: Testing.SourceLocation = #_sourceLocation
        ) throws {
            let result = try result(call, recording: [recording], changed: changed)
            #expect(result.source == source(call), sourceLocation: sourceLocation)
            #expect(result.unplaced.count == 1 || isOptional, "\(call) \(recording)", sourceLocation: sourceLocation)
        }

        @Test func `helper whose middle closure is missing`() throws {
            try expect(
                "assertResponse { request } body: { OLD }",
                recording: [
                    Recorded("NEW", label: "head", offset: 1),
                    Recorded("OLD", expected: "OLD", label: "body", offset: 2)
                ],
                becomes: "assertResponse { request } head: { NEW } body: { OLD }"
            )
            try expect(
                "assertResponse { request } b: { OLD } d: { OLD }",
                recording: [
                    Recorded(nil, label: "a", offset: 1),
                    Recorded("OLD", expected: "OLD", label: "b", offset: 2),
                    Recorded("NEW", label: "c", offset: 3),
                    Recorded("OLD", expected: "OLD", label: "d", offset: 4)
                ],
                becomes: "assertResponse { request } b: { OLD } c: { NEW } d: { OLD }"
            )
        }

        // MARK: Nil values

        @Test func `value that became nil`() throws {
            func old(_ label: String, offset: Int, to value: String?) -> Recorded {
                Recorded(value, expected: "OLD", label: label, offset: offset)
            }
            try expect(
                "assertInlineSnapshot(of: value, as: .lines) { OLD }",
                recording: [Recorded(nil, expected: "OLD")],
                becomes: "assertInlineSnapshot(of: value, as: .lines)"
            )
            try expect(
                "assertInlineSnapshot(of: value, as: .lines, matches: { OLD })",
                recording: [Recorded(nil, expected: "OLD")],
                becomes: "assertInlineSnapshot(of: value, as: .lines)"
            )
            try expect("assertCustom { OLD }", recording: [old("is", offset: 0, to: nil)], becomes: "assertCustom()")
            try expect(
                "assertResponse(to: request) { OLD } body: { OLD } footer: { OLD }",
                recording: [old("head", offset: 0, to: nil), old("body", offset: 1, to: "NEW")],
                becomes: "assertResponse(to: request, body: { NEW }, footer: { OLD })"
            )
            try expect(
                "assertResponse { OLD } body: { OLD }",
                recording: [old("head", offset: 0, to: nil)],
                becomes: "assertResponse(body: { OLD })"
            )
            try expect(
                "assertResponse(to: request) { OLD }",
                recording: [old("head", offset: 0, to: nil), Recorded("NEW", label: "body", offset: 1)],
                becomes: "assertResponse(to: request, body: { NEW })"
            )
            try expect(
                "assertResponse(to: request) { OLD } body: { OLD }",
                recording: [old("body", offset: 1, to: nil)],
                becomes: "assertResponse(to: request) { OLD }"
            )
        }

        @Test func `nil and an empty string are different`() throws {
            try expect("assertCustom(of: value)", recording: [Recorded("", label: "is")], becomes: "assertCustom(of: value) { EMPTY }")
            try expect(
                "assertCustom(of: value) { EMPTY }",
                recording: [Recorded(nil, expected: "", label: "is")],
                becomes: "assertCustom(of: value)"
            )
        }

        // MARK: Combinations

        /// Changes, adds, removes and keeps the three expectations of one call in every combination.
        @Test func `several expectations in one call`() {
            struct Case {
                var call: String
                var old: [String?]
                var new: [String?]
            }
            let labels = ["head", "body", "footer"]
            let changes: [(old: String?, new: String?)] = [
                (nil, nil), (nil, "new"), ("old", nil), ("old", "old"), ("old", "new")
            ]
            var cases: [Case] = []
            for (head, body, footer) in changes.flatMap({ head in
                changes.flatMap { body in changes.map { (head, body, $0) } }
            }) {
                let old = [head.old, body.old, footer.old]
                let closures = zip(labels, old).compactMap { label, value in
                    value.map { (label, "{\n        \"\"\"\n        \($0)\n        \"\"\"\n    }") }
                }
                for (leading, trailing) in [([], []), (["to: request"], ["line: line"])] {
                    var calls: [String] = []
                    for count in 0 ... closures.count {
                        let arguments = (leading + closures.prefix(count).map { "\($0): \($1)" } + trailing)
                            .joined(separator: ", ")
                        if count == closures.count {
                            calls.append("assertResponse(\(arguments))")
                        } else if closures[count].0 == labels[count], trailing.isEmpty {
                            // The first trailing closure is the first one that is not an argument. Swift takes
                            // none after the source location.
                            let others = closures.dropFirst(count + 1).map { " \($0): \($1)" }.joined()
                            calls.append("assertResponse\(arguments.isEmpty ? "" : "(\(arguments))") \(closures[count].1)\(others)")
                        }
                    }
                    cases += calls.map { Case(call: $0, old: old, new: [head.new, body.new, footer.new]) }
                }
            }

            var source = "func testFoo() {\n"
            var recordings: [InlineSnapshot] = []
            for testCase in cases {
                let line = source.components(separatedBy: "\n").count
                for (offset, label) in labels.enumerated() {
                    recordings.append(InlineSnapshot(
                        expected: testCase.old[offset],
                        actual: testCase.new[offset],
                        syntaxDescriptor: .init(trailingClosureLabel: label, trailingClosureOffset: offset),
                        function: "testFoo()",
                        line: UInt(line),
                        column: testCase.call.hasPrefix("assertResponse(") ? 19 : 20
                    ))
                }
                source += "    \(testCase.call)\n"
            }
            source += "}\n"

            let result = rewrite(source, recordings)
            #expect(result.unplaced == [])
            let sourceFile = Parser.parse(source: result.source)
            #expect(!sourceFile.hasError)
            let responses = ResponseCollector(viewMode: .sourceAccurate)
            responses.walk(sourceFile)
            #expect(responses.values.count == cases.count)
            for (values, testCase) in zip(responses.values, cases) {
                // The labels are in the order of the parameters, as the compiler requires.
                let expected = zip(labels, testCase.new).compactMap { label, value in value.map { "\(label): \($0)" } }
                #expect(values == expected, "\(testCase)")
            }
        }

        // MARK: Helpers

        private struct Recorded {
            let actual: String?
            let expected: String?
            let descriptor: InlineSnapshotSyntaxDescriptor

            init(
                _ actual: String?,
                expected: String? = nil,
                label: String = "matches",
                offset: Int = 0,
                deprecatedLabels: [String] = []
            ) {
                self.actual = actual
                self.expected = expected
                self.descriptor = InlineSnapshotSyntaxDescriptor(
                    deprecatedTrailingClosureLabels: deprecatedLabels,
                    trailingClosureLabel: label,
                    trailingClosureOffset: offset
                )
            }
        }

        /// Checks one call.
        private func expect(
            _ call: String,
            recording recorded: [Recorded],
            becomes expected: String,
            unplaced: [UnplacedInlineSnapshot.Reason] = [],
            changed: Bool = false,
            sourceLocation: Testing.SourceLocation = #_sourceLocation
        ) throws {
            let result = try result(call, recording: recorded, changed: changed)
            #expect(result.source == source(expected), sourceLocation: sourceLocation)
            #expect(result.unplaced.map(\.reason) == unplaced, sourceLocation: sourceLocation)
            #expect(!Parser.parse(source: result.source).hasError, sourceLocation: sourceLocation)
        }

        private func result(_ call: String, recording recorded: [Recorded], changed: Bool) throws -> InlineSnapshotRewrite {
            let callee = try #require(call.firstIndex { $0 == "(" || $0 == "{" })
            return rewrite(
                source(call),
                recorded.map {
                    InlineSnapshot(
                        expected: $0.expected,
                        actual: $0.actual,
                        syntaxDescriptor: $0.descriptor,
                        function: "testFoo()",
                        line: 2,
                        column: UInt(5 + call.distance(from: call.startIndex, to: callee))
                    )
                },
                changed: changed
            )
        }

        /// A test with a call. `OLD`, `NEW`, `INPUT` and `EMPTY` in braces are closures with a multiline literal.
        private func source(_ call: String) -> String {
            let literals = ["OLD": "OLD", "NEW": "NEW", "INPUT": "INPUT", "EMPTY": ""].reduce(call) { call, text in
                call.replacingOccurrences(
                    of: "{ \(text.key) }",
                    with: "{\n        \"\"\"\n\(text.value.isEmpty ? "" : "        " + text.value)\n        \"\"\"\n    }"
                )
            }
            return "func testFoo() {\n    \(literals)\n}\n"
        }
    }

    /// Reads the closures that `assertResponse(to:head:body:footer:line:)` receives.
    private final class ResponseCollector: SyntaxVisitor {
        var values: [[String]] = []

        override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            var closures = node.arguments.map { ($0.label?.text ?? "_", $0.expression.as(ClosureExprSyntax.self)) }
            let labels = ["head", "body", "footer"]
            let firstTrailing = closures.compactMap { labels.firstIndex(of: $0.0) }.max().map { $0 + 1 } ?? 0
            closures.append((firstTrailing < labels.count ? labels[firstTrailing] : "_", node.trailingClosure))
            closures += node.additionalTrailingClosures.map { ($0.label.text, $0.closure) }
            values.append(closures.compactMap { label, closure in
                closure?.statements.first?.item.as(StringLiteralExprSyntax.self)?.representedLiteralValue
                    .map { "\(label): \($0)" }
            })
            return .skipChildren
        }
    }

    extension BaseSuite {
        @MainActor struct InlineSnapshotNilTests {
            @Test(arguments: [SnapshotTestingConfiguration.Record.all, .failed, .missing, .never])
            func `nil value without a closure passes`(mode: SnapshotTestingConfiguration.Record) {
                let (_, messages) = record(mode: mode) {
                    assertInlineSnapshot(of: String?.none, as: .lines)
                }
                #expect(messages == [])
            }

            @Test func `nil is not an empty string`() {
                let (_, nilMessages) = record(mode: .missing) {
                    assertInlineSnapshot(of: String?.none, as: .lines) { "" }
                }
                #expect(nilMessages == [
                    "Snapshot did not match. Difference: …\n\n  The value is nil instead of an empty string."
                ])
                let (_, emptyMessages) = record(mode: .never) {
                    assertInlineSnapshot(of: "", as: .lines)
                }
                #expect(emptyMessages == ["No expected value to assert against."])
            }

            @Test(arguments: [SnapshotTestingConfiguration.Record.all, .failed, .missing])
            func `missing closure is written in every mode that records`(mode: SnapshotTestingConfiguration.Record) throws {
                let (recordings, messages) = record(mode: mode) {
                    assertResponse(head: nil, body: "body")
                }
                #expect(messages.count == 1)
                let source = try String(contentsOfFile: #filePath, encoding: .utf8)
                let result = rewrite(source, recordings)
                #expect(result.unplaced == [])
                #expect(result.source == source.replacingOccurrences(
                    of: #"body: "body")"# + "\n                }\n                #expect(messages.count",
                    with: #"""
                    body: "body", bodyMatches: {
                                            """
                                            body
                                            """
                                        })
                    """# + "\n                }\n                #expect(messages.count"
                ))
            }

            /// The first closures of these helpers are not the snapshot, also if the snapshot is left out.
            @Test(arguments: [SnapshotTestingConfiguration.Record.all, .failed, .missing, .never])
            func `other closures of a helper are kept`(mode: SnapshotTestingConfiguration.Record) throws {
                let (recordings, messages) = record(mode: mode) {
                    assertLint { "let source = 1" }
                    assertFormat { "let source=1" }
                    assertWithSetUp(3)
                }
                #expect(messages.count == 3)
                let source = try String(contentsOfFile: #filePath, encoding: .utf8)
                for changed in [false, true] {
                    let result = rewrite(source, recordings, changed: changed)
                    #expect(result.unplaced.count == (mode == .all || mode == .failed ? 2 : 0))
                    let recorded = #"""
                    assertWithSetUp(3, matches: {
                                            """
                                            3
                                            """
                                        })
                    """# + "\n                }\n                #expect(messages.count == 3)"
                    #expect(result.source == (mode == .never ? source : source.replacingOccurrences(
                        of: "assertWithSetUp(3)\n                }\n                #expect(messages.count == 3)",
                        with: recorded
                    )))
                }
            }

            /// On swift-syntax versions before 602, looking for the closure crashed.
            @Test func `mismatch in a helper with functions instead of closures`() {
                func expected() -> String {
                    "expected"
                }
                let (_, messages) = record(mode: .missing) {
                    assertResponse(head: "expected", body: "body", headMatches: expected, bodyMatches: expected)
                }
                #expect(messages.count == 1)
                #expect(messages.first?.hasPrefix("Snapshot did not match. Difference: …") == true)
            }
        }
    }

    @MainActor private func assertLint(
        _ input: () -> String,
        diagnostics: @escaping () -> String = { "" },
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        function: StaticString = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        assertInlineSnapshot(
            of: "\(input().count) characters",
            as: .lines,
            options: .init(syntaxDescriptor: .init(trailingClosureLabel: "diagnostics", trailingClosureOffset: 1)),
            matches: diagnostics,
            fileID: fileID,
            file: filePath,
            function: function,
            line: line,
            column: column
        )
    }

    @MainActor private func assertFormat(
        _ input: @escaping () -> String,
        matches expected: (() -> String)? = nil,
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        function: StaticString = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        assertInlineSnapshot(
            of: input().replacingOccurrences(of: "=", with: " = "),
            as: .lines,
            options: .init(syntaxDescriptor: .init(trailingClosureOffset: 1)),
            matches: expected ?? input,
            fileID: fileID,
            file: filePath,
            function: function,
            line: line,
            column: column
        )
    }

    @MainActor private func assertWithSetUp(
        _ value: Int,
        setUp: (() -> Void)? = nil,
        matches expected: (() -> String)? = nil,
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        function: StaticString = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        setUp?()
        assertInlineSnapshot(
            of: "\(value)",
            as: .lines,
            options: .init(syntaxDescriptor: .init(trailingClosureOffset: 1)),
            matches: expected,
            fileID: fileID,
            file: filePath,
            function: function,
            line: line,
            column: column
        )
    }

    @MainActor private func assertResponse(
        head: String?,
        body: String?,
        headMatches: (() -> String)? = nil,
        bodyMatches: (() -> String)? = nil,
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        function: StaticString = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        for (offset, (value, matches, label)) in [(head, headMatches, "headMatches"), (body, bodyMatches, "bodyMatches")].enumerated() {
            assertInlineSnapshot(
                of: value,
                as: .lines,
                options: .init(
                    syntaxDescriptor: .init(trailingClosureLabel: label, trailingClosureOffset: offset)
                ),
                matches: matches,
                fileID: fileID,
                file: filePath,
                function: function,
                line: line,
                column: column
            )
        }
    }
#endif
