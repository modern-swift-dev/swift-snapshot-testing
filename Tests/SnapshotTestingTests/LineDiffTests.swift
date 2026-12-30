#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing

    extension BaseSuite {
        /// The comparison used by all text strategies.
        @MainActor struct LineDiffTests {
            @Test func `hidden Unicode differences fail`() {
                #expect(message("Caf\u{E9}\nTea", "Cafe\u{301}\nTea") == """
                @@ \u{2212}1,2 +1,2 @@
                \u{2212}Caf\u{E9}
                +Cafe\u{301}
                \u{2007}Tea

                Some lines look the same, but consist of different Unicode characters, like:
                \u{2212}Caf\\u{00E9}
                +Cafe\\u{0301}
                """)
                #expect(patch("Caf\u{E9}", "Cafe\u{301}") == """
                @@ \u{2212}1,1 +1,1 @@
                \u{2212}Caf\u{E9}
                +Cafe\u{301}
                """)
                #expect(message("\u{212B}", "\u{C5}") != nil)
                #expect(message("one", "\u{FEFF}one") != nil)
            }

            @Test func `lines that start with a combining character are shown`() {
                #expect(message("one\n\u{301}two", "one\n\u{302}two") == """
                @@ \u{2212}1,2 +1,2 @@
                \u{2007}one
                \u{2212}\u{301}two
                +\u{302}two
                """)
            }

            @Test func `trailing spaces are marked`() {
                #expect(message("a \nb\u{AC}", "a \u{AC}\nb") == """
                @@ \u{2212}1,2 +1,2 @@
                \u{2212}a \u{AC}
                \u{2212}b\u{AC}
                +a \u{AC}\u{AC}
                +b
                """)
            }

            @Test(arguments: ["", "x", "\u{301}", "\u{200D}", "\t"]) func `line endings are equivalent`(next: String) {
                let texts = ["\n", "\r\n", "\r"].map { "one\($0)\(next)two\($0)\($0)\(next)" }
                for text in texts {
                    for other in texts {
                        #expect(message(text, other) == nil)
                    }
                    #expect(message(text, "one\n\(next)two\n\(next)") != nil)
                    #expect(message(text, text + "\n\n") != nil)
                }
                #expect(message("one\n\rtwo", "one\n\ntwo") == nil)
                #expect(message("one\ntwo", "one\u{2028}two") != nil)
                #expect(message("one\ntwo", "one\u{85}two") != nil)
                #expect(message("one\ntwo", "one\u{B}two") != nil)
            }

            @Test func `generated diffs turn the old text into the new text`() throws {
                var generator = SeededGenerator(state: 97)
                let lines = [
                    "", " ", "  ", "a", "a ", "a \u{AC}", "\u{AC}", "\u{AC}\u{AC}", "\u{E9}", "e\u{301}", "\u{301}",
                    "\u{2212}", "+", "\u{2007}", "@@ \u{2212}1,1 +1,1 @@", "{", "}", "},", "\t", "\u{FEFF}", "👩‍👩‍👧", "\u{200D}x"
                ]
                for _ in 0 ..< 1500 {
                    // A small vocabulary makes the text repetitive.
                    let vocabulary = lines.shuffled(using: &generator).prefix(.random(in: 1 ... lines.count, using: &generator))
                    let old = (0 ..< Int.random(in: 1 ... 40, using: &generator)).map { _ in
                        vocabulary.randomElement(using: &generator) ?? ""
                    }
                    var new = old
                    for _ in 0 ..< Int.random(in: 0 ... 6, using: &generator) {
                        let index = Int.random(in: 0 ... new.count, using: &generator)
                        if Bool.random(using: &generator), index < new.count {
                            new.remove(at: index)
                        } else {
                            new.insert(lines.randomElement(using: &generator) ?? "", at: index)
                        }
                    }
                    let oldText = old.joined(separator: "\n")
                    let newText = new.joined(separator: "\n")
                    guard !oldText.utf8.elementsEqual(newText.utf8) else {
                        #expect(message(oldText, newText) == nil)
                        continue
                    }
                    let patch = try #require(patch(oldText, newText))
                    let result = try apply(patch, to: oldText)
                    try #require(result.utf8.elementsEqual(newText.utf8), "\(patch)")
                }
            }

            @Test func `repetitive text is compared quickly`() throws {
                func json(count: Int, value: (Int) -> Int) -> String {
                    let objects = (0 ..< count).map {
                        "  {\n    \"active\" : true,\n    \"id\" : \(value($0)),\n    \"tags\" : [\n\n    ]\n  }"
                    }
                    return "[\n" + objects.joined(separator: ",\n") + "\n]"
                }
                // 5,600 lines with different, few different, removed and reordered values.
                let old = json(count: 800) { $0 }
                let changes = [
                    json(count: 800) { $0 + 10000 },
                    json(count: 800) { $0 % 100 == 0 ? $0 + 10000 : $0 },
                    json(count: 799) { $0 + 1 },
                    json(count: 800) { 799 - $0 }
                ]
                for new in changes {
                    try expectFastDiff(old, new)
                }
            }

            @Test(arguments: [1, 2, 20]) func `reordered text is compared quickly`(repetitions: Int) throws {
                var generator = SeededGenerator(state: 98)
                let lines = (0 ..< 20000).map { "\($0 / repetitions)" }
                try expectFastDiff(
                    lines.shuffled(using: &generator).joined(separator: "\n"),
                    lines.shuffled(using: &generator).joined(separator: "\n")
                )
                try expectFastDiff(lines.joined(separator: "\n"), lines.reversed().joined(separator: "\n"))
            }

            @Test func `few changes of a long repetitive text have a short diff`() throws {
                var generator = SeededGenerator(state: 99)
                let old = (0 ..< 20000).map { _ in "\(Int.random(in: 0 ..< 5, using: &generator))" }
                var new = old
                for _ in 0 ..< 100 {
                    new.remove(at: Int.random(in: 0 ..< new.count, using: &generator))
                }
                let patch = try expectFastDiff(old.joined(separator: "\n"), new.joined(separator: "\n"))
                #expect(patch.split(separator: "\n").count { $0.hasPrefix("\u{2212}") } == 100)
            }

            @Test func `equal text is compared quickly`() {
                let text = String(repeating: "    \"key\" : \"value\",\n", count: 500_000)
                let duration = ContinuousClock().measure {
                    #expect(message(text, String(bytes: Array(text.utf8), encoding: .utf8) ?? "") == nil)
                }
                #expect(duration < .milliseconds(500))
            }

            @discardableResult private func expectFastDiff(_ old: String, _ new: String) throws -> String {
                var result: String?
                let duration = ContinuousClock().measure { result = patch(old, new) }
                #expect(duration < .seconds(1))
                let patch = try #require(result)
                #expect(try apply(patch, to: old) == new)
                return patch
            }

            private func message(_ old: String, _ new: String) -> String? {
                Diffing<String>.lines.diffV2(old, new)?.0
            }

            private func patch(_ old: String, _ new: String) -> String? {
                guard case let .data(data, name: "difference.patch") = Diffing<String>.lines.diffV2(old, new)?.1.first else {
                    return nil
                }
                return String(bytes: data, encoding: .utf8)
            }

            /// Applies a patch like the `patch` tool does, but requires that everything matches.
            private func apply(_ patch: String, to text: String) throws -> String {
                let old = split(text)
                var new: [Substring.UnicodeScalarView] = []
                var oldIndex = 0
                var expectedEnd = (old: 0, new: 0)
                for line in split(patch) {
                    if line.starts(with: "@@ ".unicodeScalars) {
                        #expect(expectedEnd == (oldIndex, new.count))
                        // `@@ −first,count +first,count @@`
                        let numbers = String(line).split { !$0.isASCII || !$0.isNumber }.compactMap { Int($0) }
                        try #require(numbers.count == 4)
                        try #require(numbers[0] - 1 >= oldIndex && numbers[0] - 1 <= old.count)
                        new += old[oldIndex ..< numbers[0] - 1]
                        oldIndex = numbers[0] - 1
                        #expect(numbers[2] - 1 == new.count)
                        expectedEnd = (oldIndex + numbers[1], new.count + numbers[3])
                        continue
                    }
                    var content = line.dropFirst()
                    if content.last == "\u{AC}", content.last(where: { $0 != "\u{AC}" }) == " " {
                        content.removeLast()
                    }
                    if line.first != "+" {
                        try #require(oldIndex < old.count && old[oldIndex].elementsEqual(content))
                        oldIndex += 1
                    }
                    if line.first != "\u{2212}" {
                        new.append(content)
                    }
                    try #require(["+", "\u{2212}", "\u{2007}"].contains(line.first))
                }
                #expect(expectedEnd == (oldIndex, new.count))
                new += old[oldIndex...]
                return new.map { String($0) }.joined(separator: "\n")
            }

            private func split(_ text: String) -> [Substring.UnicodeScalarView] {
                text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
            }
        }
    }

    /// A linear congruential generator, so that every run tests the same texts.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 32)
        }
    }
#endif
