import Foundation
import ModernCustomDump
import Testing

#if canImport(CoreGraphics)
    public import CoreGraphics
#endif

struct StableDumpTests {
    #if os(macOS)
        private static let locales = [
            "en_US", "ar_EG", "de_DE", "fa_IR", "ja_JP@calendar=japanese", "th_TH@calendar=buddhist"
        ]
    #elseif os(Linux)
        /// The current locale of Foundation is always this one, whatever the environment says.
        private static let locales = ["en_001"]
    #endif

    #if os(macOS) || os(Linux)
        @Test(arguments: locales)
        func `a dump is the same in every locale and calendar`(identifier: String) async throws {
            // The locale of a process cannot change after its first use, so every locale gets a process.
            let result = await #expect(
                processExitsWith: .success,
                observing: [\.standardOutputContent]
            ) { [identifier = identifier as String] in
                #if os(macOS)
                    UserDefaults.standard.setVolatileDomain(
                        ["AppleLocale": identifier, "AppleLanguages": [String(identifier.prefix(2))]],
                        forName: UserDefaults.argumentDomain
                    )
                #endif
                #expect(Locale.current.identifier.hasPrefix(identifier.prefix(5)))
                var calendar = Calendar(identifier: .gregorian)
                calendar.locale = Locale(identifier: "en_US")
                calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
                customDump(
                    [
                        Date(timeIntervalSince1970: 1_234_567_890.123),
                        Data([1, 2, 3]),
                        Data(repeating: 1, count: 1234),
                        Duration.seconds(1_000_000) + .microseconds(1500),
                        calendar,
                        Decimal(string: "1234.5") as Any,
                        NSNumber(value: 1234.5)
                    ] as [Any]
                )
            }
            let bytes = try #require(result).standardOutputContent
            let output = try #require(String(bytes: bytes, encoding: .utf8))
            #expect(
                output.contains(
                    """
                    [
                      [0]: Date(2009-02-13T23:31:30.123Z),
                      [1]: Data(3 bytes, 0x010203),
                      [2]: Data(1234 bytes, 0x01010101010101010101010101010101…, checksum 0xc7ad6a7d0d4c5207),
                      [3]: 11 days, 13 hours, 46 minutes, 40 seconds, 1 millisecond, 500 microseconds,
                      [4]: Calendar(
                        identifier: .gregorian,
                        locale: Locale(en_US),
                        timeZone: TimeZone(identifier: "America/New_York"),
                        firstWeekday: 1,
                        minimumDaysInFirstWeek: 1
                      ),
                      [5]: 1234.5,
                      [6]: 1234.5
                    ]
                    """
                ),
                "\(output)"
            )
        }
    #endif

    @Test func `different data is printed differently`() {
        #expect(String(customDumping: Data()) == "Data(0 bytes)")
        #expect(String(customDumping: Data([0x0F])) == "Data(1 byte, 0x0f)")
        #expect(String(customDumping: Data("a".utf8)) != String(customDumping: Data("b".utf8)))
        let long = Data(repeating: 0, count: 100)
        #expect(String(customDumping: long) != String(customDumping: long.dropLast() + [1]))
    }

    @Test func `dates have microseconds when they need them`() {
        func dump(_ interval: TimeInterval) -> String {
            String(customDumping: Date(timeIntervalSince1970: interval))
        }
        #expect(dump(1.5) == "Date(1970-01-01T00:00:01.500Z)")
        #expect(dump(1.5004) == "Date(1970-01-01T00:00:01.500400Z)")
        #expect(dump(-0.25) == "Date(1969-12-31T23:59:59.750Z)")
        #expect(dump(0.99999999) == "Date(1970-01-01T00:00:01.000Z)")
        #expect(String(customDumping: Date.distantPast) == "Date(0001-01-01T00:00:00.000Z)")
        #expect(dump(.infinity) == "Date(inf)")
    }

    @Test func `a nested nil is not the same as nil`() {
        #expect(String(customDumping: Int??.none) == "nil")
        #expect(String(customDumping: Int??.some(nil)) == "Optional(nil)")
        #expect(String(customDumping: Int???.some(.some(nil))) == "Optional(Optional(nil))")
        #expect(String(customDumping: Int??.some(1)) == "1")
        expectNoDifference(diff(Int??.none, .some(nil)), "- nil\n+ Optional(nil)")
    }

    @Test func `a range that was not found says so`() {
        #expect(String(customDumping: NSRange(location: 1, length: 2)) == "1..<3")
        #expect(
            String(customDumping: NSRange(location: NSNotFound, length: 0)) == "NSRange(location: NSNotFound, length: 0)"
        )
    }

    @Test func `a difference that is not visible is explained`() {
        struct Point: Equatable, CustomDumpStringConvertible {
            var x: Int
            var customDumpDescription: String {
                "<redacted>"
            }
        }
        expectNoDifference(
            diff(Point(x: 1), Point(x: 2)),
            """
              // Not equal but no difference detected:
            - <redacted>
            + <redacted>
            """
        )
        expectNoDifference(
            diff(["a", "b"].map { ["\($0)": Point(x: 1)] }, ["a", "b"].map { ["\($0)": Point(x: $0 == "a" ? 1 : 2)] }),
            """
              [
                [0]: […],
                [1]: [
                  // Not equal but no difference detected:
            -     "b": <redacted>
            +     "b": <redacted>
                ]
              ]
            """
        )
    }

    @Test func `a replaced key that is not visible is explained`() {
        struct Key: Hashable, CustomDumpStringConvertible {
            var id: Int
            var customDumpDescription: String {
                "<redacted>"
            }
        }
        expectNoDifference(
            diff([Key(id: 1): 1], [Key(id: 2): 1]),
            """
              [
                // Not equal but no difference detected:
            -   <redacted>: 1
            +   <redacted>: 1
              ]
            """
        )
        expectNoDifference(
            diff([Key(id: 1): "a", Key(id: 2): "b"], [Key(id: 3): "a", Key(id: 2): "c"]),
            """
              [
                // Not equal but no difference detected:
            -   <redacted>: "a",
            +   <redacted>: "a",
            -   <redacted>: "b"
            +   <redacted>: "c"
              ]
            """
        )
        expectNoDifference(
            diff([Key(id: 1)], [Key(id: 2), Key(id: 3)]),
            """
              [
                // Not equal but no difference detected:
            -   [0]: <redacted>
            +   [0]: <redacted>,
            +   [1]: <redacted>
              ]
            """
        )
        expectNoDifference(
            diff(
                OrderedDictionary(pairs: [Key(id: 1): 1, Key(id: 4): 2]),
                OrderedDictionary(pairs: [Key(id: 2): 1, Key(id: 4): 3])
            ),
            """
              [
                // Not equal but no difference detected:
            -   <redacted>: 1,
            +   <redacted>: 1,
            -   <redacted>: 2
            +   <redacted>: 3
              ]
            """
        )
    }

    @Test func `a moved element needs no explanation`() {
        expectNoDifference(
            diff("a\nb\nc", "b\na\nc"),
            #"""
              """
            - a
              b
            + a
              c
              """
            """#
        )
        expectNoDifference(
            diff(
                OrderedDictionary(pairs: ["a": 1, "b": 2, "c": 3]),
                OrderedDictionary(pairs: ["b": 2, "a": 1, "c": 3])
            ),
            """
              [
            -   "a": 1,
                "b": 2,
            +   "a": 1,
                "c": 3
              ]
            """
        )
    }

    @Test func `a carriage return is not the same as its escape sequence`() {
        expectNoDifference(
            diff("a\\r\nb", "a\r\nb"),
            #"""
              """
              // Not equal but no difference detected:
            - a\r
            + a\r
              b
              """
            """#
        )
    }

    @Test func `the name of an enum case is not its description`() {
        enum Direction: CustomStringConvertible {
            case north
            case turn(Any)

            var description: String {
                "a direction"
            }
        }
        enum Side: CustomStringConvertible {
            case left
            case right

            var description: String {
                "a side"
            }
        }
        #expect(String(customDumping: Direction.north) == "StableDumpTests.Direction.north")
        #expect(String(customDumping: Direction.north as Any) == "StableDumpTests.Direction.north")
        #expect(String(customDumping: Direction.north as any CustomStringConvertible) == "StableDumpTests.Direction.north")
        #expect(String(customDumping: Direction.turn(1)) == "StableDumpTests.Direction.turn(1)")
        #expect(String(customDumping: [Side.left]) == "[\n  [0]: .left\n]")
        expectNoDifference(
            diff(Side.left, .right),
            """
            - StableDumpTests.Side.left
            + StableDumpTests.Side.right
            """
        )
    }

    #if canImport(ObjectiveC)
        @Test func `an enum from Objective-C shows its value`() {
            #expect(
                String(customDumping: ByteCountFormatter.CountStyle.memory as Any)
                    == "NSByteCountFormatterCountStyle(rawValue: 1)"
            )
            #expect(
                String(customDumping: ["order": ComparisonResult.orderedAscending] as [String: Any]) == """
                [
                  "order": NSComparisonResult(rawValue: 0xffffffffffffffff)
                ]
                """
            )
            expectNoDifference(
                diff(ByteCountFormatter.CountStyle.memory as Any, ByteCountFormatter.CountStyle.file as Any),
                """
                - NSByteCountFormatterCountStyle(rawValue: 1)
                + NSByteCountFormatterCountStyle(rawValue: 0)
                """
            )
        }
    #endif

    #if os(macOS)
        @Test func `an unsigned enum from C does not show a negative value`() {
            #expect(
                String(customDumping: CGEventType.tapDisabledByTimeout as Any) == "CGEventType(rawValue: 0xfffffffe)"
            )
            #expect(String(customDumping: CGEventType.keyDown) == "CGEventType(rawValue: 10)")
        }
    #endif

    #if canImport(CoreGraphics)
        @Test func `an enum from C keeps its description`() {
            #expect(String(customDumping: CGImageAlphaInfo.last) == "CGImageAlphaInfo.last")
            #expect(String(customDumping: [CGImageAlphaInfo.last as Any]) == "[\n  [0]: .last\n]")
            #expect(String(customDumping: CGPathElementType.closeSubpath) == "CGPathElementType.close")
            #expect(diff(CGPathElementType.closeSubpath as Any, CGPathElementType.moveToPoint as Any) != nil)
        }
    #endif

    @Test func `a type name can contain any character`() {
        func name(_ value: Any) -> String {
            // The runtime writes the spaces of a name as no-break spaces.
            String(customDumping: value).replacingOccurrences(of: "\u{A0}", with: " ")
        }
        #expect(name(`1 > 0 holds`.State.self) == "`1 > 0 holds`.State.self")
        #expect(name([`1 > 0 holds`.Box<`f(x, y) works`>?].self) == "[`1 > 0 holds`.Box?].self")
        #expect(name([String: `f(x, y) works`].self) == "[String: `f(x, y) works`].self")
        #expect(name(`open ( only`.State.self) == "`open ( only`.State.self")
        #expect(name(`Array<Int> of v1.2)`.State.self) == "`Array<Int> of v1.2)`.State.self")
        #expect(name(`open ( only`.State()) == "`open ( only`.State()")
    }

    @Test func `type names are complete`() {
        func name(_ type: Any.Type) -> String {
            String(customDumping: type)
        }
        #expect(name(Outer<Int>.Inner<String>.self) == "Outer.Inner.self")
        #expect(name(Outer<Int>.Item.self) == "Outer.Item.self")
        #expect(name([Outer<Int>.Inner<String>].self) == "[Outer.Inner].self")
        #expect(name([String: Outer<[Int?]>.Item?].self) == "[String: Outer.Item?].self")
        #expect(name(Set<Int>.Extra.self) == "Set.Extra.self")
        #expect(name((first: Int, second: Outer<Int>).self) == "(first: Int, second: Outer).self")
        #expect(name(((Int, Outer<Int>) -> Void)?.self) == "((Int, Outer) -> ())?.self")
        #expect(name(Any.Type.self) == "Any.Type.self")
        #expect(
            String(customDumping: Outer<Int>.Inner<String>(value: 1)) == "Outer.Inner(value: 1)"
        )
    }
}

private struct Outer<Value> {
    struct Inner<Other> {
        var value: Int
    }

    enum Item {
        case none
    }
}

private extension Set {
    struct Extra {}
}

private struct `1 > 0 holds` {
    struct State {}
    struct Box<Value> {}
}

private struct `f(x, y) works` {}

private struct `open ( only` {
    struct State {}
}

private struct `Array<Int> of v1.2)` {
    struct State {}
}

#if canImport(CoreGraphics)
    extension CGPathElementType: @retroactive CustomStringConvertible {
        public var description: String {
            self == .closeSubpath ? "close" : "other"
        }
    }
#endif
