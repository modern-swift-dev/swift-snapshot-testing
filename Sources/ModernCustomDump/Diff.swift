import Foundation

/// Detects differences between two given values by comparing their mirrors and optionally returns
/// a formatted string describing it.
///
/// This can be a great tool to use for building debug tools for applications and libraries. For
/// example, this library uses ``diff(_:_:format:)`` to implement
/// ``expectNoDifference(_:_:_:fileID:filePath:line:column:)``, which asserts that two values are equal, and
/// if they are not the failure message is a nicely formatted diff showing exactly what part of the
/// values are not equal.
///
/// Further, the
/// [Composable Architecture](https://www.github.com/pointfreeco/swift-composable-architecture) uses
/// ``diff(_:_:format:)`` in a couple different ways:
///
/// * It is used to implement a tool that prints changes to application state over time as diffs
///   between the previous state and the current state whenever an action is sent to the store.
/// * It is also used in a testing tool so that when one fails to assert for how state may have
///   changed after sending an action, it can display a concise message showing the exact difference
///   in state.
///
/// - Parameters:
///   - lhs: An expression of type `T`.
///   - rhs: A second expression of type `T`.
///   - format: A format to use for the diff. By default it uses ASCII characters typically
///     associated with the "diff" format: "-" for removals, "+" for additions, and " " for
///     unchanged lines.
/// - Returns: A string describing any difference detected between values, or `nil` if no difference
///   is detected.
public func diff<T>(_ lhs: T, _ rhs: T, format: DiffFormat = .default) -> String? {
    guard !isMirrorEqual(lhs, rhs) else {
        return nil
    }
    var differ = Differ(format: format)
    var diff = differ.diff(lhs, rhs)
    if !differ.showsDifference {
        diff = "\(hiddenDifference.indenting(with: format.both + " "))\n\(diff)"
    }
    if diff.last == "\n" {
        diff.removeLast()
    }
    return diff
}

private let hiddenDifference = "// Not equal but no difference detected:"

/// Compares two values and everything in them with a list of steps instead of recursion, for the
/// same reason as a dump.
private struct Differ {
    typealias Step = (inout Differ) -> Void
    typealias Transform = (inout Differ, inout Mirror.Child, Int, _ isUnchanged: Bool) -> Void

    let format: DiffFormat
    private var tracker = ObjectTracker()
    /// Whether anything that belongs to only one of the values is written.
    private(set) var showsDifference = false
    private var out: [String] = []
    /// What is left to do. The last step is the next one.
    private var steps: [Step] = []

    init(format: DiffFormat) {
        self.format = format
    }

    mutating func diff(_ lhs: Any, _ rhs: Any) -> String {
        start(ValuePair(lhs: lhs, rhs: rhs, separator: Separator(first: "", second: ""), indent: 0, isRoot: true))
        while let step = steps.popLast() {
            step(&self)
        }
        return out.joined()
    }

    /// Writes text with a marker in front of every line, and no line break after it.
    private mutating func write(_ text: String, marker: String) {
        out.append(text.indenting(with: marker + " "))
    }

    private mutating func write(first text: String, separator: String) {
        showsDifference = true
        write(text + separator, marker: format.first)
    }

    private mutating func write(second text: String, separator: String) {
        showsDifference = true
        write(text + separator, marker: format.second)
    }

    private mutating func dump(
        _ value: Any,
        name: String?,
        nameSuffix: String = ":",
        indent: Int,
        isRoot: Bool,
        maxDepth: Int = .max
    ) -> String {
        _customDump(
            value,
            name: name,
            nameSuffix: nameSuffix,
            indent: indent,
            isRoot: isRoot,
            maxDepth: maxDepth,
            tracker: &tracker
        )
    }

