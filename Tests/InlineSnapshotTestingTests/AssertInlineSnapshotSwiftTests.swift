#if canImport(Testing)
    import Foundation
    import InlineSnapshotTesting
    import SnapshotTesting
    import SnapshotTestingCustomDump
    import Testing

    extension BaseSuite {
        @MainActor struct AssertInlineSnapshotTests {
            @Test func `inline snapshot`() {
                assertInlineSnapshot(of: ["Hello", "World"], as: .customDump) {
                    """
                    [
                      [0]: "Hello",
                      [1]: "World"
                    ]
                    """
                }
            }

            @Test(.snapshots(record: .missing)) func `inline snapshot failure`() {
                withKnownIssue {
                    assertInlineSnapshot(of: ["Hello", "World"], as: .customDump) {
                        """
                        [
                          [0]: "Hello"
                        ]
                        """
                    }
                } matching: { issue in
                    issue.description.hasSuffix(
                        """
                        Snapshot did not match. Difference: …

                          @@ −1,3 +1,4 @@
                           [
                          −  [0]: "Hello"
                          +  [0]: "Hello",
                          +  [1]: "World"
                           ]
                        """
                    )
                }
            }

            @Test(.snapshots(record: .missing)) func `hidden Unicode difference fails`() {
                withKnownIssue {
                    assertInlineSnapshot(of: "Caf\u{E9}", as: .lines) {
                        "Cafe\u{301}"
                    }
                } matching: { issue in
                    issue.description.contains("@@ −1,1 +1,1 @@")
                }
            }

            @Test func `async inline snapshot`() async {
                var value = "Loading"
                Task { @MainActor in value = "Loaded" }

                await assertInlineSnapshotAsync(
                    of: (),
                    as: .wait(for: 0.1, on: Snapshotting(pathExtension: "txt", diffing: .lines) { _ in value })
                ) {
                    """
                    Loaded
                    """
                }
            }

            @Test(.snapshots(record: .never)) func `async inline snapshot timeout`() async {
                let neverCompletes = Snapshotting<Void, String>(
                    pathExtension: "txt",
                    diffing: .lines,
                    asyncSnapshot: { _ in Async { _ in } }
                )
                await withKnownIssue {
                    await assertInlineSnapshotAsync(of: (), as: neverCompletes, options: .init(timeout: 0.1)) {
                        "Hello"
                    }
                } matching: { issue in
                    issue.description.contains("Exceeded timeout of 0.1 seconds waiting for snapshot.")
                }
            }

            @Test func `inline snapshot named trailing closure`() {
                assertInlineSnapshot(
                    of: ["Hello", "World"], as: .customDump,
                    matches: {
                        """
                        [
                          [0]: "Hello",
                          [1]: "World"
                        ]
                        """
                    }
                )
            }

            @Test func `inline snapshot escaping`() {
                assertInlineSnapshot(of: "Hello\"\"\"#, world", as: .lines) {
                    ##"""
                    Hello"""#, world
                    """##
                }
            }

            @Test func `custom inline snapshot`() {
                assertCustomInlineSnapshot {
                    "Hello"
                } is: {
                    """
                    "Hello"
                    """
                }
            }

            @Test func `custom inline snapshot multiline`() {
                assertCustomInlineSnapshot {
                    """
                    "Hello"
                    "World"
                    """
                } is: {
                    #"""
                    """
                    "Hello"
                    "World"
                    """
                    """#
                }
            }

            @Test func `custom inline snapshot single trailing closure`() {
                assertCustomInlineSnapshot(of: "Hello") {
                    """
                    "Hello"
                    """
                }
            }

            @Test func `custom inline snapshot multiline single trailing closure`() {
                assertCustomInlineSnapshot(
                    of: "Hello"
                ) {
                    """
                    "Hello"
                    """
                }
            }

            @Test func `custom inline snapshot no trailing closure`() {
                assertCustomInlineSnapshot(
                    of: { "Hello" },
                    is: {
                        """
                        "Hello"
                        """
                    }
                )
            }

            @Test func `argumentless inline snapshot`() {
                func assertArgumentlessInlineSnapshot(
                    expected: (() -> String)? = nil,
                    fileID: StaticString = #fileID,
                    filePath: StaticString = #filePath,
                    function: StaticString = #function,
                    line: UInt = #line,
                    column: UInt = #column
                ) {
                    assertInlineSnapshot(
                        of: "Hello",
                        as: .customDump,
                        options: .init(
                            syntaxDescriptor: .init(
                                trailingClosureLabel: "is",
                                trailingClosureOffset: 1
                            )
                        ),
                        matches: expected,
                        fileID: fileID,
                        file: filePath,
                        function: function,
                        line: line,
                        column: column
                    )
                }

                assertArgumentlessInlineSnapshot {
                    """
                    "Hello"
                    """
                }
            }

            @Test func `multiple inline snapshots`() {
                func assertResponse(
                    of url: () -> String,
                    head: (() -> String)? = nil,
                    body: (() -> String)? = nil,
                    fileID: StaticString = #fileID,
                    filePath: StaticString = #filePath,
                    function: StaticString = #function,
                    line: UInt = #line,
                    column: UInt = #column
                ) {
                    assertInlineSnapshot(
                        of: """
                        HTTP/1.1 200 OK
                        Content-Type: text/html; charset=utf-8
                        """,
                        as: .lines,
                        message: "Head did not match",
                        options: .init(
                            syntaxDescriptor: .init(
                                trailingClosureLabel: "head",
                                trailingClosureOffset: 1
                            )
                        ),
                        matches: head,
                        fileID: fileID,
                        file: filePath,
                        function: function,
                        line: line,
                        column: column
                    )
                    assertInlineSnapshot(
                        of: """
                        <!doctype html>
                        <html lang="en">
                        <head>
                          <meta charset="utf-8">
                          <title>Point-Free</title>
                          <link rel="stylesheet" href="style.css">
                        </head>
                        <body>
                          <p>What's the point?</p>
                        </body>
                        </html>
                        """,
                        as: .lines,
                        message: "Body did not match",
                        options: .init(
                            syntaxDescriptor: .init(
                                trailingClosureLabel: "body",
                                trailingClosureOffset: 2
                            )
                        ),
                        matches: body,
                        fileID: fileID,
                        file: filePath,
                        function: function,
                        line: line,
                        column: column
                    )
                }

                assertResponse {
                    """
                    https://www.pointfree.co/
                    """
                } head: {
                    """
                    HTTP/1.1 200 OK
                    Content-Type: text/html; charset=utf-8
                    """
                } body: {
                    """
                    <!doctype html>
                    <html lang="en">
                    <head>
                      <meta charset="utf-8">
                      <title>Point-Free</title>
                      <link rel="stylesheet" href="style.css">
                    </head>
                    <body>
                      <p>What's the point?</p>
                    </body>
                    </html>
                    """
                }
            }

            @Test func `async throwing`() async throws {
                func assertAsyncThrowingInlineSnapshot(
                    of value: () -> String,
                    is expected: (() -> String)? = nil,
                    fileID: StaticString = #fileID,
                    filePath: StaticString = #filePath,
                    function: StaticString = #function,
                    line: UInt = #line,
                    column: UInt = #column
                ) async throws {
                    assertInlineSnapshot(
                        of: value(),
                        as: .customDump,
                        options: .init(
                            syntaxDescriptor: .init(
                                trailingClosureLabel: "is",
                                trailingClosureOffset: 1
                            )
                        ),
                        matches: expected,
                        fileID: fileID,
                        file: filePath,
                        function: function,
                        line: line,
                        column: column
                    )
                }

                try await assertAsyncThrowingInlineSnapshot {
                    "Hello"
                } is: {
                    """
                    "Hello"
                    """
                }
            }

            @Test func `nested in closure function`() {
                func withDependencies(operation: () -> Void) {
                    operation()
                }

                withDependencies {
                    assertInlineSnapshot(of: "Hello", as: .customDump) {
                        """
                        "Hello"
                        """
                    }
                }
            }

            @Test func `carriage return inline snapshot`() {
                assertInlineSnapshot(of: "This is a line\r\nAnd this is a line\r\n", as: .lines) {
                    """
                    This is a line\r
                    And this is a line\r

                    """
                }
            }

            @Test func `carriage return raw inline snapshot`() {
                assertInlineSnapshot(of: "\"\"\"#This is a line\r\nAnd this is a line\r\n", as: .lines) {
                    ##"""
                    """#This is a line\##r
                    And this is a line\##r

                    """##
                }
            }
        }
    }

    @MainActor private func assertCustomInlineSnapshot(
        of value: String,
        is expected: (() -> String)? = nil,
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        function: StaticString = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        assertCustomInlineSnapshot(
            of: { value },
            is: expected,
            fileID: fileID,
            filePath: filePath,
            function: function,
            line: line,
            column: column
        )
    }

    @MainActor private func assertCustomInlineSnapshot(
        of value: () -> String,
        is expected: (() -> String)? = nil,
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        function: StaticString = #function,
        line: UInt = #line,
        column: UInt = #column
    ) {
        assertInlineSnapshot(
            of: value(),
            as: .customDump,
            options: .init(
                syntaxDescriptor: .init(
                    trailingClosureLabel: "is",
                    trailingClosureOffset: 1
                )
            ),
            matches: expected,
            fileID: fileID,
            file: filePath,
            function: function,
            line: line,
            column: column
        )
    }

#endif
