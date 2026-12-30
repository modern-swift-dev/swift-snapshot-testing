import Foundation

func typeName(
    _ type: Any.Type,
    genericsAbbreviated: Bool = true
) -> String {
    let key = TypeNameCache.Key(type: ObjectIdentifier(type), genericsAbbreviated: genericsAbbreviated)
    return typeNameCache.value(for: key) {
        uncachedTypeName(type, genericsAbbreviated: genericsAbbreviated)
    }
}

// NB: Type names never change, and formatting one is much slower than finding it here.
private let typeNameCache = TypeNameCache()

private final class TypeNameCache: @unchecked Sendable {
    struct Key: Hashable {
        let type: ObjectIdentifier
        let genericsAbbreviated: Bool
    }

    private var names: [Key: String] = [:]
    private let lock = NSLock()

    func value(for key: Key, _ makeName: () -> String) -> String {
        if let name = lock.withLock({ names[key] }) {
            return name
        }
        let name = makeName()
        lock.withLock { names[key] = name }
        return name
    }
}

private func uncachedTypeName(_ type: Any.Type, genericsAbbreviated: Bool) -> String {
    let name = _typeName(type, qualified: true)
        .replacingOccurrences(
            of: #"\(unknown context at \$[[:xdigit:]]+\)\.|\(extension in [^)]+\):"#,
            with: "",
            options: .regularExpression
        )
    var levels = [TypeNameLevel()]
    var identifier = ""
    var previous: Character?
    var isRawIdentifier = false
    func endIdentifier() {
        levels[levels.count - 1].text += withoutModule(identifier)
        identifier = ""
    }
    for character in name {
        switch character {
            // NB: A name in backticks can contain any other character.
            case "`":
                isRawIdentifier.toggle()
                identifier.append(character)
            case _ where isRawIdentifier:
                identifier.append(character)
            case "<":
                levels.append(TypeNameLevel(genericType: identifier))
                identifier = ""
            // NB: The arrow of a function type is no bracket. An older runtime writes no backticks, so
            // brackets without a counterpart are a part of the name.
            case ">" where previous != "-" && levels[levels.count - 1].genericType != nil:
                endIdentifier()
                let level = levels.removeLast()
                levels[levels.count - 1].text += level.genericTypeName(isAbbreviated: genericsAbbreviated)
            case "(":
                endIdentifier()
                levels.append(TypeNameLevel())
            case ")" where levels.count > 1 && levels[levels.count - 1].genericType == nil:
                endIdentifier()
                let level = levels.removeLast()
                levels[levels.count - 1].text += "(\(level.text))"
            case "," where levels[levels.count - 1].genericType != nil:
                endIdentifier()
                levels[levels.count - 1].endArgument()
            case _ where character == "_" || character == "." || character.isLetter || character.isNumber:
                identifier.append(character)
            default:
                endIdentifier()
                levels[levels.count - 1].text.append(character)
        }
        previous = character
    }
    endIdentifier()
    while levels.count > 1 {
        let level = levels.removeLast()
        levels[levels.count - 1].text += level.openText
    }
    return levels[0].text
}

/// The part of a type name between two brackets.
private struct TypeNameLevel {
    /// The type that the generic arguments belong to, or `nil` between parentheses.
    var genericType: String?
    var arguments: [String] = []
    var text = ""

    mutating func endArgument() {
        arguments.append(text.trimmingCharacters(in: .whitespaces))
        text = ""
    }

    /// The text of a level without a closing bracket.
    var openText: String {
        (genericType.map { "\(withoutModule($0))<" } ?? "(") + (arguments + [text]).joined(separator: ", ")
    }

    func genericTypeName(isAbbreviated: Bool) -> String {
        var level = self
        level.endArgument()
        let arguments = level.arguments
        switch (genericType ?? "", arguments.count) {
            case ("Swift.Optional", 1):
                let isFunction = arguments[0].contains(" -> ") && !arguments[0].hasPrefix("[")
                return isFunction ? "(\(arguments[0]))?" : "\(arguments[0])?"
            case ("Swift.Array", 1):
                return "[\(arguments[0])]"
            case ("Swift.Dictionary", 2):
                return "[\(arguments[0]): \(arguments[1])]"
            case let (type, _):
                return withoutModule(type) + (isAbbreviated ? "" : "<\(arguments.joined(separator: ", "))>")
        }
    }
}

/// Removes the module from a qualified name. A name that continues a generic type starts with a
/// period and has no module.
private func withoutModule(_ name: String) -> String {
    var isRawIdentifier = false
    let firstPeriod = name.firstIndex { character in
        if character == "`" {
            isRawIdentifier.toggle()
        }
        return character == "." && !isRawIdentifier
    }
    guard let period = firstPeriod, period != name.startIndex, !name.hasPrefix("Any.") else {
        return name
    }
    return String(name[name.index(after: period)...])
}
