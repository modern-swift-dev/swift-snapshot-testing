extension Mirror {
    /// The children, and for a class also the ones of its superclasses, which come first.
    var childrenWithInherited: [Child] {
        var children = Array(self.children)
        guard displayStyle == .class else {
            return children
        }
        var superclassMirror = self.superclassMirror
        while let mirror = superclassMirror {
            children.insert(contentsOf: mirror.children, at: 0)
            superclassMirror = mirror.superclassMirror
        }
        return children
    }

    var isSingleValueContainer: Bool {
        switch self.displayStyle {
            case .collection?,
                 .dictionary?,
                 .set?:
                return false
            default:
                let children = childrenWithInherited
                guard children.count == 1, let child = children.first else {
                    return false
                }
                var value = child.value
                if value is any _CustomDiffObject {
                    return false
                }
                while let representable = value as? any CustomDumpRepresentable {
                    value = representable.customDumpValue
                    if value is any _CustomDiffObject {
                        return false
                    }
                }
                if let convertible = child.value as? any CustomDumpStringConvertible {
                    return !convertible.customDumpDescription.contains("\n")
                }
                return Mirror(customDumpReflecting: value).children.isEmpty
        }
    }
}

/// Compares two values and everything in them.
///
/// Like a dump, this works through a list instead of using recursion, which could need more stack
/// than a thread of Swift concurrency has.
func isMirrorEqual(_ lhs: Any, _ rhs: Any) -> Bool {
    var visitedPairs: [MirrorPair: (Any, Any)] = [:]
    var pending = [(lhs, rhs)]
    while let (lhs, rhs) = pending.popLast() {
        if let lhsIdentifier = mirrorIdentifier(lhs),
           let rhsIdentifier = mirrorIdentifier(rhs) {
            let pair = MirrorPair(lhs: lhsIdentifier, rhs: rhsIdentifier)
            guard visitedPairs[pair] == nil else {
                continue
            }
            // NB: The dictionary also keeps the objects alive, so no other object can get their address.
            visitedPairs[pair] = (lhs, rhs)
        }
        if let lhs = lhs as? any Equatable {
            guard isEqual(lhs, rhs) else {
                return false
            }
        } else {
            guard let children = childrenToCompare(lhs, rhs) else {
                return false
            }
            pending.append(contentsOf: children.reversed())
        }
    }
    return true
}

private struct MirrorPair: Hashable {
    let lhs: ObjectIdentifier
    let rhs: ObjectIdentifier
}

/// The identifier of an object, or `nil` for any other value.
func mirrorIdentifier(_ value: Any) -> ObjectIdentifier? {
    if let value = value as? any _CustomDiffObject {
        return value._objectIdentifier
    }
    let valueType = type(of: value)
    guard valueType is AnyClass else {
        return nil
    }
    return ObjectIdentifier(value as AnyObject)
}

private func isEqual<T: Equatable>(_ lhs: T, _ rhs: Any) -> Bool {
    guard let rhs = rhs as? T else {
        return false
    }
    return lhs == rhs
}

/// The text that tells a value without children from others of its type.
func leafDescription(_ value: Any) -> String {
    enumCaseName(value) ?? importedEnumRawValue(value) ?? String(describing: value)
}

/// The pairs that must be equal so that both values are equal, or `nil` when the values are
/// different anyway.
private func childrenToCompare(_ lhs: Any, _ rhs: Any) -> [(Any, Any)]? {
    let lhsType = type(of: lhs)
    if lhsType is AnyClass, lhsType == type(of: rhs), lhs as AnyObject === rhs as AnyObject {
        return []
    }
    let lhsMirror = Mirror(customDumpReflecting: lhs)
    let rhsMirror = Mirror(customDumpReflecting: rhs)
    let lhsChildren = lhsMirror.childrenWithInherited
    let rhsChildren = rhsMirror.childrenWithInherited
    guard lhsMirror.subjectType == rhsMirror.subjectType,
          lhsChildren.count == rhsChildren.count else {
        return nil
    }
    guard !lhsChildren.isEmpty else {
        return leafDescription(lhs) == leafDescription(rhs) ? [] : nil
    }
    // NB: Other unordered collections are equatable.
    if let lhsValues = valuePerKey(of: lhs, lhsMirror), let rhsValues = valuePerKey(of: rhs, rhsMirror) {
        let pairs = lhsValues.compactMap { key, lhsValue in rhsValues[key].map { (lhsValue, $0) } }
        return pairs.count == lhsChildren.count ? pairs : nil
    }
    guard zip(lhsChildren, rhsChildren).allSatisfy({ $0.label == $1.label }) else {
        return nil
    }
    return zip(lhsChildren, rhsChildren).map { ($0.value, $1.value) }
}
