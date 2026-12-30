import Foundation
import ModernCustomDump
import Testing

struct UnorderedCollectionTests {
    @Test func `elements that are objects are printed completely`() {
        let expected = """
        Set([
          Token(id: 1),
          #1 Token(id: 2),
          #2 Token(id: 3)
        ])
        """
        for _ in 1 ... 10 {
            #expect(String(customDumping: Set([Token(id: 2), Token(id: 3), Token(id: 1)])) == expected)
        }
        #expect(
            String(customDumping: [Token(id: 2): "b", Token(id: 1): "a"]) == """
            [
              Token(id: 1): "a",
              #1 Token(id: 2): "b"
            ]
            """
        )
    }

    @Test func `sorting does not mark an object as printed`() {
        struct Tokens {
            let all: Set<Token>
            let favorite: Token
        }
        let favorite = Token(id: 2)
        #expect(
            String(customDumping: Tokens(all: [favorite, Token(id: 1)], favorite: favorite)) == """
            UnorderedCollectionTests.Tokens(
              all: Set([
                Token(id: 1),
                #1 Token(id: 2)
              ]),
              favorite: #1 Token(↩︎)
            )
            """
        )
    }

    @Test func `an object printed before the set keeps a stable place`() {
        let first = Token(id: 7)
        let second = Token(id: 7)
        for elements in [[first, second], [second, first]] {
            #expect(
                String(customDumping: [first, Set(elements)] as [Any]) == """
                [
                  [0]: Token(id: 7),
                  [1]: Set([
                    #1 Token(id: 7),
                    Token(↩︎)
                  ])
                ]
                """
            )
        }
    }

    @Test func `objects that refer to the set that contains them can be sorted`() {
        final class Parent {
            var children: Set<Child> = []
        }
        final class Child: Hashable {
            unowned let parent: Parent
            init(parent: Parent) {
                self.parent = parent
            }

            static func == (lhs: Child, rhs: Child) -> Bool {
                lhs === rhs
            }

            func hash(into hasher: inout Hasher) {
                hasher.combine(ObjectIdentifier(self))
            }
        }
        let parent = Parent()
        parent.children = [Child(parent: parent), Child(parent: parent)]
        #expect(
            String(customDumping: parent) == """
            UnorderedCollectionTests.Parent(
              children: Set([
                UnorderedCollectionTests.Child(
                  parent: UnorderedCollectionTests.Parent(↩︎)
                ),
                #1 UnorderedCollectionTests.Child(
                  parent: UnorderedCollectionTests.Parent(↩︎)
                )
              ])
            )
            """
        )
    }

    @Test func `different objects are never the same one`() {
        #expect(
            String(customDumping: [TemporaryObject(id: 1), TemporaryObject(id: 2), TemporaryObject(id: 3)]) == """
            [
              [0]: Token(id: 1),
              [1]: #1 Token(id: 2),
              [2]: #2 Token(id: 3)
            ]
            """
        )
        let lhs = (1 ... 20).map(TemporaryObject.init)
        #expect(diff(lhs, lhs.dropLast() + [TemporaryObject(id: 0)]) != nil)
    }

    #if os(macOS) || os(Linux)
        @Test func `the order is the same in every process`() async throws {
            var dumps: Set<String> = []
            for _ in 1 ... 5 {
                let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                    print("<dump>")
                    customDump(UnorderedValues())
                    customDump(diff(UnorderedValues(), UnorderedValues(isChanged: true)))
                    print("</dump>")
                }
                let bytes = try #require(result).standardOutputContent
                let output = try #require(String(bytes: bytes, encoding: .utf8))
                let start = try #require(output.range(of: "<dump>\n"))
                let end = try #require(output.range(of: "</dump>"))
                dumps.insert(String(output[start.upperBound ..< end.lowerBound]))
            }
            #expect(dumps.count == 1)
            let dump = try #require(dumps.first)
            #expect(
                dump.hasPrefix(
                    """
                    UnorderedValues(
                      nested: Set([
                        Outer(
                          inner: Inner(
                            id: 1,
                            names: Set([
                              "a",
                              "b"
                            ])
                          )
                        ),
                        Outer(
                          inner: Inner(
                            id: 2,
                            names: Set([
                              "a",
                              "b"
                            ])
                          )
                        ),
                    """
                )
            )
        }
    #endif
}

private final class Token: Hashable, Sendable {
    let id: Int

    init(id: Int) {
        self.id = id
    }

    static func == (lhs: Token, rhs: Token) -> Bool {
        lhs === rhs
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }
}

/// Creates an object that only lives while it is dumped, so the next one can get its address.
private struct TemporaryObject: CustomDumpRepresentable {
    let id: Int

    var customDumpValue: Any {
        Token(id: self.id)
    }
}

private struct Inner: Hashable {
    let id: Int
    var names: Set = ["b", "a"]
}

private struct Outer: Hashable {
    let inner: Inner
}

private enum Payload: Hashable {
    case outer(Outer)
}

private struct UnorderedValues {
    var nested = Set((1 ... 5).map { Outer(inner: Inner(id: $0)) })
    var payloads = Set((1 ... 5).map { Payload.outer(Outer(inner: Inner(id: $0))) })
    var data = Dictionary(uniqueKeysWithValues: (1 ... 5).map { (Data([$0]), $0) })
    var tokens = Set((1 ... 5).map(Token.init))

    init(isChanged: Bool = false) {
        if isChanged {
            self.nested.remove(Outer(inner: Inner(id: 3)))
            self.payloads.insert(.outer(Outer(inner: Inner(id: 0))))
        }
    }
}