    /// Writes the start of a difference, and adds steps for the rest.
    private mutating func start(_ values: ValuePair) {
        let (lhs, rhs) = (values.lhs, values.rhs)
        let (lhsMirror, rhsMirror) = (values.lhsMirror, values.rhsMirror)
        guard lhsMirror.subjectType == rhsMirror.subjectType else {
            writeEverything(values)
            return
        }

        switch (lhs, lhsMirror.displayStyle, rhs, rhsMirror.displayStyle) {
            case (is any CustomDumpStringConvertible, _, is any CustomDumpStringConvertible, _):
                writeEverything(values)

            case let (lhs as any _CustomDiffObject, _, rhs as any _CustomDiffObject, _):
                let item = lhs._objectIdentifier
                guard item == rhs._objectIdentifier else {
                    writeEverything(values)
                    return
                }
                let (lhsValue, rhsValue) = lhs._customDiffValues
                var values = values.replacing(lhsValue, rhsValue)
                let subjectType = typeName(lhs._customDiffType ?? values.lhsMirror.subjectType)
                let (id, wasVisited) = tracker.visit(item, of: lhs, typeName: subjectType, startingAt: 1)
                let name = "\(values.rhsName.map { "\($0): " } ?? "")#\(id)"
                if wasVisited {
                    write(
                        "\(name) \(subjectType)(↩︎)\(values.separator.both)".indenting(by: values.indent),
                        marker: format.both
                    )
                } else {
                    values.lhsName = name
                    values.rhsName = name
                    values.nameSuffix = ""
                    startChildren(
                        of: values,
                        prefix: "\(subjectType)(",
                        suffix: ")",
                        filter: macroPropertyFilter(for: lhsValue)
                    )
                }

            case let (lhs as any CustomDumpRepresentable, _, rhs as any CustomDumpRepresentable, _):
                let (lhsValue, rhsValue) = (lhs.customDumpValue, rhs.customDumpValue)
                let isUnchanged = isMirrorEqual(lhsValue, rhsValue)
                steps.append {
                    let values = values.replacing(lhsValue, rhsValue)
                    if isUnchanged {
                        $0.writeUnchanged(values)
                    } else {
                        $0.start(values)
                    }
                }

            case let (lhs as AnyObject, .class?, rhs as AnyObject, .class?):
                startObjects(lhs, rhs, values)

            case (_, .collection?, _, .collection?):
                startChildren(
                    of: values,
                    prefix: "[",
                    suffix: "]",
                    collapseUnchanged: true,
                    matching: .elements,
                    map: { _, child, offset, _ in child.label = "[\(offset)]" }
                )

            case (_, .dictionary?, _, .dictionary?):
                startChildren(
                    of: values,
                    prefix: "[",
                    suffix: "]",
                    collapseUnchanged: true,
                    matching: .keys,
                    isUnordered: lhsMirror.subjectType is any _UnorderedCollection.Type,
                    map: { differ, child, _, isUnchanged in
                        guard let pair = dictionaryEntry(child) else {
                            return
                        }
                        let key = differ.dump(
                            pair.key.base,
                            name: nil,
                            indent: 0,
                            isRoot: false,
                            maxDepth: isUnchanged ? 1 : .max
                        )
                        child = (key, pair.value)
                    }
                )

            case (_, .enum?, _, .enum?):
                guard let lhsChild = lhsMirror.children.first,
                      let rhsChild = rhsMirror.children.first,
                      let caseName = lhsChild.label,
                      caseName == rhsChild.label else {
                    writeEverything(values)
                    return
                }
                func associatedValues(of value: Any, _ child: Mirror.Child) -> Mirror {
                    let mirror = Mirror(customDumpReflecting: child.value)
                    return mirror.displayStyle == .tuple
                        ? mirror
                        : Mirror(value, unlabeledChildren: [child.value], displayStyle: .tuple)
                }
                var values = values
                values.lhsMirror = associatedValues(of: lhs, lhsChild)
                values.rhsMirror = associatedValues(of: rhs, rhsChild)
                startChildren(
                    of: values,
                    prefix: "\(values.isRoot ? typeName(lhsMirror.subjectType) : "").\(caseName)(",
                    suffix: ")",
                    map: { _, child, _, _ in removeTupleLabel(&child) }
                )

            case (_, .optional?, _, .optional?):
                guard let lhsValue = lhsMirror.children.first?.value,
                      let rhsValue = rhsMirror.children.first?.value else {
                    writeEverything(values)
                    return
                }
                steps.append { $0.start(values.replacing(lhsValue, rhsValue)) }

            case (_, .set?, _, .set?):
                startChildren(
                    of: values,
                    prefix: "Set([",
                    suffix: "])",
                    collapseUnchanged: true,
                    matching: .elements,
                    isUnordered: lhsMirror.subjectType is any _UnorderedCollection.Type
                )

            case (_, .struct?, _, .struct?):
                startChildren(
                    of: values,
                    prefix: "\(typeName(lhsMirror.subjectType))(",
                    suffix: ")",
                    filter: macroPropertyFilter(for: lhs)
                )

            case (_, .tuple?, _, .tuple?):
                startChildren(
                    of: values,
                    prefix: "(",
                    suffix: ")",
                    map: { _, child, _, _ in removeTupleLabel(&child) }
                )

            default:
                guard let lhs = String(stringProtocol: lhs),
                      let rhs = String(stringProtocol: rhs),
                      lhs.contains(where: \.isNewline) || rhs.contains(where: \.isNewline) else {
                    writeEverything(values)
                    return
                }
                let (lhsLines, rhsLines) = lines(lhs, rhs)
                var values = values
                values.lhsMirror = Mirror(reflecting: lhsLines)
                values.rhsMirror = Mirror(reflecting: rhsLines)
                let hashes = String(
                    repeating: "#",
                    count: max(lhs.hashCount(isMultiline: true), rhs.hashCount(isMultiline: true))
                )
                let elementIndent = values.rhsName != nil ? 2 : 0
                startChildren(
                    of: values,
                    prefix: "\(hashes)\"\"\"",
                    suffix: "\"\"\"\(hashes)".indenting(by: elementIndent),
                    elementIndent: elementIndent,
                    elementSeparator: "",
                    matching: .elements
                )
        }
    }

