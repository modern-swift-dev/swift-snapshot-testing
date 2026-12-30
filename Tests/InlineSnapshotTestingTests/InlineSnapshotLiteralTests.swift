#if canImport(Testing)
    import Foundation
    @_spi(Internals) import InlineSnapshotTesting
    import SwiftParser
    import SwiftSyntax
    import Testing

    /// Checks that recorded text is written as a string literal with exactly that text.
    struct InlineSnapshotLiteralTests {
        @Test func `literal values`() {
            var texts = [
                "", "\n", "\n\n", " ", "\t", "  a\n\tb  \n", "a\r\nb\r", "Hello", "é e\u{301} 👩‍👩‍👧 \u{A0}\u{2028}\u{FEFF}",
                "a\\#nb", "abc\\#", "\\#(foo)", "\\(foo)", "\\##(foo) \"\"\"#", "\\u{41} \\#u{41}",
                "\"\"\"\"#", "\"\"\"\"\"#", "\"\"\"\"\"\"##", "\"\"", "let a = #\"\\#(b)\"#",
                "\u{1B}[31mred\u{1B}[0m", "\u{1B}[31m\\#(red) \"\"\"#", "\u{7}\u{8}\u{B}\u{C}\u{7F}", "\u{0}"
            ]
            texts += (0 ..< 0x20).map { "a\(Unicode.Scalar(UInt8($0)))b" }

            // All short combinations of the characters that end or escape something in a literal.
            var combinations = [""]
            for _ in 1 ... 4 {
                combinations = combinations.flatMap { text in ["\\", "\"", "#", "n", "\n"].map { text + $0 } }
                texts += combinations
            }
            texts += ["\"\"\"\"#", "\"\"\"\"\"#", "\"\"\"##", "\\##\"\"\"###\\####"].flatMap { [$0, "a" + $0 + "b", $0 + "\n" + $0] }

            let source = "func testFoo() {\n"
                + String(repeating: "    assertInlineSnapshot(of: value, as: .lines)\n", count: texts.count)
                + "}\n"
            let result = rewrite(source, texts.enumerated().map { index, text in
                InlineSnapshot(
                    expected: nil,
                    actual: text,
                    syntaxDescriptor: InlineSnapshotSyntaxDescriptor(),
                    function: "testFoo()",
                    line: UInt(index + 2),
                    column: 25
                )
            })
            #expect(result.unplaced == [])
            #expect(!result.source.unicodeScalars.contains { $0.value < 0x20 && $0 != "\n" && $0 != "\t" || $0 == "\u{7F}" })

            let sourceFile = Parser.parse(source: result.source)
            #expect(!sourceFile.hasError)
            let literals = LiteralCollector(viewMode: .sourceAccurate)
            literals.walk(sourceFile)
            #expect(literals.values.count == texts.count)
            for (value, text) in zip(literals.values, texts) {
                #expect(value.map { Array($0.unicodeScalars) } == Array(text.unicodeScalars))
            }
        }

        @Test(arguments: [
            ("Hello \"World\" #1", ["\"\"\"", "Hello \"World\" #1", "\"\"\""]),
            ("a\\nb", ["#\"\"\"", "a\\nb", "\"\"\"#"]),
            ("Hello\"\"\"#, world", ["##\"\"\"", "Hello\"\"\"#, world", "\"\"\"##"]),
            ("a\r\nb\tc", ["\"\"\"", "a\\r", "b\tc", "\"\"\""]),
            ("\\\r\n", ["#\"\"\"", "\\\\#r", "", "\"\"\"#"]),
            ("\u{1B}[0m", ["\"\"\"", "\\u{1B}[0m", "\"\"\""]),
            ("\\\u{7}", ["#\"\"\"", "\\\\#u{7}", "\"\"\"#"])
        ]) func `literal form`(text: String, lines: [String]) {
            let source = "func testFoo() {\n    assertInlineSnapshot(of: value, as: .lines)\n}\n"
            let result = rewrite(source, [recording(of: text, in: source)])
            let expected = lines.map { $0.isEmpty ? "" : "        " + $0 }.joined(separator: "\n")
            #expect(result.source ==
                "func testFoo() {\n    assertInlineSnapshot(of: value, as: .lines) {\n\(expected)\n    }\n}\n")
        }
    }

    private final class LiteralCollector: SyntaxVisitor {
        var values: [String?] = []

        override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
            values.append(node.representedLiteralValue)
            return .skipChildren
        }
    }
#endif
