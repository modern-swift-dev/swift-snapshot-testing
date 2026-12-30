internal import Foundation

/// Dumps the given value's contents using its mirror to standard output.
///
/// This function aims to dump the contents of a value into a nicely formatted, tree-like
/// description. It works with any value passed to it, and tries a few things to turn the value into
/// a string:
///
/// 1. If the value conforms to ``CustomDumpStringConvertible``, then the string returned from
///    `customDumpDescription` is used immediately.
/// 2. If the value conforms to ``CustomDumpRepresentable``, then the value it returns from
///    `customDumpValue` is used for the dump instead.
/// 3. If the value conforms to ``CustomDumpReflectable``, the custom mirror returned from
///    `customDumpMirror` is used for the dump instead.
/// 4. Otherwise, the default mirror returned from `Mirror.init(reflecting:)` is used, which will
///    either come from the type's `CustomReflectable` conformance, or from the default mirror
///    representation of the value.
///
/// - Parameters:
///   - value: The value to output to the `target` stream.
///   - name: A label to use when writing the contents of `value`. When `nil` is passed, the label
///     is omitted. The default is `nil`.
///   - indent: The number of spaces to use as an indent for each line of the output. The default is
///     `0`.
///   - maxDepth: The maximum depth to descend when writing the contents of a value that has nested
///     components. The default is `Int.max`.
/// - Returns: The instance passed as `value`.
@discardableResult public func customDump<T>(
    _ value: T,
    name: String? = nil,
    indent: Int = 0,
    maxDepth: Int = .max
) -> T {
    var target = ""
    let value = customDump(value, to: &target, name: name, indent: indent, maxDepth: maxDepth)
    print(target)
    return value
}

public extension String {
    /// Creates a string dumping the given value.
    init(customDumping subject: some Any) {
        var dump = ""
        customDump(subject, to: &dump)
        self = dump
    }
}

struct ObjectTracker {
    /// Whether the maximum depth hid a part of a value.
    var isTruncated = false
    private var idPerItem: [ObjectIdentifier: UInt] = [:]
    private var nextIDPerType: [String: UInt] = [:]
    /// Keeps the visited objects alive. A new object could get the address of a freed one, and with
    /// it the same identifier.
    private var visitedValues: [Any] = []

    /// Returns the number that tells an object from the others of its type, and whether the object
    /// was visited before.
    mutating func visit(
        _ item: ObjectIdentifier,
        of value: Any,
        typeName: String,
        startingAt firstID: UInt
    ) -> (id: UInt, wasVisited: Bool) {
        if let id = idPerItem[item] {
            return (id, true)
        }
        let id = nextIDPerType[typeName, default: firstID]
        nextIDPerType[typeName] = id + 1
        idPerItem[item] = id
        visitedValues.append(value)
        return (id, false)
    }
}

/// Dumps the given value's contents using its mirror to the specified output stream.
///
/// - Parameters:
///   - value: The value to output to the `target` stream.
///   - target: The stream to use for writing the contents of `value`.
///   - name: A label to use when writing the contents of `value`. When `nil` is passed, the label
///     is omitted. The default is `nil`.
///   - indent: The number of spaces to use as an indent for each line of the output. The default is
///     `0`.
///   - maxDepth: The maximum depth to descend when writing the contents of a value that has nested
///     components. The default is `Int.max`.
/// - Returns: The instance passed as `value`.
@discardableResult public func customDump<T>(
    _ value: T,
    to target: inout some TextOutputStream,
    name: String? = nil,
    indent: Int = 0,
    maxDepth: Int = .max
) -> T {
    if T.self is AnyObject.Type, withUnsafeBytes(of: value, { $0.allSatisfy { $0 == 0 } }) {
        target.write((name.map { "\($0): " } ?? "").appending("(null pointer)").indenting(by: indent))
        return value
    }
    var tracker = ObjectTracker()
    target.write(
        _customDump(value, name: name, indent: indent, isRoot: true, maxDepth: maxDepth, tracker: &tracker)
    )
    return value
}