    /// Writes one line for two equal values.
    private mutating func writeUnchanged(_ values: ValuePair) {
        let text = dump(values.lhs, name: values.rhsName, indent: values.indent, isRoot: values.isRoot, maxDepth: 0)
        write(text + values.separator.both, marker: format.both)
    }

    /// Writes both values completely, the first one as removed and the second one as added.
    private mutating func writeEverything(_ values: ValuePair) {
        var lhsDump = dump(values.lhs, name: values.lhsName, indent: values.indent, isRoot: values.isRoot)
        var rhsDump = dump(values.rhs, name: values.rhsName, indent: values.indent, isRoot: values.isRoot)
        if lhsDump == rhsDump, values.lhsMirror.subjectType != values.rhsMirror.subjectType {
            lhsDump.append(" as \(typeName(values.lhsMirror.subjectType))")
            rhsDump.append(" as \(typeName(values.rhsMirror.subjectType))")
        }
        write(lhsDump, rhsDump, values)
    }

    /// Writes the dumps of both values, and says so when they look the same.
    private mutating func write(_ lhsDump: String, _ rhsDump: String, _ values: ValuePair) {
        // NB: The offsets of two elements can be different, but don't explain why the elements are.
        func withoutName(_ dump: String, _ name: String?) -> Substring {
            dump.dropFirst(name.map { values.indent + $0.count } ?? 0)
        }
        if withoutName(lhsDump, values.lhsName) == withoutName(rhsDump, values.rhsName) {
            explainHiddenDifference(at: out.count, indent: values.indent)
        }
        write(first: lhsDump, separator: values.separator.first)
        out.append("\n")
        write(second: rhsDump, separator: values.separator.second)
    }

    private mutating func explainHiddenDifference(at position: Int, indent: Int) {
        out.insert(hiddenDifference.indenting(by: indent).indenting(with: format.both + " ") + "\n", at: position)
    }

