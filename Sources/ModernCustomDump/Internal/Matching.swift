/// What decides that a child of one value belongs to a child of another value.
enum ChildMatching {
    /// The label, for example of a property.
    case labels
    /// The key of a dictionary entry.
    case keys
    /// The identity or the value, for example of an array element.
    case elements
}

/// The offsets of the children that have no counterpart in the other value.
struct ChildDifference {
    var removals: Set<Int>
    var insertions: Set<Int>
}

/// Finds the children that belong together in two ordered lists.
func orderedDifference(
    _ lhs: [Mirror.Child],
    _ rhs: [Mirror.Child],
    matching: ChildMatching
) -> ChildDifference {
    let candidates = MatchCandidates(lhs, rhs, matching: matching)
    guard candidates.exist else {
        return ChildDifference(removals: Set(lhs.indices), insertions: Set(rhs.indices))
    }
    let difference = Array(rhs.indices).difference(from: Array(lhs.indices)) { lhsOffset, rhsOffset in
        candidates.isMatch(lhsOffset, rhsOffset)
    }
    return ChildDifference(
        removals: Set(difference.removals.map(\.offset)),
        insertions: Set(difference.insertions.map(\.offset))
    )
}

/// Finds the children that belong together in two unordered lists, and gives the ones in `rhs` the
/// order of their counterparts in `lhs`.
func unorderedDifference(
    _ lhs: [Mirror.Child],
    _ rhs: inout [Mirror.Child],
    matching: ChildMatching
) -> ChildDifference {
    let candidates = MatchCandidates(lhs, rhs, matching: matching)
    var unmatched = Set(rhs.indices)
    var counterparts: [Int: Int] = [:]
    // An equal element is a better counterpart than one that only has the same identity.
    for keys in [\MatchKeys.values, \.identities] {
        let rhsOffsets = Dictionary(grouping: unmatched.sorted()) { candidates.rhs[keyPath: keys][$0] }
        for offset in lhs.indices where counterparts[offset] == nil {
            let counterpart = rhsOffsets[candidates.lhs[keyPath: keys][offset]]?.first {
                unmatched.contains($0) && candidates.isMatch(offset, $0)
            }
            if let counterpart {
                counterparts[offset] = counterpart
                unmatched.remove(counterpart)
            }
        }
    }
    let ordered = lhs.indices.compactMap { counterparts[$0] }
    let children = rhs
    for (position, offset) in zip(ordered.sorted(), ordered) {
        rhs[position] = children[offset]
    }
    return ChildDifference(
        removals: Set(lhs.indices.filter { counterparts[$0] == nil }),
        insertions: unmatched
    )
}

/// Numbers that stand for the children of one value. Children can only belong together when they
/// have the same number for their identity or for their value.
private struct MatchKeys {
    var identities: [Int]
    var values: [Int]
}

private struct MatchCandidates {
    let lhs: MatchKeys
    let rhs: MatchKeys
    /// Whether two values with the same number are really equal.
    private let areValuesEqual: (Int, Int) -> Bool

    init(_ lhs: [Mirror.Child], _ rhs: [Mirror.Child], matching: ChildMatching) {
        switch matching {
            case .labels:
                self.init(keys: lhs.map(\.label), rhs.map(\.label))
            case .keys:
                func keys(_ children: [Mirror.Child]) -> [AnyHashable]? {
                    let keys = children.compactMap { dictionaryEntry($0)?.key }
                    return keys.count == children.count ? keys : nil
                }
                if let lhsKeys = keys(lhs), let rhsKeys = keys(rhs) {
                    self.init(keys: lhsKeys, rhsKeys)
                } else {
                    self.init(lhs.map(\.value), rhs.map(\.value))
                }
            case .elements:
                self.init(lhs.map(\.value), rhs.map(\.value))
        }
    }

    private init(keys lhs: [some Hashable], _ rhs: [some Hashable]) {
        self.init(
            identities: ([AnyHashable?](repeating: nil, count: lhs.count), [AnyHashable?](repeating: nil, count: rhs.count)),
            values: numbers(for: lhs.map { $0 as AnyHashable }, rhs.map { $0 as AnyHashable }),
            areValuesEqual: { _, _ in true }
        )
    }

    private init(_ lhs: [Any], _ rhs: [Any]) {
        let values: (lhs: [Int], rhs: [Int])
        let areValuesEqual: (Int, Int) -> Bool
        // The casts of a comparison cost much more than the comparison, so one type is cast once.
        if let hashable = (lhs.first ?? rhs.first) as? any Hashable,
           let numbers = hashableNumbers(like: hashable, lhs, rhs) {
            values = numbers
            areValuesEqual = { _, _ in true }
        } else if let equatable = (lhs.first ?? rhs.first) as? any Equatable,
                  let areEqual = equality(like: equatable, lhs, rhs) {
            values = ([Int](repeating: 0, count: lhs.count), [Int](repeating: 0, count: rhs.count))
            areValuesEqual = areEqual
        } else {
            values = (lhs.map { fingerprint(of: $0) }, rhs.map { fingerprint(of: $0) })
            areValuesEqual = { isMirrorEqual(lhs[$0], rhs[$1]) }
        }
        self.init(
            identities: (lhs.map(identity), rhs.map(identity)),
            values: values,
            areValuesEqual: areValuesEqual
        )
    }