func _customDump(
    _ value: Any,
    name: String?,
    nameSuffix: String = ":",
    indent: Int,
    isRoot: Bool,
    maxDepth: Int,
    tracker: inout ObjectTracker
) -> String {
    var dumper = Dumper(tracker: tracker)
    // NB: Without a second reference, the dumper changes the tracker in place instead of a copy.
    tracker = ObjectTracker()
    defer { tracker = dumper.tracker }
    return dumper.dump(
        value,
        name: name,
        nameSuffix: nameSuffix,
        indent: indent,
        isRoot: isRoot,
        maxDepth: maxDepth
    )
}

/// Dumps a value and everything in it with a list of steps instead of recursion.
///
/// Every level of a recursion would need several kilobytes of the stack in a debug build, and the
/// threads of Swift concurrency only have 512 kilobytes. Another thread with a larger stack is not
/// an option, because the code of the dumped types can depend on the current actor and on
/// task-local values.
private struct Dumper {
    typealias Step = (inout Dumper) -> Void
    typealias Transform = (inout Dumper, inout Mirror.Child, Int) -> Void

    var tracker: ObjectTracker
    private var out = ""
    /// The outputs that wait for the end of a value that is dumped on its own.
    private var outerOutputs: [String] = []
    /// What is left to do. The last step is the next one.
    private var steps: [Step] = []

    init(tracker: ObjectTracker) {
        self.tracker = tracker
    }

    mutating func dump(
        _ value: Any,
        name: String?,
        nameSuffix: String,
        indent: Int,
        isRoot: Bool,
        maxDepth: Int
    ) -> String {
        out = String(repeating: " ", count: indent)
        write(value, name: name, nameSuffix: nameSuffix, indent: indent, isRoot: isRoot, maxDepth: maxDepth)
        while let step = steps.popLast() {
            step(&self)
        }
        return out
    }

    private mutating func write(_ text: String, indent: Int) {
        out += text.utf8.contains(UInt8(ascii: "\n"))
            ? text.replacingOccurrences(of: "\n", with: "\n" + String(repeating: " ", count: indent))
            : text
    }