    private mutating func startObjects(_ lhs: AnyObject, _ rhs: AnyObject, _ values: ValuePair) {
        let lhsItem = ObjectIdentifier(lhs)
        let rhsItem = ObjectIdentifier(rhs)
        guard lhsItem == rhsItem else {
            // NB: The dump of an object printed before is only a reference to it.
            writeEverything(values)
            return
        }
        let subjectType = typeName(values.lhsMirror.subjectType)
        let (id, wasVisited) = tracker.visit(lhsItem, of: lhs, typeName: subjectType, startingAt: 0)
        let prefix = id > 0 ? "#\(id) \(subjectType)" : subjectType
        if wasVisited {
            write(
                "\(values.rhsName.map { "\($0): " } ?? "")\(prefix)(↩︎)\(values.separator.both)"
                    .indenting(by: values.indent),
                marker: format.both
            )
        } else {
            startChildren(
                of: values,
                prefix: "\(prefix)(",
                suffix: ")",
                filter: macroPropertyFilter(for: lhs)
            )
        }
    }

    private mutating func startChildren(
        of values: ValuePair,
        prefix: String,
        suffix: String,
        elementIndent: Int = 2,
        elementSeparator: String = ",",
        collapseUnchanged: Bool = false,
        matching: ChildMatching = .labels,
        isUnordered: Bool = false,
        filter isIncluded: (Mirror.Child) -> Bool = { _ in true },
        map transform: @escaping Transform = { _, _, _, _ in }
    ) {
        let isDiffObject = values.lhs is any _CustomDiffObject || values.rhs is any _CustomDiffObject
        var lhsChildren = values.lhsMirror.childrenWithInherited.filter(isIncluded)
        var rhsChildren = values.rhsMirror.childrenWithInherited.filter(isIncluded)
        let difference: ChildDifference
        if isUnordered {
            lhsChildren = sortedByDump(lhsChildren, maxDepth: .max, tracker: tracker)
            rhsChildren = sortedByDump(rhsChildren, maxDepth: .max, tracker: tracker)
            difference = unorderedDifference(lhsChildren, &rhsChildren, matching: matching)
        } else {
            difference = orderedDifference(lhsChildren, rhsChildren, matching: matching)
        }
        let unchangedOffsets = unchangedOffsets(lhsChildren, rhsChildren, difference: difference)

        func dump(_ value: Any, name: String?, maxDepth: Int) -> String {
            self.dump(
                value,
                name: name,
                nameSuffix: values.nameSuffix,
                indent: values.indent,
                isRoot: values.isRoot,
                maxDepth: maxDepth
            )
        }
        if !isDiffObject {
            if lhsChildren.count == rhsChildren.count, rhsChildren.count == unchangedOffsets.count {
                // NB: One object is on both sides, so the second dump must not refer to the first one.
                let trackerBefore = tracker
                let lhsDump = dump(values.lhs, name: values.lhsName, maxDepth: 0)
                tracker = trackerBefore
                write(lhsDump, dump(values.rhs, name: values.rhsName, maxDepth: 0), values)
                return
            }
            if values.lhsMirror.isSingleValueContainer || values.rhsMirror.isSingleValueContainer {
                write(
                    dump(values.lhs, name: values.lhsName, maxDepth: .max),
                    dump(values.rhs, name: values.rhsName, maxDepth: .max),
                    values
                )
                return
            }
        }

        let name = values.rhsName.map { "\($0)\(values.nameSuffix) " } ?? ""
        write((name + prefix).indenting(by: values.indent), marker: format.both)
        out.append("\n")
        continueChildren(
            ChildPairs(
                lhs: lhsChildren,
                rhs: rhsChildren,
                difference: difference,
                unchangedOffsets: unchangedOffsets,
                matching: matching,
                isUnordered: isUnordered,
                collapseUnchanged: collapseUnchanged,
                transform: transform,
                indent: values.indent + elementIndent,
                separator: elementSeparator,
                end: suffix.indenting(by: values.indent) + values.separator.both
            )
        )
    }

