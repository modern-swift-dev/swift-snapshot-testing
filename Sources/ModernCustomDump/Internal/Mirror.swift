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

func isMirrorEqual(_ lhs: Any, _ rhs: Any) -> Bool {
    var visitedPairs: [MirrorPair: (Any, Any)] = [:]
    return isMirrorEqual(lhs, rhs, visitedPairs: &visitedPairs)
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

private func isMirrorEqual(
    _ lhs: Any,
    _ rhs: Any,
    visitedPairs: inout [MirrorPair: (Any, Any)]
) -> Bool {
    if let lhsIdentifier = mirrorIdentifier(lhs),
       let rhsIdentifier = mirrorIdentifier(rhs) {
        let pair = MirrorPair(lhs: lhsIdentifier, rhs: rhsIdentifier)
        if visitedPairs[pair] != nil {
            return true
        }
        // NB: The dictionary also keeps the objects alive, so no other object can get their address.
        visitedPairs[pair] = (lhs, rhs)
    }
    guard let lhs = lhs as? any Equatable else {
        let lhsType = type(of: lhs)
        if lhsType is AnyClass, lhsType == type(of: rhs), lhs as AnyObject === rhs as AnyObject {
            return true
        }
        let lhsMirror = Mirror(customDumpReflecting: lhs)
        let rhsMirror = Mirror(customDumpReflecting: rhs)
        let lhsChildren = lhsMirror.childrenWithInherited
        let rhsChildren = rhsMirror.childrenWithInherited
        guard lhsMirror.subjectType == rhsMirror.subjectType,
              lhsChildren.count == rhsChildren.count else {
            return false
        }
        guard !lhsChildren.isEmpty else {
            return String(describing: lhs) == String(describing: rhs)
        }
        // NB: Other unordered collections are equatable.
        if let lhsValues = valuePerKey(of: lhs, lhsMirror), let rhsValues = valuePerKey(of: rhs, rhsMirror) {
            return lhsValues.allSatisfy { key, lhsValue in
                rhsValues[key].map { isMirrorEqual(lhsValue, $0, visitedPairs: &visitedPairs) } ?? false
            }
        }
        for (lhsChild, rhsChild) in zip(lhsChildren, rhsChildren) {
            guard lhsChild.label == rhsChild.label,
                  isMirrorEqual(lhsChild.value, rhsChild.value, visitedPairs: &visitedPairs) else {
                return false
            }
        }
        return true
    }
    func open<T: Equatable>(_ lhs: T) -> Bool {
        guard let rhs = rhs as? T else {
            return false
        }
        return lhs == rhs
    }
    return open(lhs)
}
