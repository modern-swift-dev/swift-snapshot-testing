import Foundation

public protocol _UnorderedCollection {}
extension Dictionary: _UnorderedCollection {}
extension NSDictionary: _UnorderedCollection {}
extension NSSet: _UnorderedCollection {}
extension Set: _UnorderedCollection {}

/// The key and the value of a child of a dictionary, or `nil` for any other child.
func dictionaryEntry(_ child: Mirror.Child) -> (key: AnyHashable, value: Any)? {
    child.value as? (key: AnyHashable, value: Any)
}

/// The values of a dictionary of any type, or `nil` for any other value.
func valuePerKey(of value: Any, _ mirror: Mirror) -> [AnyHashable: Any]? {
    // NB: The cast also succeeds for an optional dictionary, but the children of its mirror are others.
    mirror.displayStyle == .dictionary ? (value as? any AnyDictionary)?.valuePerKey : nil
}

private protocol AnyDictionary {
    var valuePerKey: [AnyHashable: Any] { get }
}

extension Dictionary: AnyDictionary {
    fileprivate var valuePerKey: [AnyHashable: Any] {
        [AnyHashable: Any](self.map { ($0, $1) }, uniquingKeysWith: { first, _ in first })
    }
}

/// Sorts the elements of an unordered collection by what a dump shows of them, so that the order
/// is the same in every process.
///
/// The first level decides. Elements that look the same there are compared at greater depths, and
/// dictionary entries whose keys look the same are compared by their values. Every element is
/// dumped with its own copy of the tracker, so sorting marks no object as printed.
func sortedByDump(_ children: [Mirror.Child], maxDepth: Int, tracker: ObjectTracker) -> [Mirror.Child] {
    func sort(
        _ children: [Mirror.Child],
        depth: Int,
        by sortedValue: (Mirror.Child) -> Any,
        thenBy sortTies: ([Mirror.Child]) -> [Mirror.Child]
    ) -> [Mirror.Child] {
        guard children.count > 1 else {
            return children
        }
        let entries = children
            .map { child in
                var tracker = tracker
                tracker.isTruncated = false
                let dump = _customDump(
                    sortedValue(child),
                    name: nil,
                    indent: 0,
                    isRoot: false,
                    maxDepth: depth,
                    tracker: &tracker
                )
                return (child: child, dump: dump, isTruncated: tracker.isTruncated)
            }
            .sorted { $0.dump < $1.dump }

        var sorted: [Mirror.Child] = []
        var start = 0
        while start < entries.count {
            let end = entries[start...].firstIndex { $0.dump != entries[start].dump } ?? entries.count
            let ties = entries[start ..< end]
            if ties.contains(where: \.isTruncated), depth < maxDepth {
                let nextDepth = depth < maxDepth / 2 ? depth * 2 : maxDepth
                sorted += sort(ties.map(\.child), depth: nextDepth, by: sortedValue, thenBy: sortTies)
            } else {
                sorted += sortTies(ties.map(\.child))
            }
            start = end
        }
        return sorted
    }

    let depth = min(maxDepth, 1)
    return sort(children, depth: depth) { child in
        dictionaryEntry(child)?.key.base ?? child.value
    } thenBy: { ties in
        guard let tie = ties.first, dictionaryEntry(tie) != nil else {
            return ties
        }
        return sort(ties, depth: depth, by: \.value, thenBy: { $0 })
    }
}
