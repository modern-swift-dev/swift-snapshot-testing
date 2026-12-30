import ModernCustomDump
import Testing

struct DiffRegressionTests {
    @Test func `inherited fields are compared and shown`() {
        expectNoDifference(
            diff(Dog(name: "Rex", breed: "Corgi"), Dog(name: "Ace", breed: "Corgi")),
            """
            - Dog(
            -   name: "Rex",
            -   breed: "Corgi"
            - )
            + #1 Dog(
            +   name: "Ace",
            +   breed: "Corgi"
            + )
            """
        )
        #expect(diff(Dog(name: "Rex", breed: "Corgi"), Dog(name: "Rex", breed: "Corgi")) == nil)
        #expect(diff([Puppy(name: "Rex")], [Puppy(name: "Ace")]) != nil)
        #expect(diff([Puppy(name: "Rex")], [Puppy(name: "Rex")]) == nil)
    }

    @Test func `the inherited fields of one object are compared and shown`() {
        final class Change: _CustomDiffObject, Equatable {
            static func == (lhs: Change, rhs: Change) -> Bool {
                false
            }

            var _customDiffValues: (Any, Any) {
                (Dog(name: "Rex", breed: "Corgi"), Dog(name: "Ace", breed: "Corgi"))
            }
        }
        struct Kennel {
            let change: Change
            let size: Int
        }
        let change = Change()
        expectNoDifference(
            diff(Kennel(change: change, size: 1), Kennel(change: change, size: 2)),
            """
              DiffRegressionTests.Kennel(
                change: #1 Dog(
            -     name: "Rex",
            +     name: "Ace",
                  breed: "Corgi"
                ),
            -   size: 1
            +   size: 2
              )
            """
        )
    }

    @Test func `the iteration order of a dictionary makes no difference`() {
        for _ in 1 ... 50 {
            #expect(diff(unorderedDictionary(), unorderedDictionary()) == nil)
        }
        for _ in 1 ... 20 {
            expectNoDifference(
                diff(unorderedDictionary(), unorderedDictionary(changing: "key 3")),
                """
                  [
                -   "key 3": 3,
                +   "key 3": 0,
                    … (9 unchanged)
                  ]
                """
            )
        }
    }

    @Test func `equal optional dictionaries are not different`() {
        struct Event { var name: String, info: [String: Any]? }

        for info in [["x": 1, "y": 2], [:], nil] as [[String: Any]?] {
            #expect(diff(Event(name: "a", info: info), Event(name: "a", info: info)) == nil)
            #expect(diff(info, info) == nil)
            #expect(diff(info as Any??, info as Any??) == nil)
            #expect(diff([info, info], [info, info]) == nil)
        }
        let keyed: [AnyHashable: Any]? = [1: "x", "y": 2]
        #expect(diff(keyed, keyed) == nil)
        #expect(diff([["x": 1]] as Set<[String: Int]>?, [["x": 1]]) == nil)
        expectNoDifference(
            diff(Event(name: "a", info: ["x": 1, "y": 2]), Event(name: "a", info: ["x": 1, "y": 3])),
            """
              DiffRegressionTests.Event(
                name: "a",
                info: [
            -     "y": 2,
            +     "y": 3,
                  … (1 unchanged)
                ]
              )
            """
        )
        #expect(diff(["x": 1] as [String: Any]?, ["x": 1, "y": 2]) != nil)
        #expect(diff(["x": 1, "y": 2] as [String: Any]?, ["x": 1]) != nil)
        #expect(diff(["x": 1] as [String: Any]?, [:]) != nil)
        #expect(diff(["x": 1] as [String: Any]?, nil) != nil)
    }