    private init(
        identities: ([AnyHashable?], [AnyHashable?]),
        values: (lhs: [Int], rhs: [Int]),
        areValuesEqual: @escaping (Int, Int) -> Bool
    ) {
        let identities = numbers(for: identities.0, identities.1)
        lhs = MatchKeys(identities: identities.lhs, values: values.lhs)
        rhs = MatchKeys(identities: identities.rhs, values: values.rhs)
        self.areValuesEqual = areValuesEqual
    }

    /// Whether any children can belong together.
    var exist: Bool {
        !Set(lhs.identities).isDisjoint(with: rhs.identities) || !Set(lhs.values).isDisjoint(with: rhs.values)
    }

    func isMatch(_ lhsOffset: Int, _ rhsOffset: Int) -> Bool {
        lhs.identities[lhsOffset] == rhs.identities[rhsOffset]
            || lhs.values[lhsOffset] == rhs.values[rhsOffset] && areValuesEqual(lhsOffset, rhsOffset)
    }
}

/// Gives equal values the same number. Every `nil` gets a number of its own.
private func numbers<Value: Hashable>(for lhs: [Value?], _ rhs: [Value?]) -> (lhs: [Int], rhs: [Int]) {
    var numbers: [Value: Int] = [:]
    var count = 0
    func number(for value: Value?) -> Int {
        if let value, let number = numbers[value] {
            return number
        }
        count += 1
        if let value {
            numbers[value] = count
        }
        return count
    }
    return (lhs.map(number), rhs.map(number))
}

private func hashableNumbers<Value: Hashable>(
    like _: Value,
    _ lhs: [Any],
    _ rhs: [Any]
) -> (lhs: [Int], rhs: [Int])? {
    guard let lhs = lhs as? [Value], let rhs = rhs as? [Value] else {
        return nil
    }
    return numbers(for: lhs, rhs)
}

private func equality<Value: Equatable>(
    like _: Value,
    _ lhs: [Any],
    _ rhs: [Any]
) -> ((Int, Int) -> Bool)? {
    guard let lhs = lhs as? [Value], let rhs = rhs as? [Value] else {
        return nil
    }
    return { lhs[$0] == rhs[$1] }
}

/// A number that is the same for values that ``isMirrorEqual(_:_:)`` finds equal. Different values
/// usually have different numbers, unless only a custom `==` can tell.
///
/// This works through all levels of the value. Every part adds a number of its own, so the order of
/// the entries of a dictionary makes no difference.
private func fingerprint(of value: Any) -> Int {
    func number(_ path: Int, _ part: some Hashable) -> Int {
        var hasher = Hasher()
        hasher.combine(path)
        hasher.combine(part)
        return hasher.finalize()
    }

    var fingerprint = 0
    var level = [(path: 0, value: value)]
    var objectCount = 0
    while !level.isEmpty {
        // NB: Objects can refer to each other, so the levels of a value with many can be endless.
        let includesObjects = objectCount < 100
        var nextLevel: [(path: Int, value: Any)] = []
        for (path, value) in level {
            let value = withoutOptionals(value)
            if let value = value as? any Hashable {
                fingerprint &+= number(path, AnyHashable(value))
                continue
            }
            let isObject = mirrorIdentifier(value) != nil
            objectCount += isObject ? 1 : 0
            guard !(value is any Equatable), includesObjects || !isObject else {
                continue
            }
            let mirror = Mirror(customDumpReflecting: value)
            let children = mirror.childrenWithInherited
            fingerprint &+= number(number(path, children.count), ObjectIdentifier(mirror.subjectType))
            if children.isEmpty {
                fingerprint &+= number(path, String(describing: value))
            } else if let values = valuePerKey(of: value, mirror) {
                nextLevel += values.map { (number(path, $0), $1) }
            } else {
                for (offset, child) in children.enumerated() {
                    nextLevel.append((number(number(path, offset), child.label), child.value))
                }
            }
        }
        level = nextLevel
    }
    return fingerprint
}

/// The value in any number of optionals, or the `nil` in them.
private func withoutOptionals(_ value: Any) -> Any {
    var value = value
    while true {
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .optional, let wrapped = mirror.children.first?.value else {
            return value
        }
        value = wrapped
    }
}
