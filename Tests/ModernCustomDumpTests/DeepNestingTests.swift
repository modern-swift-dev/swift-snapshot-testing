import ModernCustomDump
import Testing

/// Every test runs on a thread of Swift concurrency, which has a small stack.
struct DeepNestingTests {
    private struct Box {
        var value: Any
    }

    private static let depth = 400

    /// The lines of nested values, with `open` and `close` around every level.
    private static func nested(open: String, close: String, leaf: String, prefix: String = "") -> String {
        let indents = (0 ..< depth).map { String(repeating: "  ", count: $0) }
        var lines = [prefix + open]
        lines += indents.dropFirst().map { "\(prefix)\($0)value: \(open)" }
        lines += leaf.split(separator: "\n").map(String.init)
        lines += indents.reversed().map { prefix + $0 + close }
        return lines.joined(separator: "\n")
    }

    @concurrent private func boxes(leaf: Int) async -> (dump: String, diff: String?) {
        func boxes(leaf: Int) -> Any {
            (0 ..< Self.depth).reduce((leaf, 0) as Any) { value, _ in Box(value: value) }
        }
        return (String(customDumping: boxes(leaf: leaf)), diff(boxes(leaf: leaf), boxes(leaf: leaf + 1)))
    }

    @Test func `nested structs`() async {
        let result = await boxes(leaf: 1)
        let indent = String(repeating: "  ", count: Self.depth)
        #expect(
            result.dump == Self.nested(
                open: "DeepNestingTests.Box(",
                close: ")",
                leaf: "\(indent)value: (\n\(indent)  1,\n\(indent)  0\n\(indent))"
            )
        )
        #expect(
            result.diff == Self.nested(
                open: "DeepNestingTests.Box(",
                close: ")",
                leaf: "  \(indent)value: (\n- \(indent)  1,\n+ \(indent)  2,\n  \(indent)  0\n  \(indent))",
                prefix: "  "
            )
        )
    }

    @concurrent private func lineCounts(_ makeValue: @Sendable (_ leaf: Int) -> Any) async -> (dump: Int, diff: Int) {
        let dump = String(customDumping: makeValue(1))
        #expect(diff(makeValue(1), makeValue(1)) == nil)
        let difference = diff(makeValue(1), makeValue(2)) ?? ""
        return (dump.split(separator: "\n").count, difference.split(separator: "\n").count)
    }

    @Test func `nested objects`() async {
        final class Node {
            let id: Int
            let next: Node?

            init(id: Int, next: Node?) {
                self.id = id
                self.next = next
            }
        }
        let lines = await lineCounts { leaf in
            (0 ..< Self.depth).reduce(Node(id: leaf, next: nil)) { next, _ in Node(id: 0, next: next) }
        }
        #expect(lines.dump == 3 * Self.depth + 4)
        #expect(lines.diff == 2 * lines.dump)
    }

    @Test func `nested equatable values`() async {
        struct Folder: Equatable {
            var size: Int
            var folders: [Folder]
        }
        let lines = await lineCounts { leaf in
            (0 ..< Self.depth).reduce(Folder(size: leaf, folders: [])) { folder, _ in Folder(size: 0, folders: [folder]) }
        }
        #expect(lines.dump == 5 * Self.depth + 4)
        #expect(lines.diff == lines.dump + 1)
    }

    @Test func `nested enums`() async {
        indirect enum List {
            case end(Int)
            case item(Int, List)
        }
        let lines = await lineCounts { leaf in
            (0 ..< Self.depth).reduce(List.end(leaf)) { list, _ in List.item(0, list) }
        }
        #expect(lines.dump == 3 * Self.depth + 1)
        #expect(lines.diff == lines.dump + 1)
    }

    @Test func `nested dictionaries`() async {
        let lines = await lineCounts { leaf in
            (0 ..< Self.depth).reduce(leaf as Any) { value, _ in ["a": value, "b": 0] as [String: Any] }
        }
        #expect(lines.dump == 3 * Self.depth + 1)
        #expect(lines.diff == lines.dump + 1)
    }

    @Test func `a dump keeps the actor and the task-local values`() async {
        struct Dynamic: CustomDumpRepresentable {
            var customDumpValue: Any {
                MainActor.assumeIsolated { DeepNestingTests.value }
            }
        }
        let dump = await MainActor.run {
            Self.$value.withValue(42) {
                String(customDumping: (0 ..< Self.depth).reduce(Dynamic() as Any) { value, _ in [value] })
            }
        }
        #expect(dump.contains("[0]: 42"))
    }

    @TaskLocal private static var value = 0
}