    @Test func `a changed element is one change next to equal elements`() {
        expectNoDifference(
            diff([0, 0, 0], [5, 0, 0]),
            """
              [
            -   [0]: 0,
            +   [0]: 5,
                … (2 unchanged)
              ]
            """
        )
        expectNoDifference(
            diff([true, true, false, true], [true, false, false, true]),
            """
              [
                [0]: true,
            -   [1]: true,
            +   [1]: false,
                … (2 unchanged)
              ]
            """
        )
        expectNoDifference(
            diff("if a {\n}\n\nif b {\n}\n\nend", "if a {\n}\n\nif c {\n}\n\nend"),
            #"""
              """
              if a {
              }
              \#("")
            - if b {
            + if c {
              }
              \#("")
              end
              """
            """#
        )
    }

    @Test func `a replaced key is removed and added`() {
        struct Point: Equatable { var x = 1, y = 2 }

        expectNoDifference(
            diff(["a": Point()], ["b": Point()]),
            """
              [
            -   "a": DiffRegressionTests.Point(
            -     x: 1,
            -     y: 2
            -   )
            +   "b": DiffRegressionTests.Point(
            +     x: 1,
            +     y: 2
            +   )
              ]
            """
        )
        expectNoDifference(
            diff(
                OrderedDictionary(pairs: ["a": Point(), "c": Point()]),
                OrderedDictionary(pairs: ["b": Point(y: 3), "c": Point()])
            ),
            """
              [
            -   "a": DiffRegressionTests.Point(
            -     x: 1,
            -     y: 2
            -   ),
            +   "b": DiffRegressionTests.Point(
            +     x: 1,
            +     y: 3
            +   ),
                "c": DiffRegressionTests.Point(…)
              ]
            """
        )
    }

    @Test func `a replaced key shows how it is different`() {
        struct Key: Hashable {
            struct Name: Hashable { var first: String, last = "Blob" }
            var name: Name
        }
        expectNoDifference(
            diff([Key(name: .init(first: "A")): 1], [Key(name: .init(first: "B")): 1]),
            """
              [
            -   DiffRegressionTests.Key(
            -     name: DiffRegressionTests.Key.Name(
            -       first: "A",
            -       last: "Blob"
            -     )
            -   ): 1
            +   DiffRegressionTests.Key(
            +     name: DiffRegressionTests.Key.Name(
            +       first: "B",
            +       last: "Blob"
            +     )
            +   ): 1
              ]
            """
        )
    }

    @Test func `a comma follows every element except the last one`() {
        expectNoDifference(
            diff([1, 2, 3], [1, 2]),
            """
              [
                … (2 unchanged),
            -   [2]: 3
              ]
            """
        )
        expectNoDifference(
            diff([1, 2], [1]),
            """
              [
                [0]: 1,
            -   [1]: 2
              ]
            """
        )
        expectNoDifference(
            diff([1, 2], [1, 3, 4]),
            """
              [
                [0]: 1,
            -   [1]: 2
            +   [1]: 3,
            +   [2]: 4
              ]
            """
        )
        expectNoDifference(
            diff(Set([1, 2, 3]), Set([1, 2])),
            """
              Set([
            -   3,
                … (2 unchanged)
              ])
            """
        )
        expectNoDifference(
            diff(["a": 1, "b": 2], ["a": 1]),
            """
              [
            -   "b": 2,
                … (1 unchanged)
              ]
            """
        )
    }

    @Test func `a comma follows a value with one property`() {
        struct Box { var value: Int }
        struct Boxes { var first: Box, second: Box }

        expectNoDifference(
            diff(
                Boxes(first: Box(value: 1), second: Box(value: 2)),
                Boxes(first: Box(value: 3), second: Box(value: 2))
            ),
            """
              DiffRegressionTests.Boxes(
            -   first: DiffRegressionTests.Box(value: 1),
            +   first: DiffRegressionTests.Box(value: 3),
                second: DiffRegressionTests.Box(value: 2)
              )
            """
        )
    }

    @Test func `an object seen before starts a new line`() {
        struct Users { var first: UserClass, second: UserClass, count: Int }

        let first = UserClass(id: 1, name: "Blob")
        let second = UserClass(id: 2, name: "Blob, Jr.")
        expectNoDifference(
            diff(Users(first: first, second: second, count: 1), Users(first: first, second: first, count: 1)),
            """
              DiffRegressionTests.Users(
                first: UserClass(…),
            -   second: #1 UserClass(
            -     id: 2,
            -     name: "Blob, Jr."
            -   ),
            +   second: UserClass(↩︎),
                count: 1
              )
            """
        )
        expectNoDifference(
            diff(Users(first: first, second: first, count: 1), Users(first: first, second: second, count: 1)),
            """
              DiffRegressionTests.Users(
                first: UserClass(…),
            -   second: UserClass(↩︎),
            +   second: #1 UserClass(
            +     id: 2,
            +     name: "Blob, Jr."
            +   ),
                count: 1
              )
            """
        )
    }

    @Test func `an object that differs from itself can refer to itself`() {
        final class Node: Equatable {
            let id = 1
            var next: Node?

            static func == (lhs: Node, rhs: Node) -> Bool {
                false
            }
        }
        let node = Node()
        node.next = node
        expectNoDifference(
            diff(node, node),
            """
              // Not equal but no difference detected:
              DiffRegressionTests.Node(
                id: 1,
                next: DiffRegressionTests.Node(↩︎)
              )
            """
        )
        node.next = nil
    }

    @Test func `text with Windows line endings is compared by line`() {
        expectNoDifference(
            diff("one\r\ntwo\r\nthree", "one\r\n2\r\nthree"),
            #"""
              """
              one
            - two
            + 2
              three
              """
            """#
        )
        expectNoDifference(
            diff("one\r\ntwo", "one\ntwo"),
            #"""
              """
            - one\r
            + one
              two
              """
            """#
        )
    }

    @Test func `large and very different values are compared quickly`() {
        func seconds(_ body: () -> String?) -> Double {
            let duration = ContinuousClock().measure { #expect(body() != nil) }
            return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }
        struct Row: Equatable { var id: Int, name: String }
        struct Cell { var id: Int, name: String }
        struct Level5 { var name: String, count = 1 }
        struct Level4 { var next: Level5, count = 1 }
        struct Level3 { var next: Level4, count = 1 }
        struct Level2 { var next: Level3, count = 1 }
        struct Level1 {
            var next: Level2, count = 1

            init(id: Int, name: String) {
                next = Level2(next: Level3(next: Level4(next: Level5(name: "\(name) \(id)"))))
            }
        }

        let count = 2000
        func text(_ prefix: String) -> String {
            (0 ..< count).map { "\(prefix) \($0)" }.joined(separator: "\n")
        }
        let times = [
            "lines": seconds { diff(text("old"), text("new")) },
            "shuffled lines": seconds {
                diff(text("line"), (0 ..< count).map { "line \($0 * 7919 % count)" }.joined(separator: "\n"))
            },
            "equatable elements": seconds {
                diff((0 ..< count).map { Row(id: $0, name: "old") }, (0 ..< count).map { Row(id: $0, name: "new") })
            },
            "other elements": seconds {
                diff((0 ..< count).map { Cell(id: $0, name: "old") }, (0 ..< count).map { Cell(id: $0, name: "new") })
            },
            "elements with a deep difference": seconds {
                diff((0 ..< 1000).map { Level1(id: $0, name: "old") }, (0 ..< 1000).map { Level1(id: $0, name: "new") })
            },
            "array of dictionaries": seconds {
                diff(
                    (0 ..< 1000).map { ["id": $0, "name": "old"] as [String: Any] },
                    (0 ..< 1000).map { ["id": $0, "name": "new"] as [String: Any] }
                )
            },
            "dictionaries": seconds {
                diff(
                    Dictionary(uniqueKeysWithValues: (0 ..< count).map { ("old \($0)", $0) }),
                    Dictionary(uniqueKeysWithValues: (0 ..< count).map { ("new \($0)", $0) })
                )
            },
            "sets": seconds {
                diff(Set((0 ..< count).map { "old \($0)" }), Set((0 ..< count).map { "new \($0)" }))
            }
        ]
        // The goal is about a second. The limit leaves room for a busy machine; before, it took 16.
        for (name, time) in times {
            #expect(time < 8, "\(name)")
        }
    }
}

private class Animal {
    let name: String

    init(name: String) {
        self.name = name
    }
}

private final class Dog: Animal {
    let breed: String

    init(name: String, breed: String) {
        self.breed = breed
        super.init(name: name)
    }
}

private final class Puppy: Animal {}

/// A dictionary whose capacity, and with it the iteration order, is random.
private func unorderedDictionary(changing key: String? = nil) -> [String: Any] {
    var dictionary: [String: Any] = [:]
    dictionary.reserveCapacity(.random(in: 10 ... 1000))
    for index in (0 ..< 10).shuffled() {
        dictionary["key \(index)"] = key == "key \(index)" ? 0 : index
    }
    return dictionary
}