    /// Writes the start of a value, and adds steps for the rest.
    ///
    /// - Parameter indent: The indent of the lines after the first one.
    private mutating func write( // swiftlint:disable:this cyclomatic_complexity
        _ value: Any,
        name: String?,
        nameSuffix: String,
        indent: Int,
        isRoot: Bool,
        maxDepth: Int
    ) {
        if let name {
            write("\(name)\(nameSuffix) ", indent: indent)
        }
        let mirror = Mirror(customDumpReflecting: value)

        switch (value, mirror.displayStyle) {
            case let (value as Any.Type, _):
                write("\(typeName(value)).self", indent: indent)

            case let (value as any CustomDumpStringConvertible, _):
                write(value.customDumpDescription, indent: indent)

            case let (object as any _CustomDiffObject, _):
                let item = object._objectIdentifier
                let customType = object._customDiffType
                let (_, value) = object._customDiffValues
                let valueMirror = Mirror(customDumpReflecting: value)
                let subjectType =
                    customType.map { typeName($0) }
                        ?? typeName(valueMirror.subjectType)
                let (id, wasVisited) = tracker.visit(item, of: object, typeName: subjectType, startingAt: 1)
                write("#\(id) ", indent: 0)
                if wasVisited {
                    write("\(subjectType)(↩︎)", indent: indent)
                } else if customType != nil {
                    writeChildren(
                        of: valueMirror,
                        prefix: "\(subjectType)(",
                        suffix: ")",
                        indent: indent,
                        maxDepth: maxDepth,
                        filter: macroPropertyFilter(for: value)
                    )
                } else {
                    steps.append {
                        $0.write(value, name: nil, nameSuffix: "", indent: indent, isRoot: false, maxDepth: maxDepth)
                    }
                }

            case let (value as any CustomDumpRepresentable, _):
                let value = value.customDumpValue
                steps.append {
                    $0.write(value, name: nil, nameSuffix: "", indent: indent, isRoot: false, maxDepth: maxDepth)
                }

            case let (value as AnyObject, .class?):
                let item = ObjectIdentifier(value)
                let subjectType = typeName(mirror.subjectType)
                let (id, wasVisited) = tracker.visit(item, of: value, typeName: subjectType, startingAt: 0)
                if id > 0 {
                    write("#\(id) ", indent: 0)
                }
                if wasVisited {
                    write("\(subjectType)(↩︎)", indent: indent)
                } else {
                    writeChildren(
                        of: Mirror(value, children: mirror.childrenWithInherited),
                        prefix: "\(subjectType)(",
                        suffix: ")",
                        indent: indent,
                        maxDepth: maxDepth,
                        filter: macroPropertyFilter(for: value)
                    )
                }

            case (_, .collection?):
                writeChildren(
                    of: mirror,
                    prefix: "[",
                    suffix: "]",
                    indent: indent,
                    maxDepth: maxDepth,
                    map: { _, child, offset in child.label = "[\(offset)]" }
                )

            case (_, .dictionary?):
                if mirror.children.isEmpty {
                    write("[:]", indent: indent)
                } else {
                    writeChildren(
                        of: mirror,
                        prefix: "[",
                        suffix: "]",
                        indent: indent,
                        maxDepth: maxDepth,
                        shouldSort: mirror.subjectType is any _UnorderedCollection.Type,
                        map: { dumper, child, _ in
                            guard let pair = dictionaryEntry(child) else {
                                return
                            }
                            let key = _customDump(
                                pair.key.base,
                                name: nil,
                                indent: 0,
                                isRoot: false,
                                maxDepth: maxDepth - 1,
                                tracker: &dumper.tracker
                            )
                            child = (key, pair.value)
                        }
                    )
                }

            case (_, .enum?):
                let type = typeName(mirror.subjectType)
                let prefix = isRoot ? "\(type)." : "."
                if let child = mirror.children.first {
                    let childMirror = Mirror(customDumpReflecting: child.value)
                    let associatedValuesMirror =
                        childMirror.displayStyle == .tuple
                            ? childMirror
                            : Mirror(value, unlabeledChildren: [child.value], displayStyle: .tuple)
                    writeChildren(
                        of: associatedValuesMirror,
                        prefix: "\(prefix)\(child.label ?? "@unknown")(",
                        suffix: ")",
                        indent: indent,
                        maxDepth: maxDepth,
                        map: { _, child, _ in removeTupleLabel(&child) }
                    )
                } else if let name = enumCaseName(value) {
                    write("\(prefix)\(name)", indent: indent)
                } else if !(value is any CustomStringConvertible), !(value is any CustomDebugStringConvertible),
                          let rawValue = importedEnumRawValue(value) {
                    write("\(type)(rawValue: \(rawValue))", indent: indent)
                } else {
                    write("\(prefix)\(value)", indent: indent)
                }

            case (_, .optional?):
                if let depth = nestedNilDepth(mirror) {
                    // NB: Without the outer optionals, `.some(nil)` would look like `.none`.
                    write(
                        String(repeating: "Optional(", count: depth) + "nil" + String(repeating: ")", count: depth),
                        indent: indent
                    )
                } else if let value = mirror.children.first?.value {
                    steps.append {
                        $0.write(value, name: nil, nameSuffix: "", indent: indent, isRoot: false, maxDepth: maxDepth)
                    }
                }

            case (_, .set?):
                writeChildren(
                    of: mirror,
                    prefix: "Set([",
                    suffix: "])",
                    indent: indent,
                    maxDepth: maxDepth,
                    shouldSort: mirror.subjectType is any _UnorderedCollection.Type
                )

            case (_, .struct?):
                writeChildren(
                    of: mirror,
                    prefix: "\(typeName(mirror.subjectType))(",
                    suffix: ")",
                    indent: indent,
                    maxDepth: maxDepth,
                    filter: macroPropertyFilter(for: value)
                )

            case (_, .tuple?):
                writeChildren(
                    of: mirror,
                    prefix: "(",
                    suffix: ")",
                    indent: indent,
                    maxDepth: maxDepth,
                    map: { _, child, _ in removeTupleLabel(&child) }
                )

            default:
                write(leaf(value, isNamed: name != nil, maxDepth: maxDepth), indent: indent)
        }
    }

