#if canImport(Testing)
    import Foundation
    @_spi(Internals) import InlineSnapshotTesting
    import Testing

    /// Checks that a recording lands on the assertion that made it, or is reported.
    struct InlineSnapshotPlacementTests {
        // MARK: Several processes

        /// `swift test --parallel` runs each XCTest in its own process. They all write the same file.
        @Test func `parallel processes recording into one file`() throws {
            func source(isRecorded: Bool) -> String {
                (1 ... 6).map { number in
                    let snapshot = isRecorded ? #"""
                     {
                            """
                            value \#(number)
                            """
                        }
                    """# : ""
                    return """
                    func test\(number)() {
                        assertInlineSnapshot(of: \(number), as: .lines)\(snapshot)
                    }

                    """
                }.joined(separator: "\n")
            }
            let built = source(isRecorded: false)
            let file = try TemporarySourceFile(built)
            defer { file.remove() }

            let unplaced = LockedArray<UnplacedInlineSnapshot>()
            DispatchQueue.concurrentPerform(iterations: 6) { index in
                let number = index + 1
                unplaced.append(contentsOf: writeInlineSnapshots(
                    [recording(of: "value \(number)", occurrence: number, function: "test\(number)()", in: built)],
                    toFile: file.path,
                    builtAt: file.buildDate
                ))
            }
            #expect(unplaced.elements == [])
            #expect(try file.source == source(isRecorded: true))
        }

        /// `swift test` runs XCTest and Swift Testing in two processes, and so does `--skip-build`.
        @Test func `second process without a rebuild`() throws {
            let built = """
            final class FooTests: XCTestCase {
                func testFoo() {
                    assertInlineSnapshot(of: value, as: .lines)
                }
            }

            struct BarTests {
                @Test func other() {
                    assertInlineSnapshot(of: value, as: .lines)
                }

                @Test func bar() {
                    assertInlineSnapshot(of: value, as: .lines)
                }
            }

            """
            let file = try TemporarySourceFile(built)
            defer { file.remove() }
            for recording in [
                recording(of: "xctest", in: built),
                recording(of: "swift testing", occurrence: 3, function: "bar()", in: built),
                // The first test again, still without its new expectation.
                recording(of: "xctest", in: built)
            ] {
                #expect(writeInlineSnapshots([recording], toFile: file.path, builtAt: file.buildDate) == [])
            }
            #expect(try file.source == #"""
            final class FooTests: XCTestCase {
                func testFoo() {
                    assertInlineSnapshot(of: value, as: .lines) {
                        """
                        xctest
                        """
                    }
                }
            }

            struct BarTests {
                @Test func other() {
                    assertInlineSnapshot(of: value, as: .lines)
                }

                @Test func bar() {
                    assertInlineSnapshot(of: value, as: .lines) {
                        """
                        swift testing
                        """
                    }
                }
            }

            """#)
        }

        /// The old and the new text are equal strings, but not the same snapshot.
        @Test func `text that only differs in hidden characters`() throws {
            let source = "func testFoo() {\n    assertInlineSnapshot(of: value, as: .lines) {\n        \"\"\"\n        Cafe\u{301}\n"
                + "        \"\"\"\n    }\n}\n"
            let file = try TemporarySourceFile(source)
            defer { file.remove() }
            let recording = recording(of: "Caf\u{E9}", expected: "Cafe\u{301}", in: source)
            #expect(writeInlineSnapshots([recording], toFile: file.path, builtAt: file.buildDate) == [])
            #expect(try Data(contentsOf: file.url) == Data(source.replacingOccurrences(of: "e\u{301}", with: "\u{E9}").utf8))
        }

        // MARK: Changed source

        /// The sleep's argument list starts in the same column as the assertion's.
        @Test func `line added during the run`() {
            let built = """
            func testFoo() async throws {
                try await Task.sleep(for: .seconds(1))
                assertInlineSnapshot(of: value, as: .lines)
            }

            """
            let result = rewrite("// A new line.\n" + built, [recording(of: "Hello", in: built)], changed: true)
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            // A new line.
            func testFoo() async throws {
                try await Task.sleep(for: .seconds(1))
                assertInlineSnapshot(of: value, as: .lines) {
                    """
                    Hello
                    """
                }
            }

            """#)
        }

        /// The helper is known to be one, because this file declares it, or because the call has the expectation.
        @Test(arguments: [
            """
            @MainActor private func assertCustom(of value: Int, line: UInt = #line, column: UInt = #column) {
                assertOther(of: value, line: line, column: column)
            }

            @MainActor private func assertOther(of value: Int, line: UInt = #line, column: UInt = #column) {
                assertInlineSnapshot(of: value, as: .json, line: line, column: column)
            }

            """,
            ""
        ]) func `custom helper after a line was added`(helper: String) {
            func source(_ values: [String?]) -> String {
                """
                func testFoo() {
                \(values.enumerated().map { index, value in
                    let snapshot = value.map { " {\n        \"\"\"\n        \($0)\n        \"\"\"\n    }" } ?? ""
                    return "    assertCustom(of: \(index + 1))\(snapshot)\n"
                }.joined())}

                """ + helper
            }
            let expected = helper.isEmpty ? "old" : nil
            let built = source([expected, expected])
            let recordings = [
                recording(of: "1", expected: expected, at: "assertCustom", in: built),
                recording(of: "2", expected: expected, at: "assertCustom", occurrence: 2, in: built)
            ]
            let result = rewrite("\n" + built, recordings, changed: true)
            #expect(result.unplaced == [])
            #expect(result.source == "\n" + source(["1", "2"]))
        }

        /// The recorded call can be any function here. Nothing tells that it is the helper.
        @Test func `unknown helper after a line was added`() {
            let built = """
            func testFoo() {
                assertCustom(of: 1)
            }

            """
            let recording = recording(of: "1", at: "assertCustom", in: built)
            let result = rewrite("\n" + built, [recording], changed: true)
            #expect(result.source == "\n" + built)
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: recording, reason: .assertionNotFound)])
        }

        /// The sleep is left as the only call in the column of the assertion.
        @Test func `assertion moved during the run`() {
            let built = """
            func testFoo() async throws {
                try await Task.sleep(for: .seconds(1))
                assertInlineSnapshot(of: value, as: .lines)
            }

            """
            let source = """
            func testFoo() async throws {
                try await Task.sleep(for: .seconds(1))
                if flag {
                    assertInlineSnapshot(of: value, as: .lines)
                }
            }

            """
            var recording = recording(of: "Hello", in: built)
            for column in [recording.column, 25, 20] {
                recording.column = column
                let result = rewrite(source, [recording], changed: true)
                #expect(result.source == source)
                #expect(result.unplaced == [UnplacedInlineSnapshot(recording: recording, reason: .assertionNotFound)])
            }
        }

        @Test func `changed source where either assertion can be the recorded one`() {
            let built = """
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json)
                assertInlineSnapshot(of: 2, as: .json)
            }

            """
            let first = recording(of: "1", in: built)
            let changed = rewrite("\n" + built, [first], changed: true)
            #expect(changed.source == "\n" + built)
            #expect(changed.unplaced == [UnplacedInlineSnapshot(recording: first, reason: .ambiguous)])

            let unchanged = rewrite(built, [first])
            #expect(unchanged.unplaced == [])
            #expect(unchanged.source.contains("(of: 1, as: .json) {"))
            #expect(!unchanged.source.contains("(of: 2, as: .json) {"))
        }

        @Test func `assertion in another function`() {
            let source = """
            func testBar() {
                assertInlineSnapshot(of: value, as: .lines)
            }

            """
            let recording = recording(of: "Hello", in: source)
            let result = rewrite(source, [recording], changed: true)
            #expect(result.source == source)
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: recording, reason: .assertionNotFound)])
        }

        @Test func `helper that does not pass on the function`() {
            let source = """
            func testFoo() {
                assertCustom(of: 1)
                #expect(throws: Never.self) {
                    assertCustom(of: 2)
                }
            }

            """
            let result = rewrite(source, [
                recording(of: "1", at: "assertCustom", function: "assertCustom(of:)", in: source),
                recording(of: "2", at: "    #", function: "assertCustom(of:)", in: source).movedLeft()
            ])
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertCustom(of: 1) {
                    """
                    1
                    """
                }
                #expect(throws: Never.self) {
                    assertCustom(of: 2) {
                        """
                        2
                        """
                    }
                }
            }

            """#)
        }

        /// The helper's first closure is not the expectation, but its descriptor doesn't say so.
        @Test(arguments: [
            "assertCustom { /* Code */ let a = makeValue(); return a + a }",
            "assertCustom { makeValue() }",
            "assertCustom { \"value\" }",
            "assertCustom({ makeValue() })"
        ]) func `closure that is not the expectation`(call: String) {
            let source = "func testFoo() {\n    \(call)\n}\n"
            for actual in ["Hello", "value"] {
                let callee = call.hasPrefix("assertCustom(") ? "assertCustom" : "assertCustom "
                let recording = recording(of: actual, at: callee, in: source)
                let result = rewrite(source, [recording])
                #expect(result.source == source)
                #expect(result.unplaced == [UnplacedInlineSnapshot(recording: recording, reason: .anotherClosure)])
            }
        }

        @Test(arguments: [false, true]) func `another expectation than the recorded one`(changed: Bool) {
            let source = #"""
            func testFoo() {
                assertInlineSnapshot(of: value, as: .lines) {
                    """
                    Edited
                    """
                }
            }

            """#
            for expected in ["Old", nil] {
                let recording = recording(of: "New", expected: expected, in: source)
                let result = rewrite(source, [recording], changed: changed)
                if changed || expected == nil {
                    #expect(result.source == source)
                    #expect(result.unplaced.map(\.reason) == [changed ? .expectationChanged : .anotherClosure])
                } else {
                    // The assertion is in the recorded place, so a helper gave it another text.
                    #expect(result.source == source.replacingOccurrences(of: "Edited", with: "New"))
                    #expect(result.unplaced == [])
                }
            }
        }

        // MARK: Tests with the same name

        private static let sameNames = """
        final class FooTests: XCTestCase {
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json)
            }
        }

        extension Outer {
            struct `Bar tests` {
                @Test func testFoo() {
                    if flag {
                    assertInlineSnapshot(of: 2, as: .json)
                    }
                }
            }
        }

        @Test func testFoo() {
            if flag {
                if flag {
                assertInlineSnapshot(of: 3, as: .json)
                }
            }
        }

        """.replacingOccurrences(of: "\n +assert", with: "\n        assert", options: .regularExpression)

        /// `swift test --parallel` runs each test in its own process.
        @Test(arguments: [(1, [["FooTests"]]), (2, [["Outer", "Bar tests"]]), (3, [[]])])
        func `s with the same name`(number: Int, types: [[String]]) {
            var recording = recording(of: "\(number)", occurrence: number, in: Self.sameNames)
            let ambiguous = rewrite("\n" + Self.sameNames, [recording], changed: true)
            #expect(ambiguous.unplaced.map(\.reason) == [.ambiguous])

            recording.enclosingTypes = types
            let result = rewrite("\n" + Self.sameNames, [recording], changed: true)
            #expect(result.unplaced == [])
            #expect(result.source == "\n" + Self.sameNames.replacingOccurrences(
                of: "(of: \(number), as: .json)",
                with: "(of: \(number), as: .json) {\n            \"\"\"\n            \(number)\n            \"\"\"\n        }"
            ))
        }

        /// The other test must not get the snapshot when the recorded one no longer has the assertion.
        @Test func `with the same name and without the assertion`() {
            let source = Self.sameNames.replacingOccurrences(of: "assertInlineSnapshot(of: 1, as: .json)", with: "")
            var recording = recording(of: "1", in: Self.sameNames)
            recording.enclosingTypes = [["FooTests"]]
            let result = rewrite(source, [recording], changed: true)
            #expect(result.source == source)
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: recording, reason: .assertionNotFound)])
        }

        @Test func `overridden test`() {
            let built = """
            class FooTests: XCTestCase {
                func testFoo() {
                    assertInlineSnapshot(of: 1, as: .json)
                }
            }

            final class BarTests: FooTests {
                override func testFoo() {
                    super.testFoo()
                    assertInlineSnapshot(of: 2, as: .json)
                }
            }

            """
            var recordings = [recording(of: "1", in: built), recording(of: "2", occurrence: 2, in: built)]
            for index in recordings.indices {
                recordings[index].enclosingTypes = [["BarTests"], ["FooTests"]]
            }
            let one = rewrite("\n" + built, [recordings[0]], changed: true)
            #expect(one.source == "\n" + built)
            #expect(one.unplaced == [UnplacedInlineSnapshot(recording: recordings[0], reason: .ambiguous)])

            let both = rewrite("\n" + built, recordings, changed: true)
            #expect(both.unplaced == [])
            #expect(both.source.contains("(of: 1, as: .json) {\n            \"\"\"\n            1\n"))
            #expect(both.source.contains("(of: 2, as: .json) {\n            \"\"\"\n            2\n"))
        }

        /// The test and the function with its assertion can be in different types.
        @Test func `function in another type than the test`() {
            let built = """
            extension Page {
                func testFoo() {
                    assertInlineSnapshot(of: 1, as: .json)
                }
            }

            """
            var recording = recording(of: "1", in: built)
            recording.enclosingTypes = [["FooTests"]]
            let result = rewrite("\n" + built, [recording], changed: true)
            #expect(result.unplaced == [])
            #expect(result.source.contains("(of: 1, as: .json) {"))
        }

        enum Nested {
            struct `Raw tests` {
                @Test func `raw name`() throws {
                    let test = try RunningTest(#require(Test.current))
                    #expect(test.types(declaring: #function) == [["InlineSnapshotPlacementTests", "Nested", "Raw tests"]])
                    #expect(test.types(declaring: "helper()") == [])
                }

                @Test(arguments: [1]) func parameterized(with _: Int) throws {
                    let test = try RunningTest(#require(Test.current))
                    #expect(test.types(declaring: #function) == [["InlineSnapshotPlacementTests", "Nested", "Raw tests"]])
                }
            }
        }

        // MARK: Recordings that used to block the rest of the file

        @Test func `misplaced recording does not affect the others`() {
            let source = """
            func testFoo() {
                print(value)
                assertInlineSnapshot(of: value, as: .lines)
            }

            """
            var misplaced = recording(of: "Lost", at: "print", in: source)
            misplaced.column += 1
            let result = rewrite(source, [misplaced, recording(of: "Hello", in: source)])
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: misplaced, reason: .assertionNotFound)])
            #expect(result.source == #"""
            func testFoo() {
                print(value)
                assertInlineSnapshot(of: value, as: .lines) {
                    """
                    Hello
                    """
                }
            }

            """#)
        }

        /// The compiler reports the position of `#expect` for everything inside of it.
        @Test(arguments: [false, true]) func `assertion inside a macro`(changed: Bool) {
            let source = """
            @Test func testFoo() {
                #expect(throws: Never.self) {
                    assertInlineSnapshot(of: User(id: 1), as: .lines)
                }
                assertInlineSnapshot(of: value, as: .lines)
            }

            """
            let result = rewrite(
                source,
                [recording(of: "inside", at: "    #", in: source).movedLeft(), recording(of: "after", occurrence: 2, in: source)],
                changed: changed
            )
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            @Test func testFoo() {
                #expect(throws: Never.self) {
                    assertInlineSnapshot(of: User(id: 1), as: .lines) {
                        """
                        inside
                        """
                    }
                }
                assertInlineSnapshot(of: value, as: .lines) {
                    """
                    after
                    """
                }
            }

            """#)
        }

        @Test func `two assertions inside one macro`() {
            let source = """
            @Test func testFoo() {
                #expect(throws: Never.self) {
                    assertInlineSnapshot(of: 1, as: .lines)
                    assertInlineSnapshot(of: 2, as: .lines)
                }
            }

            """
            let recording = recording(of: "1", at: "    #", in: source).movedLeft()
            let result = rewrite(source, [recording])
            #expect(result.source == source)
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: recording, reason: .ambiguous)])
        }

        @Test func `assertion inside a helper's closure`() {
            let source = """
            func testFoo() {
                assertCustom {
                    assertInlineSnapshot(of: value, as: .lines)
                    return value
                }
            }

            """
            let result = rewrite(source, [
                recording(of: "outer", at: "assertCustom ", label: "is", offset: 1, in: source),
                recording(of: "inner", in: source)
            ])
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertCustom {
                    assertInlineSnapshot(of: value, as: .lines) {
                        """
                        inner
                        """
                    }
                    return value
                } is: {
                    """
                    outer
                    """
                }
            }

            """#)
        }

        @Test func `assertion inside a replaced expectation`() {
            let source = """
            func testFoo() {
                assertCustom(of: 1) {
                    assertInlineSnapshot(of: 2, as: .json)
                    return old
                }
            }

            """
            let inner = recording(of: "2", in: source)
            let result = rewrite(source, [inner, recording(of: "1", expected: "old", at: "assertCustom", in: source)])
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: inner, reason: .assertionNotFound)])
            #expect(result.source == #"""
            func testFoo() {
                assertCustom(of: 1) {
                    """
                    1
                    """
                }
            }

            """#)
        }

        @Test func `assertions inside a call chain`() {
            let source = """
            func testFoo() {
                assertCustom(of: 1).forEach { value in
                    assertInlineSnapshot(of: value, as: .lines)
                }.assertCustom(of: 2)
            }

            """
            let result = rewrite(source, [
                recording(of: "1", at: "assertCustom", in: source),
                recording(of: "inner", in: source),
                recording(of: "2", at: "assertCustom", occurrence: 2, in: source)
            ])
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertCustom(of: 1) {
                    """
                    1
                    """
                }.forEach { value in
                    assertInlineSnapshot(of: value, as: .lines) {
                        """
                        inner
                        """
                    }
                }.assertCustom(of: 2) {
                    """
                    2
                    """
                }
            }

            """#)
        }

        @Test func `two assertions on one line that run in reverse order`() {
            let source = """
            func testFoo() {
                defer { assertInlineSnapshot(of: 1, as: .json) }; assertInlineSnapshot(of: 2, as: .json)
            }

            """
            let result = rewrite(source, [recording(of: "2", occurrence: 2, in: source), recording(of: "1", in: source)])
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                defer { assertInlineSnapshot(of: 1, as: .json) {
                    """
                    1
                    """
                } }; assertInlineSnapshot(of: 2, as: .json) {
                    """
                    2
                    """
                }
            }

            """#)
        }

        @Test func `deeply nested assertion`() {
            let depth = 60
            let source = """
            func testFoo() {
            \(String(repeating: "run { ", count: depth))
                assertInlineSnapshot(of: 1, as: .json)
            \(String(repeating: "}", count: depth))
                assertInlineSnapshot(of: 2, as: .json)
            }

            """
            let result = rewrite(source, [recording(of: "1", in: source), recording(of: "2", occurrence: 2, in: source)])
            #expect(result.unplaced == [])
            #expect(result.source == source.replacingOccurrences(
                of: #"of: (\d), as: \.json\)"#,
                with: """
                of: $1, as: .json) {
                        \"""
                        $1
                        \"""
                    }
                """,
                options: .regularExpression
            ))
        }

        /// The names that `#function` has, as printed by a compiled program.
        @Test(arguments: [
            ("func `raw name`() { ASSERT }", "raw name()"),
            ("func `class`(_ a: Int, b c: Int, d: Int...) { ASSERT }", "class(_:b:d:)"),
            ("func outer() { func inner(a: Int) { ASSERT } }", "inner(a:)"),
            ("func outer() { let x = ASSERT }", "outer()"),
            ("func outer() { var x: Bool { ASSERT } }", "x"),
            ("struct S { init?(a: Int, _ b: Int) { ASSERT } }", "init(a:_:)"),
            ("class C { deinit { ASSERT } }", "deinit"),
            ("struct S { subscript(_ i: Int, x y: Int, z: Int) -> Bool { ASSERT } }", "subscript(_:x:_:)"),
            ("struct S { static func + (l: S, r: S) -> Bool { ASSERT } }", "+(_:_:)"),
            ("struct S { var getter: Bool { get { ASSERT } set {} } }", "getter"),
            ("struct S { lazy var closure: Bool = { ASSERT }() }", "closure"),
            ("struct S { let stored = ASSERT }", "S"),
            ("extension A.S { static let stored = ASSERT }", "S")
        ]) func `enclosing function`(source: String, function: String) {
            let source = source.replacingOccurrences(of: "ASSERT", with: "assertInlineSnapshot(of: 1, as: .json)")
            let result = rewrite(source, [recording(of: "1", function: function, in: source)])
            #expect(result.unplaced == [])
            #expect(result.source != source)
        }
    }

    @Test func `top-level test`() throws {
        let test = try RunningTest(#require(Test.current))
        #expect(test.types(declaring: #function) == [[]])
    }

    private extension InlineSnapshot {
        /// Moves the recording from the character after its marker to the marker's last character.
        func movedLeft() -> Self {
            var copy = self
            copy.column -= 1
            return copy
        }
    }

    /// A source file that tests in this process can rewrite.
    struct TemporarySourceFile {
        let url: URL
        /// The date of a test binary that was built from the file.
        let buildDate: Date

        var path: String {
            url.path
        }

        var source: String {
            get throws { try String(contentsOf: url, encoding: .utf8) }
        }

        init(_ source: String) throws {
            self.url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).swift")
            try Data(source.utf8).write(to: url)
            self.buildDate = Date()
            try FileManager.default.setAttributes(
                [.modificationDate: buildDate.addingTimeInterval(-60)],
                ofItemAtPath: url.path
            )
        }

        func remove() {
            try? FileManager.default.removeItem(at: url)
        }
    }

    final class LockedArray<Element: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [Element] = []

        var elements: [Element] {
            lock.withLock { storage }
        }

        func append(contentsOf elements: [Element]) {
            lock.withLock { storage += elements }
        }
    }
#endif