    /// Writes the children up to the next one that needs steps of its own.
    private mutating func continueChildren(_ children: ChildPairs) {
        var children = children
        while children.lhsOffset < children.lhs.count || children.rhsOffset < children.rhs.count {
            let (lhsOffset, rhsOffset) = (children.lhsOffset, children.rhsOffset)
            let isRemoval = children.difference.removals.contains(lhsOffset)
            let isInsertion = children.difference.insertions.contains(rhsOffset)

            if children.collapseUnchanged,
               !isRemoval,
               children.unchangedOffsets.contains(rhsOffset) {
                children.collapsedOffsets.append(rhsOffset)
                children.lhsOffset += 1
                children.rhsOffset += 1
                continue
            }

            if !children.isUnordered {
                writeCollapsed(&children)
            }

            switch (isRemoval, isInsertion) {
                // NB: An element can change at its place, but another key or label is another child.
                case (true, true) where children.matching == .elements,
                     (false, false):
                    var lhsChild = children.lhs[lhsOffset]
                    var rhsChild = children.rhs[rhsOffset]
                    let trackerBefore = tracker
                    children.transform(&self, &lhsChild, lhsOffset, !isRemoval)
                    if !isRemoval {
                        // NB: The label of both children is written once, so its objects are visited once.
                        tracker = trackerBefore
                    }
                    children.transform(&self, &rhsChild, rhsOffset, !isInsertion)
                    if !isRemoval {
                        lhsChild.label = rhsChild.label
                    }
                    let separator = children.separator(lhsOffset: lhsOffset, rhsOffset: rhsOffset)
                    children.lhsOffset += 1
                    children.rhsOffset += 1
                    steps.append { [children] in
                        $0.out.append("\n")
                        $0.continueChildren(children)
                    }
                    let isUnchanged = children.unchangedOffsets.contains(rhsOffset)
                    let values = ValuePair(
                        lhs: lhsChild.value,
                        rhs: rhsChild.value,
                        lhsName: lhsChild.label,
                        rhsName: rhsChild.label,
                        separator: separator,
                        indent: children.indent,
                        isRoot: false
                    )
                    steps.append {
                        if isUnchanged {
                            $0.writeUnchanged(values)
                        } else {
                            $0.start(values)
                        }
                    }
                    return

                case (true, _):
                    let separator = children.separator(lhsOffset: lhsOffset).first
                    let text = dump(children.lhs[lhsOffset], at: lhsOffset, of: children)
                    children.removals.append((text, lhsOffset, out.count))
                    write(first: text, separator: separator)
                    out.append("\n")
                    children.lhsOffset += 1

                case (false, true):
                    let separator = children.separator(rhsOffset: rhsOffset).second
                    let text = dump(children.rhs[rhsOffset], at: rhsOffset, of: children)
                    children.insertions[text, default: []].append(rhsOffset)
                    write(second: text, separator: separator)
                    out.append("\n")
                    children.rhsOffset += 1
            }
        }
        writeCollapsed(&children)
        write(children.end, marker: format.both)
        for removal in children.removals.reversed() where children.hidesDifference(of: removal) {
            explainHiddenDifference(at: removal.position, indent: children.indent)
        }
    }

    /// Dumps a complete child that only one of the values has.
    private mutating func dump(_ child: Mirror.Child, at offset: Int, of children: ChildPairs) -> String {
        var child = child
        children.transform(&self, &child, offset, false)
        return dump(child.value, name: child.label, indent: children.indent, isRoot: false)
    }

