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
    var tracker = ObjectTracker()

    // swiftlint:disable:next cyclomatic_complexity
    func diffHelp(
        _ lhs: Any,
        _ rhs: Any,
        lhsName: String?,
        rhsName: String?,
        separator: Separator,
        indent: Int,
        isRoot: Bool
    ) -> String {
        let rhsName = rhsName ?? lhsName
        guard !isMirrorEqual(lhs, rhs) else {
            return _customDump(
                lhs,
                name: rhsName,
                indent: indent,
                isRoot: isRoot,
                maxDepth: 0,
                tracker: &tracker
            )
            .appending(separator.both)
            .indenting(with: format.both + " ")
        }

        let lhsMirror = Mirror(customDumpReflecting: lhs)
        let rhsMirror = Mirror(customDumpReflecting: rhs)
        var out = ""

        func diffEverything() {
            var lhs = _customDump(
                lhs,
                name: lhsName,
                indent: indent,
                isRoot: isRoot,
                maxDepth: .max,
                tracker: &tracker
            )
            var rhs = _customDump(
                rhs,
                name: rhsName,
                indent: indent,
                isRoot: isRoot,
                maxDepth: .max,
                tracker: &tracker
            )
            if lhs == rhs {
                if lhsMirror.subjectType != rhsMirror.subjectType {
                    lhs.append(" as \(typeName(lhsMirror.subjectType))")
                    rhs.append(" as \(typeName(rhsMirror.subjectType))")
                }
            }
            lhs.append(separator.first)
            rhs.append(separator.second)

            print(
                lhs.indenting(with: format.first + " "),
                to: &out
            )
            print(
                rhs.indenting(with: format.second + " "),
                terminator: "",
                to: &out
            )
        }

        guard lhsMirror.subjectType == rhsMirror.subjectType else {
            diffEverything()
            return out
        }

        func diffChildren(
            lhs: Any = lhs,
            rhs: Any = rhs,
            _ lhsMirror: Mirror,
            _ rhsMirror: Mirror,
            lhsName: String? = lhsName,
            rhsName: String? = rhsName,
            nameSuffix: String = ":",
            prefix: String,
            suffix: String,
            elementIndent: Int,
            elementSeparator: String,
            collapseUnchanged: Bool,
            filter isIncluded: (Mirror.Child) -> Bool = { _ in true },
            matching: ChildMatching = .labels,
            isUnordered: Bool = false,
            map transform: (inout Mirror.Child, Int, _ isUnchanged: Bool) -> Void = { _, _, _ in }
        ) {
            var lhsChildren = lhsMirror.childrenWithInherited.filter(isIncluded)
            var rhsChildren = rhsMirror.childrenWithInherited.filter(isIncluded)
            let difference: ChildDifference
            if isUnordered {
                lhsChildren = sortedByDump(lhsChildren, maxDepth: .max, tracker: tracker)
                rhsChildren = sortedByDump(rhsChildren, maxDepth: .max, tracker: tracker)
                difference = unorderedDifference(lhsChildren, &rhsChildren, matching: matching)
            } else {
                difference = orderedDifference(lhsChildren, rhsChildren, matching: matching)
            }

            if isMirrorEqual(lhsChildren, rhsChildren),
               !(lhs is any _CustomDiffObject),
               !(rhs is any _CustomDiffObject) {
                let lhsDump =
                    _customDump(
                        lhs,
                        name: lhsName,
                        nameSuffix: nameSuffix,
                        indent: indent,
                        isRoot: isRoot,
                        maxDepth: 0,
                        tracker: &tracker
                    ) + separator.first
                let rhsDump =
                    _customDump(
                        rhs,
                        name: rhsName,
                        nameSuffix: nameSuffix,
                        indent: indent,
                        isRoot: isRoot,
                        maxDepth: 0,
                        tracker: &tracker
                    ) + separator.second
                if lhsDump == rhsDump {
                    print(
                        "// Not equal but no difference detected:"
                            .indenting(by: indent)
                            .indenting(with: format.both + " "),
                        to: &out
                    )
                }
                print(
                    lhsDump.indenting(with: format.first + " "),
                    to: &out
                )
                print(
                    rhsDump.indenting(with: format.second + " "),
                    terminator: "",
                    to: &out
                )
                return
            }

            guard (!lhsMirror.isSingleValueContainer && !rhsMirror.isSingleValueContainer)
                || lhs is any _CustomDiffObject
                || rhs is any _CustomDiffObject else {
                print(
                    _customDump(
                        lhs,
                        name: lhsName,
                        nameSuffix: nameSuffix,
                        indent: indent,
                        isRoot: isRoot,
                        maxDepth: .max,
                        tracker: &tracker
                    )
                    .appending(separator.first)
                    .indenting(with: format.first + " "),
                    to: &out
                )
                print(
                    _customDump(
                        rhs,
                        name: rhsName,
                        nameSuffix: nameSuffix,
                        indent: indent,
                        isRoot: isRoot,
                        maxDepth: .max,
                        tracker: &tracker
                    )
                    .appending(separator.second)
                    .indenting(with: format.second + " "),
                    terminator: "",
                    to: &out
                )
                return
            }

            let name = rhsName.map { "\($0)\(nameSuffix) " } ?? ""
            print(
                name
                    .appending(prefix)
                    .indenting(by: indent)
                    .indenting(with: format.both + " "),
                to: &out
            )

            var lhsOffset = 0
            var rhsOffset = 0
            var unchangedBuffer: [Mirror.Child] = []

            // Every line needs a separator when its own value continues after it.
            func childSeparator(lhsOffset: Int? = nil, rhsOffset: Int? = nil) -> Separator {
                func text(after offset: Int?, of children: [Mirror.Child]) -> String {
                    guard let offset else {
                        return ""
                    }
                    return offset < children.count - 1 || !unchangedBuffer.isEmpty ? elementSeparator : ""
                }
                return Separator(
                    first: text(after: lhsOffset, of: lhsChildren),
                    second: text(after: rhsOffset, of: rhsChildren)
                )
            }

            func flushUnchanged() {
                guard collapseUnchanged else {
                    return
                }
                let buffer = unchangedBuffer
                unchangedBuffer.removeAll()
                let terminator = childSeparator(lhsOffset: lhsOffset - 1, rhsOffset: rhsOffset - 1).both + "\n"
                if !isUnordered, buffer.count == 1 {
                    let child = buffer[0]
                    print(
                        _customDump(
                            child.value,
                            name: child.label,
                            indent: indent + elementIndent,
                            isRoot: false,
                            maxDepth: 0,
                            tracker: &tracker
                        )
                        .indenting(with: format.both + " "),
                        terminator: terminator,
                        to: &out
                    )
                } else if !buffer.isEmpty {
                    print(
                        "… (\(buffer.count) unchanged)"
                            .indenting(by: indent + elementIndent)
                            .indenting(with: format.both + " "),
                        terminator: terminator,
                        to: &out
                    )
                }
            }

            while lhsOffset < lhsChildren.count || rhsOffset < rhsChildren.count {
                let isRemoval = difference.removals.contains(lhsOffset)
                let isInsertion = difference.insertions.contains(rhsOffset)

                if collapseUnchanged,
                   !isRemoval,
                   !isInsertion,
                   isMirrorEqual(lhsChildren[lhsOffset], rhsChildren[rhsOffset]) {
                    var child = rhsChildren[rhsOffset]
                    transform(&child, rhsOffset, true)
                    unchangedBuffer.append(child)
                    lhsOffset += 1
                    rhsOffset += 1
                    continue
                }

                if !isUnordered {
                    flushUnchanged()
                }

                switch (isRemoval, isInsertion) {
                    // NB: An element can change at its place, but another key or label is another child.
                    case (true, true) where matching == .elements,
                         (false, false):
                        var lhsChild = lhsChildren[lhsOffset]
                        var rhsChild = rhsChildren[rhsOffset]
                        transform(&lhsChild, isRemoval ? lhsOffset : rhsOffset, !isRemoval)
                        transform(&rhsChild, rhsOffset, !isInsertion)
                        print(
                            diffHelp(
                                lhsChild.value,
                                rhsChild.value,
                                lhsName: lhsChild.label,
                                rhsName: rhsChild.label,
                                separator: childSeparator(lhsOffset: lhsOffset, rhsOffset: rhsOffset),
                                indent: indent + elementIndent,
                                isRoot: false
                            ),
                            to: &out
                        )
                        lhsOffset += 1
                        rhsOffset += 1
                        continue

                    case (true, _):
                        var lhsChild = lhsChildren[lhsOffset]
                        transform(&lhsChild, lhsOffset, false)
                        print(
                            _customDump(
                                lhsChild.value,
                                name: lhsChild.label,
                                indent: indent + elementIndent,
                                isRoot: false,
                                maxDepth: .max,
                                tracker: &tracker
                            )
                            .indenting(with: format.first + " "),
                            terminator: childSeparator(lhsOffset: lhsOffset).first + "\n",
                            to: &out
                        )
                        lhsOffset += 1

                    case (false, true):
                        var rhsChild = rhsChildren[rhsOffset]
                        transform(&rhsChild, rhsOffset, false)
                        print(
                            _customDump(
                                rhsChild.value,
                                name: rhsChild.label,
                                indent: indent + elementIndent,
                                isRoot: false,
                                maxDepth: .max,
                                tracker: &tracker
                            )
                            .indenting(with: format.second + " "),
                            terminator: childSeparator(rhsOffset: rhsOffset).second + "\n",
                            to: &out
                        )
                        rhsOffset += 1
                }
            }

            flushUnchanged()

            print(
                suffix
                    .indenting(by: indent)
                    .indenting(with: format.both + " "),
                terminator: separator.both,
                to: &out
            )
        }

        switch (lhs, lhsMirror.displayStyle, rhs, rhsMirror.displayStyle) {
            case (is any CustomDumpStringConvertible, _, is any CustomDumpStringConvertible, _):
                diffEverything()

            case let (lhs as any _CustomDiffObject, _, rhs as any _CustomDiffObject, _):
                let lhsItem = lhs._objectIdentifier
                let rhsItem = rhs._objectIdentifier
                if lhsItem == rhsItem {
                    let object = lhs
                    let customType = lhs._customDiffType
                    let (lhs, rhs) = lhs._customDiffValues
                    let lhsMirror = Mirror(customDumpReflecting: lhs)
                    let rhsMirror = Mirror(customDumpReflecting: rhs)
                    let subjectType =
                        customType.map { typeName($0) }
                            ?? typeName(lhsMirror.subjectType)
                    var occurrence = tracker.occurrencePerType[subjectType, default: 1] {
                        didSet { tracker.occurrencePerType[subjectType] = occurrence }
                    }
                    var id: UInt {
                        let id = tracker.idPerItem[lhsItem, default: occurrence]
                        tracker.idPerItem[lhsItem] = id
                        return id
                    }
                    if tracker.visitedItems.contains(lhsItem) {
                        print(
                            "\(lhsName.map { "\($0): " } ?? "")#\(id) \(subjectType)(↩︎)\(separator.both)"
                                .indenting(by: indent)
                                .indenting(with: format.both + " "),
                            terminator: "",
                            to: &out
                        )
                    } else {
                        let id = id
                        tracker.visit(lhsItem, of: object)
                        occurrence += 1
                        diffChildren(
                            lhs: lhs,
                            rhs: rhs,
                            lhsMirror,
                            rhsMirror,
                            lhsName: "\(lhsName.map { "\($0): " } ?? "")#\(id)",
                            rhsName: "\(rhsName.map { "\($0): " } ?? "")#\(id)",
                            nameSuffix: "",
                            prefix: "\(subjectType)(",
                            suffix: ")",
                            elementIndent: 2,
                            elementSeparator: ",",
                            collapseUnchanged: false,
                            filter: macroPropertyFilter(for: lhs)
                        )
                    }
                } else {
                    diffEverything()
                }

            case let (lhs as any CustomDumpRepresentable, _, rhs as any CustomDumpRepresentable, _):
                out.write(
                    diffHelp(
                        lhs.customDumpValue,
                        rhs.customDumpValue,
                        lhsName: lhsName,
                        rhsName: rhsName,
                        separator: separator,
                        indent: indent,
                        isRoot: isRoot
                    )
                )

            case let (lhs as AnyObject, .class?, rhs as AnyObject, .class?):
                let lhsItem = ObjectIdentifier(lhs)
                let rhsItem = ObjectIdentifier(rhs)
                let subjectType = typeName(lhsMirror.subjectType)
                if lhsItem == rhsItem {
                    let id = tracker.id(for: lhsItem, typeName: subjectType, startingAt: 0)
                    let prefix = id > 0 ? "#\(id) \(subjectType)" : subjectType
                    if tracker.visitedItems.contains(lhsItem) {
                        print(
                            "\(rhsName.map { "\($0): " } ?? "")\(prefix)(↩︎)\(separator.both)"
                                .indenting(by: indent)
                                .indenting(with: format.both + " "),
                            terminator: "",
                            to: &out
                        )
                    } else {
                        tracker.visit(lhsItem, of: lhs)
                        tracker.occurrencePerType[subjectType, default: 0] += 1
                        diffChildren(
                            lhsMirror,
                            rhsMirror,
                            prefix: "\(prefix)(",
                            suffix: ")",
                            elementIndent: 2,
                            elementSeparator: ",",
                            collapseUnchanged: false,
                            filter: macroPropertyFilter(for: lhs)
                        )
                    }
                } else if !tracker.visitedItems.contains(lhsItem), !tracker.visitedItems.contains(rhsItem) {
                    diffEverything()
                } else {
                    if tracker.visitedItems.contains(lhsItem) {
                        let id = tracker.id(for: lhsItem, typeName: subjectType, startingAt: 0)
                        let lhsID = id > 0 ? "#\(id) " : ""
                        print(
                            "\(lhsName.map { "\($0): " } ?? "")\(lhsID)\(subjectType)(↩︎)\(separator.first)"
                                .indenting(by: indent)
                                .indenting(with: format.first + " "),
                            to: &out
                        )
                    } else {
                        print(
                            _customDump(
                                lhs,
                                name: lhsName,
                                indent: indent,
                                isRoot: isRoot,
                                maxDepth: .max,
                                tracker: &tracker
                            )
                            .appending(separator.first)
                            .indenting(with: format.first + " "),
                            to: &out
                        )
                    }
                    if tracker.visitedItems.contains(rhsItem) {
                        let id = tracker.id(for: rhsItem, typeName: subjectType, startingAt: 0)
                        let rhsID = id > 0 ? "#\(id) " : ""
                        print(
                            "\(rhsName.map { "\($0): " } ?? "")\(rhsID)\(subjectType)(↩︎)\(separator.second)"
                                .indenting(by: indent)
                                .indenting(with: format.second + " "),
                            terminator: "",
                            to: &out
                        )
                    } else {
                        print(
                            _customDump(
                                rhs,
                                name: rhsName,
                                indent: indent,
                                isRoot: isRoot,
                                maxDepth: .max,
                                tracker: &tracker
                            )
                            .appending(separator.second)
                            .indenting(with: format.second + " "),
                            terminator: "",
                            to: &out
                        )
                    }
                }

            case (_, .collection?, _, .collection?):
                diffChildren(
                    lhsMirror,
                    rhsMirror,
                    prefix: "[",
                    suffix: "]",
                    elementIndent: 2,
                    elementSeparator: ",",
                    collapseUnchanged: true,
                    matching: .elements,
                    map: { child, offset, _ in child.label = "[\(offset)]" }
                )

            case (_, .dictionary?, _, .dictionary?):
                diffChildren(
                    lhsMirror,
                    rhsMirror,
                    prefix: "[",
                    suffix: "]",
                    elementIndent: 2,
                    elementSeparator: ",",
                    collapseUnchanged: true,
                    matching: .keys,
                    isUnordered: lhsMirror.subjectType is any _UnorderedCollection.Type,
                    map: { child, _, isUnchanged in
                        guard let pair = dictionaryEntry(child) else {
                            return
                        }
                        child = (
                            _customDump(
                                pair.key.base,
                                name: nil,
                                indent: 0,
                                isRoot: false,
                                maxDepth: isUnchanged ? 1 : .max,
                                tracker: &tracker
                            ),
                            pair.value
                        )
                    }
                )

            case (_, .enum?, _, .enum?):
                guard let lhsChild = lhsMirror.children.first,
                      let rhsChild = rhsMirror.children.first,
                      let caseName = lhsChild.label,
                      caseName == rhsChild.label else {
                    diffEverything()
                    break
                }
                let lhsChildMirror = Mirror(customDumpReflecting: lhsChild.value)
                let rhsChildMirror = Mirror(customDumpReflecting: rhsChild.value)
                let lhsAssociatedValuesMirror =
                    lhsChildMirror.displayStyle == .tuple
                        ? lhsChildMirror
                        : Mirror(lhs, unlabeledChildren: [lhsChild.value], displayStyle: .tuple)
                let rhsAssociatedValuesMirror =
                    rhsChildMirror.displayStyle == .tuple
                        ? rhsChildMirror
                        : Mirror(rhs, unlabeledChildren: [rhsChild.value], displayStyle: .tuple)

                let subjectType = isRoot ? typeName(lhsMirror.subjectType) : ""
                diffChildren(
                    lhsAssociatedValuesMirror,
                    rhsAssociatedValuesMirror,
                    prefix: "\(subjectType).\(caseName)(",
                    suffix: ")",
                    elementIndent: 2,
                    elementSeparator: ",",
                    collapseUnchanged: false,
                    map: { child, _, _ in
                        if child.label?.first == "." {
                            child.label = nil
                        }
                    }
                )

            case (_, .optional?, _, .optional?):
                guard let lhsValue = lhsMirror.children.first?.value,
                      let rhsValue = rhsMirror.children.first?.value else {
                    diffEverything()
                    break
                }

                out.write(
                    diffHelp(
                        lhsValue,
                        rhsValue,
                        lhsName: lhsName,
                        rhsName: rhsName,
                        separator: separator,
                        indent: indent,
                        isRoot: isRoot
                    )
                )

            case (_, .set?, _, .set?):
                diffChildren(
                    lhsMirror,
                    rhsMirror,
                    prefix: "Set([",
                    suffix: "])",
                    elementIndent: 2,
                    elementSeparator: ",",
                    collapseUnchanged: true,
                    matching: .elements,
                    isUnordered: lhsMirror.subjectType is any _UnorderedCollection.Type
                )

            case (_, .struct?, _, .struct?):
                diffChildren(
                    lhsMirror,
                    rhsMirror,
                    prefix: "\(typeName(lhsMirror.subjectType))(",
                    suffix: ")",
                    elementIndent: 2,
                    elementSeparator: ",",
                    collapseUnchanged: false,
                    filter: macroPropertyFilter(for: lhs)
                )

            case (_, .tuple?, _, .tuple?):
                diffChildren(
                    lhsMirror,
                    rhsMirror,
                    prefix: "(",
                    suffix: ")",
                    elementIndent: 2,
                    elementSeparator: ",",
                    collapseUnchanged: false,
                    map: { child, _, _ in
                        if child.label?.first == "." {
                            child.label = nil
                        }
                    }
                )

            default:
                if let lhs = String(stringProtocol: lhs),
                   let rhs = String(stringProtocol: rhs),
                   lhs.contains(where: \.isNewline) || rhs.contains(where: \.isNewline) {
                    let (lhsLines, rhsLines) = lines(lhs, rhs)
                    let lhsMirror = Mirror(reflecting: lhsLines)
                    let rhsMirror = Mirror(reflecting: rhsLines)
                    let hashes = String(
                        repeating: "#",
                        count: max(lhs.hashCount(isMultiline: true), rhs.hashCount(isMultiline: true))
                    )
                    diffChildren(
                        lhsMirror,
                        rhsMirror,
                        prefix: "\(hashes)\"\"\"",
                        suffix: rhsName != nil ? "  \"\"\"\(hashes)" : "\"\"\"\(hashes)",
                        elementIndent: rhsName != nil ? 2 : 0,
                        elementSeparator: "",
                        collapseUnchanged: false,
                        matching: .elements
                    )
                } else {
                    diffEverything()
                }
        }

        return out
    }

    guard !isMirrorEqual(lhs, rhs) else {
        return nil
    }

    var diff = diffHelp(lhs, rhs, lhsName: nil, rhsName: nil, separator: Separator(first: "", second: ""), indent: 0, isRoot: true)
    if diff.last == "\n" {
        diff.removeLast()
    }
    return diff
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
    var rawValue: Substring

    var customDumpDescription: String {
        .init(self.rawValue)
    }
}

/// The lines of two texts. A carriage return is shown as `\r`, unless both texts consistently use
/// it in their line endings.
private func lines(_ lhs: String, _ rhs: String) -> (lhs: [Line], rhs: [Line]) {
    let hasWindowsLineEndings = [lhs, rhs].allSatisfy {
        !$0.replacingOccurrences(of: "\r\n", with: "").unicodeScalars.contains { $0 == "\r" || $0 == "\n" }
    }
    func lines(_ text: String) -> [Line] {
        guard !text.isEmpty else {
            return []
        }
        return text
            .replacingOccurrences(of: "\r", with: hasWindowsLineEndings ? "" : "\\r")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(Line.init(rawValue:))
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