    private mutating func writeChildren(
        of mirror: Mirror,
        prefix: String,
        suffix: String,
        indent: Int,
        maxDepth: Int,
        shouldSort: Bool = false,
        filter isIncluded: (Mirror.Child) -> Bool = { _ in true },
        map transform: @escaping Transform = { _, _, _ in }
    ) {
        write(prefix, indent: indent)
        if mirror.children.isEmpty {
            write(suffix, indent: indent)
        } else if mirror.isSingleValueContainer {
            outerOutputs.append(out)
            out = ""
            steps.append { dumper in
                let childOut = dumper.out
                dumper.out = dumper.outerOutputs.removeLast()
                if !childOut.contains("\n") {
                    dumper.write(childOut, indent: indent)
                } else if maxDepth <= 0 {
                    dumper.tracker.isTruncated = true
                    dumper.write("…", indent: indent)
                } else {
                    dumper.write("\n\(childOut.indenting(by: 2))\n", indent: indent)
                }
                dumper.write(suffix, indent: indent)
            }
            let child = mirror.children[mirror.children.startIndex]
            write(child.value, name: child.label, nameSuffix: ":", indent: 0, isRoot: false, maxDepth: maxDepth - 1)
        } else if maxDepth <= 0 {
            tracker.isTruncated = true
            write("…\(suffix)", indent: indent)
        } else {
            var children = mirror.children.filter(isIncluded)
            if shouldSort {
                children = sortedByDump(children, maxDepth: maxDepth - 1, tracker: tracker)
            }
            write("\n", indent: indent)
            writeChild(at: 0, of: children, suffix: suffix, indent: indent, maxDepth: maxDepth, map: transform)
        }
    }

    private mutating func writeChild(
        at offset: Int,
        of children: [Mirror.Child],
        suffix: String,
        indent: Int,
        maxDepth: Int,
        map transform: @escaping Transform
    ) {
        guard offset < children.count else {
            write(suffix, indent: indent)
            return
        }
        steps.append {
            $0.write(offset == children.count - 1 ? "\n" : ",\n", indent: indent)
            $0.writeChild(
                at: offset + 1,
                of: children,
                suffix: suffix,
                indent: indent,
                maxDepth: maxDepth,
                map: transform
            )
        }
        var child = children[offset]
        transform(&self, &child, offset)
        write("  ", indent: indent)
        steps.append {
            $0.write(
                child.value,
                name: child.label,
                nameSuffix: ":",
                indent: indent + 2,
                isRoot: false,
                maxDepth: maxDepth - 1
            )
        }
    }

    /// The text of a value without children.
    private mutating func leaf(_ value: Any, isNamed: Bool, maxDepth: Int) -> String {
        guard let value = String(stringProtocol: value) else {
            return "\(value)"
        }
        if value.contains(where: \.isNewline) {
            guard maxDepth > 0 else {
                tracker.isTruncated = true
                return "\"…\""
            }
            let hashes = String(repeating: "#", count: value.hashCount(isMultiline: true))
            let indent = isNamed ? 2 : 0
            return """
            \(hashes)\"""
            \(value.indenting(by: indent))
            \("\"\"\"".indenting(by: indent))\(hashes)
            """
        }
        if value.contains("\"") || value.contains("\\") {
            let hashes = String(repeating: "#", count: max(value.hashCount(isMultiline: false), 1))
            return "\(hashes)\"\(value)\"\(hashes)"
        }
        return value.debugDescription
    }
}

/// How many optionals are around a `nil`, or `nil` when the optional has a value.
private func nestedNilDepth(_ mirror: Mirror) -> Int? {
    var mirror = mirror
    var depth = 0
    while mirror.displayStyle == .optional {
        guard let value = mirror.children.first?.value else {
            return depth
        }
        mirror = Mirror(reflecting: value)
        depth += 1
    }
    return nil
}

/// Removes the label that the mirror of a tuple gives an element without one, such as `.0`.
func removeTupleLabel(_ child: inout Mirror.Child) {
    if child.label?.first == "." {
        child.label = nil
    }
}

func macroPropertyFilter(for value: Any) -> (Mirror.Child) -> Bool {
    value is any CustomDumpReflectable
        ? { _ in true }
        : { $0.label.map { !$0.hasPrefix("_$") } ?? true }
}