    private mutating func writeCollapsed(_ children: inout ChildPairs) {
        let offsets = children.collapsedOffsets
        guard let offset = offsets.last else {
            return
        }
        children.collapsedOffsets.removeAll()
        let text: String
        if !children.isUnordered, offsets.count == 1 {
            var child = children.rhs[offset]
            children.transform(&self, &child, offset, true)
            text = dump(child.value, name: child.label, indent: children.indent, isRoot: false, maxDepth: 0)
        } else {
            text = "… (\(offsets.count) unchanged)".indenting(by: children.indent)
        }
        let separator = children.separator(lhsOffset: children.lhsOffset - 1, rhsOffset: children.rhsOffset - 1)
        write(text + separator.both, marker: format.both)
        out.append("\n")
    }
}

/// The offsets in `rhs` of the children that are equal to their counterparts in `lhs`.
private func unchangedOffsets(
    _ lhs: [Mirror.Child],
    _ rhs: [Mirror.Child],
    difference: ChildDifference
) -> Set<Int> {
    let lhsOffsets = lhs.indices.filter { !difference.removals.contains($0) }
    let rhsOffsets = rhs.indices.filter { !difference.insertions.contains($0) }
    return Set(
        zip(lhsOffsets, rhsOffsets)
            .filter { isMirrorEqual(lhs[$0].value, rhs[$1].value) }
            .map(\.1)
    )
}

/// Two values of a difference, and how they appear in it.
private struct ValuePair {
    private(set) var lhs: Any
    private(set) var rhs: Any
    var lhsMirror: Mirror
    var rhsMirror: Mirror
    var lhsName: String?
    var rhsName: String?
    var nameSuffix = ":"
    let separator: Separator
    let indent: Int
    let isRoot: Bool

    init(
        lhs: Any,
        rhs: Any,
        lhsName: String? = nil,
        rhsName: String? = nil,
        separator: Separator,
        indent: Int,
        isRoot: Bool
    ) {
        self.lhs = lhs
        self.rhs = rhs
        lhsMirror = Mirror(customDumpReflecting: lhs)
        rhsMirror = Mirror(customDumpReflecting: rhs)
        self.lhsName = lhsName
        self.rhsName = rhsName
        self.separator = separator
        self.indent = indent
        self.isRoot = isRoot
    }

    /// Two other values that appear at the same place.
    func replacing(_ lhs: Any, _ rhs: Any) -> ValuePair {
        var values = self
        values.lhs = lhs
        values.rhs = rhs
        values.lhsMirror = Mirror(customDumpReflecting: lhs)
        values.rhsMirror = Mirror(customDumpReflecting: rhs)
        return values
    }
}

/// The children of two values, and how many of them are written.
private struct ChildPairs {
    typealias Removal = (text: String, offset: Int, position: Int)

    let lhs: [Mirror.Child]
    let rhs: [Mirror.Child]
    let difference: ChildDifference
    /// Offsets in `rhs` of the children that are equal to their counterparts.
    let unchangedOffsets: Set<Int>
    let matching: ChildMatching
    let isUnordered: Bool
    let collapseUnchanged: Bool
    let transform: Differ.Transform
    let indent: Int
    let separator: String
    let end: String
    var lhsOffset = 0
    var rhsOffset = 0
    /// Offsets in `rhs` of the children that wait to be written as one line.
    var collapsedOffsets: [Int] = []
    /// The children that only the first value has, and where they are in the output.
    var removals: [Removal] = []
    /// Offsets in `rhs` of the children that only the second value has, by their text.
    var insertions: [String: [Int]] = [:]

    /// Whether a child of the second value looks like this one, but is another one and not a moved one.
    func hidesDifference(of removal: Removal) -> Bool {
        (insertions[removal.text] ?? []).contains { !isMirrorEqual(lhs[removal.offset].value, rhs[$0].value) }
    }

    /// A line needs a separator when its own value goes on after it.
    func separator(lhsOffset: Int? = nil, rhsOffset: Int? = nil) -> Separator {
        func text(after offset: Int?, of children: [Mirror.Child]) -> String {
            guard let offset, offset < children.count - 1 || !collapsedOffsets.isEmpty else {
                return ""
            }
            return separator
        }
        return Separator(first: text(after: lhsOffset, of: lhs), second: text(after: rhsOffset, of: rhs))
    }
}

