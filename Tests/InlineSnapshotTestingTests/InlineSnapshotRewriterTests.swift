#if canImport(Testing)
    import Foundation
    @_spi(Internals) import InlineSnapshotTesting
    import Testing

    /// Checks the source text that recording writes, without a file or a second test run.
    struct InlineSnapshotRewriterTests {
        @Test func `new trailing closure`() {
            let source = """
            func testFoo() {
                assertInlineSnapshot(of: value, as: .lines)
            }

            """
            let result = rewrite(
                source,
                [recording(of: "Hello\nWorld", in: source)]
            )
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertInlineSnapshot(of: value, as: .lines) {
                    """
                    Hello
                    World
                    """
                }
            }

            """#)
        }

        @Test func `replaced closure`() {
            let source = #"""
            func testFoo() {
                assertInlineSnapshot(of: value, as: .lines) {
                    """
                    Old
                    """
                }
                assertInlineSnapshot(of: value, as: .lines, matches: {
                    """
                    Old
                    """
                })
            }

            """#
            let result = rewrite(
                source,
                [
                    recording(of: "New", expected: "Old", in: source),
                    recording(of: "Newer", expected: "Old", occurrence: 2, in: source)
                ]
            )
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertInlineSnapshot(of: value, as: .lines) {
                    """
                    New
                    """
                }
                assertInlineSnapshot(of: value, as: .lines, matches: {
                    """
                    Newer
                    """
                })
            }

            """#)
        }

        @Test func `several trailing closures`() {
            let source = #"""
            func testFoo() {
                assertResponse {
                    request
                } head: {
                    """
                    Old
                    """
                }
            }

            """#
            let result = rewrite(
                source,
                [
                    recording(of: "New head", expected: "Old", at: "assertResponse ", label: "head", offset: 1, in: source),
                    recording(of: "New body", at: "assertResponse ", label: "body", offset: 2, in: source)
                ]
            )
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertResponse {
                    request
                } head: {
                    """
                    New head
                    """
                } body: {
                    """
                    New body
                    """
                }
            }

            """#)
        }

        @Test func `two assertions on one line`() {
            let source = """
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json); assertInlineSnapshot(of: 2, as: .json)
            }

            """
            let result = rewrite(
                source,
                [recording(of: "1", in: source), recording(of: "2", occurrence: 2, in: source)]
            )
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                assertInlineSnapshot(of: 1, as: .json) {
                    """
                    1
                    """
                }; assertInlineSnapshot(of: 2, as: .json) {
                    """
                    2
                    """
                }
            }

            """#)
        }

        @Test func `tab indentation`() {
            let source = "func testFoo() {\n\tassertInlineSnapshot(of: value, as: .lines)\n}\n"
            let result = rewrite(source, [recording(of: "a\n\nb", in: source)])
            #expect(result.unplaced == [])
            #expect(
                result.source ==
                    "func testFoo() {\n\tassertInlineSnapshot(of: value, as: .lines) {\n\t\t\"\"\"\n\t\ta\n\n\t\tb\n\t\t\"\"\"\n\t}\n}\n"
            )
        }

        @Test func `module-qualified call`() {
            let source = """
            func testFoo() {
                InlineSnapshotTesting.assertInlineSnapshot(of: value, as: .lines)
            }

            """
            let result = rewrite(source, [recording(of: "Hello", in: source)])
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() {
                InlineSnapshotTesting.assertInlineSnapshot(of: value, as: .lines) {
                    """
                    Hello
                    """
                }
            }

            """#)
        }

        @Test func `async variant`() {
            let source = """
            func testFoo() async {
                await assertInlineSnapshotAsync(of: value, as: .lines)
            }

            """
            let result = rewrite(
                source,
                [recording(of: "Hello", at: "assertInlineSnapshotAsync", in: source)]
            )
            #expect(result.unplaced == [])
            #expect(result.source == #"""
            func testFoo() async {
                await assertInlineSnapshotAsync(of: value, as: .lines) {
                    """
                    Hello
                    """
                }
            }

            """#)
        }

        @Test func `recording without an assertion is returned`() {
            let source = """
            func testFoo() {
                assertInlineSnapshot(of: value, as: .lines)
            }

            """
            var misplaced = recording(of: "Hello", in: source)
            misplaced.line = 3
            let result = rewrite(source, [misplaced])
            #expect(result.source == source)
            #expect(result.unplaced == [UnplacedInlineSnapshot(recording: misplaced, reason: .assertionNotFound)])
        }
    }

    /// Rewrites source text that is what the test was built from, unless `changed` is true.
    func rewrite(_ source: String, _ recordings: [InlineSnapshot], changed: Bool = false) -> InlineSnapshotRewrite {
        rewriteInlineSnapshots(in: source, recordings: recordings, sourceChangedSinceBuild: changed)
    }

    /// A recording made by the call that follows `callee`, where the compiler reports `#line` and
    /// `#column`: the argument list, or the trailing closure of a call without one.
    func recording(
        of actual: String?,
        expected: String? = nil,
        at callee: String = "assertInlineSnapshot",
        occurrence: Int = 1,
        label: String = InlineSnapshotSyntaxDescriptor.defaultTrailingClosureLabel,
        offset: Int = 0,
        function: String = "testFoo()",
        in source: String
    ) -> InlineSnapshot {
        let before = source.components(separatedBy: callee).prefix(occurrence).joined(separator: callee) + callee
        // NB: Split the bytes, because a string treats a carriage return and line feed as one character.
        let lines = before.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        return InlineSnapshot(
            expected: expected,
            actual: actual,
            syntaxDescriptor: InlineSnapshotSyntaxDescriptor(
                trailingClosureLabel: label,
                trailingClosureOffset: offset
            ),
            function: function,
            line: UInt(lines.count),
            column: UInt((lines.last?.count ?? 0) + 1)
        )
    }
#endif