/// Describes how to format a difference between two values when using ``diff(_:_:format:)``.
///
/// Typically one simply wants to use "-" to denote removals, "+" to denote additions, and " " for
/// spacing. However, in some contexts, such as in `XCTest` failures, messages are displayed in a
/// non-monospaced font. In those times the simple "-" and " " characters do not properly line up
/// visually, and so you need to use different characters that visually look similar to "-" and " "
/// but have the proper widths.
///
/// This type comes with two pre-configured formats that you will probably want to use for most
/// situations: ``DiffFormat/default`` and ``DiffFormat/proportional``.
public struct DiffFormat: Sendable {
    /// A string prepended to lines that only appear in the string representation of the first value,
    /// e.g. a "removal."
    public var first: String

    /// A string prepended to lines that only appear in the string representation of the second value,
    /// e.g. an "insertion."
    public var second: String

    /// A string prepended to lines that appear in the string representation of both values, e.g.
    /// something "unchanged."
    public var both: String

    /// Creates a diff format from the prefixes of its three kinds of line.
    ///
    /// - Parameters:
    ///   - first: The prefix of lines found only in the first value.
    ///   - second: The prefix of lines found only in the second value.
    ///   - both: The prefix of unchanged lines.
    public init(
        first: String,
        second: String,
        both: String
    ) {
        self.first = first
        self.second = second
        self.both = both
    }

    /// The default format for ``diff(_:_:format:)`` output, appropriate for where monospaced fonts
    /// are used, e.g. console output.
    ///
    /// Uses ascii characters for removals (hyphen "-"), insertions (plus "+"), and unchanged (space
    /// " ").
    public static let `default` = Self(first: "-", second: "+", both: " ")

    /// A diff format appropriate for where proportional (non-monospaced) fonts are used, e.g. Xcode's
    /// failure overlays.
    ///
    /// Uses ascii plus ("+") for insertions, unicode minus sign ("−") for removals, and unicode
    /// figure space (" ") for unchanged. These three characters are more likely to render with equal
    /// widths in proportional fonts.
    public static let proportional = Self(first: "\u{2212}", second: "+", both: "\u{2007}")
}

private struct Line: CustomDumpStringConvertible, Hashable {
    var rawValue: String

    /// A carriage return is shown as `\r`.
    var customDumpDescription: String {
        rawValue.replacingOccurrences(of: "\r", with: "\\r")
    }
}

/// The lines of two texts, without the carriage returns of their line endings when both texts
/// consistently use them.
private func lines(_ lhs: String, _ rhs: String) -> (lhs: [Line], rhs: [Line]) {
    let hasWindowsLineEndings = [lhs, rhs].allSatisfy {
        !$0.replacingOccurrences(of: "\r\n", with: "").unicodeScalars.contains { $0 == "\r" || $0 == "\n" }
    }
    func lines(_ text: String) -> [Line] {
        guard !text.isEmpty else {
            return []
        }
        return (hasWindowsLineEndings ? text.replacingOccurrences(of: "\r", with: "") : text)
            .unicodeScalars
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { Line(rawValue: String($0)) }
    }
    return (lines(lhs), lines(rhs))
}

/// What follows the last line of the first and of the second value.
private struct Separator {
    var first: String
    var second: String

    /// What follows a line that belongs to both values.
    var both: String {
        first.isEmpty ? second : first
    }
}

public protocol _CustomDiffObject {
    var _customDiffValues: (Any, Any) { get }
    var _customDiffType: Any.Type? { get }
    var _objectIdentifier: ObjectIdentifier { get }
}

public extension _CustomDiffObject {
    var _customDiffType: Any.Type? {
        nil
    }
}

public extension _CustomDiffObject where Self: AnyObject {
    var _objectIdentifier: ObjectIdentifier {
        ObjectIdentifier(self)
    }
}
