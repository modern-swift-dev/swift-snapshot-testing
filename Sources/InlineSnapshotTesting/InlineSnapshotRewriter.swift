import Foundation
import SwiftParser
import SwiftSyntax

/// The outcome of rewriting the inline snapshots of one source file.
@_spi(Internals) public struct InlineSnapshotRewrite: Sendable {
    /// The new source text.
    public var source: String

    /// The recordings that are not part of the new source text.
    public var unplaced: [UnplacedInlineSnapshot]
}

/// A recording that was not written, and why.
@_spi(Internals) public struct UnplacedInlineSnapshot: Hashable, Sendable {
    public enum Reason: Hashable, Sendable {
        /// No call in the recorded function is where the assertion was.
        case assertionNotFound

        /// The assertion no longer has the expectation that the test ran with.
        case expectationChanged

        /// More than one assertion can be the one that was recorded.
        case ambiguous

        /// The call has a closure that can be the expectation, but that can also be another parameter.
        case anotherClosure

        /// The expectation is not a closure that can be replaced.
        case notRewritable

        /// The expectation has comments that writing the snapshot would delete.
        case comments

        /// The assertion ran more than once with different values.
        case conflictingValues

        /// The file could not be read or written.
        case fileError(String)
    }

    public var recording: InlineSnapshot
    public var reason: Reason

    public init(recording: InlineSnapshot, reason: Reason) {
        self.recording = recording
        self.reason = reason
    }
}

extension UnplacedInlineSnapshot.Reason: CustomStringConvertible {
    public var description: String {
        switch self {
            case .assertionNotFound:
                """
                Its assertion was not found in that function. If the file changed since the test was built, for example \
                because another test process recorded into it, build and run the test again.
                """

            case .expectationChanged:
                "The expectation in the file is not the one the test ran with. Build and run the test again."

            case .ambiguous:
                """
                Several assertions can be the recorded one. If the file changed since the test was built, build and run \
                the test again. Assertions in the same macro can't be told apart.
                """

            case .anotherClosure:
                """
                The call has a closure that may not be the snapshot. Write the snapshot in a closure with its label. If \
                the helper takes another closure before it, also set the 'trailingClosureOffset' of its syntax descriptor.
                """

            case .notRewritable:
                "Its expectation is not a closure that can be replaced. Change it by hand."

            case .comments:
                "Its expectation has comments that would be lost. Change it by hand."

            case .conflictingValues:
                "The assertion ran more than once with different values. Use a separate assertion for each value."

            case let .fileError(error):
                error
        }
    }
}

/// Writes recordings into source text, without file access.
///
/// A recording is only written to the call that made it, which is at the recorded position. If the source
/// changed after the test was built, the recorded line is not used. Instead, the function's assertions are
/// matched in order, and must still have the expectation the test ran with. A recording that fits more than
/// one of them, or only calls that may not be assertions, is not written.
///
/// - Parameters:
///   - source: The text of the source file.
///   - recordings: The snapshots recorded in this file.
///   - sourceChangedSinceBuild: Whether the text can differ from what the test was built from.
@_spi(Internals) public func rewriteInlineSnapshots(
    in source: String,
    recordings: [InlineSnapshot],
    sourceChangedSinceBuild: Bool
) -> InlineSnapshotRewrite {
    withLargeStack {
        InlineSnapshotRewriter(source: source)
            .rewrite(recordings, sourceChangedSinceBuild: sourceChangedSinceBuild)
    }
}

// MARK: - Private

/// Runs work on a thread with enough stack for parsing deeply nested code, also in debug builds.
func withLargeStack<Value: Sendable>(_ work: @escaping @Sendable () -> Value) -> Value {
    let result = LockIsolated<Value?>(nil)
    let finished = DispatchSemaphore(value: 0)
    let thread = Thread {
        let value = work()
        result.withLock { $0 = value }
        finished.signal()
    }
    thread.stackSize = 64 << 20
    thread.qualityOfService = .userInteractive
    thread.start()
    finished.wait()
    guard let value = result.withLock({ $0 }) else {
        preconditionFailure("The thread ended without a value.")
    }
    return value
}

private struct SourcePosition: Hashable {
    let line: Int
    let column: Int
}

/// Source text with the line and column numbers that the compiler reports.
private struct SourceText {
    let source: String
    private let utf8: [UInt8]
    private let lineStarts: [Int]

    init(_ source: String) {
        self.source = source
        self.utf8 = Array(source.utf8)
        self.lineStarts = [0] + utf8.indices.filter { [utf8] in utf8[$0] == UInt8(ascii: "\n") }.map { $0 + 1 }
    }

    /// The indentation of the first indented line.
    var indentUnit: String {
        lineStarts.indices.lazy
            .map(indentation(ofLineAt:))
            .first { !$0.isEmpty }
            ?? "    "
    }

    /// The line ending of the first line.
    var newline: String {
        lineStarts.count > 1 && utf8[..<(lineStarts[1] - 1)].last == UInt8(ascii: "\r") ? "\r\n" : "\n"
    }

    /// The text between two UTF-8 offsets.
    subscript(_ range: Range<Int>) -> Substring {
        let start = source.utf8.index(source.startIndex, offsetBy: range.lowerBound)
        return source[start ..< source.utf8.index(start, offsetBy: range.count)]
    }

    func position(of node: some SyntaxProtocol) -> SourcePosition {
        position(at: node.positionAfterSkippingLeadingTrivia.utf8Offset)
    }

    func position(at offset: Int) -> SourcePosition {
        let line = lineIndex(at: offset)
        return SourcePosition(line: line + 1, column: offset - lineStarts[line] + 1)
    }

    /// The whitespace at the start of the line that contains an offset.
    func indentation(at offset: Int) -> String {
        indentation(ofLineAt: lineIndex(at: offset))
    }

    private func indentation(ofLineAt index: Int) -> String {
        let indentation = utf8[lineStarts[index]...].prefix { $0 == UInt8(ascii: " ") || $0 == UInt8(ascii: "\t") }
        guard indentation.endIndex < utf8.endIndex,
              utf8[indentation.endIndex] != UInt8(ascii: "\n"),
              utf8[indentation.endIndex] != UInt8(ascii: "\r") else {
            return ""
        }
        return String(self[indentation.startIndex ..< indentation.endIndex])
    }

    private func lineIndex(at offset: Int) -> Int {
        var lines = lineStarts.indices
        while lines.count > 1 {
            let middle = lines.lowerBound + lines.count / 2
            lines = lineStarts[middle] <= offset ? middle ..< lines.upperBound : lines.lowerBound ..< middle
        }
        return lines.lowerBound
    }
}

/// A place in the source text that a recording can come from.
private struct CallSite {
    /// Where the compiler reports the calls to be. A call without parentheses can also be reported where
    /// its parentheses were before a trailing closure replaced them.
    let positions: [SourcePosition]

    /// One call, or all calls inside a macro, because the compiler reports the macro's position for them.
    var calls: [FunctionCallExprSyntax]
}

/// The snapshots that one execution of a call recorded.
private struct RecordedCall {
    let position: SourcePosition
    let function: String

    /// The recordings by the order of the closures they belong to, one for each closure.
    var recordings: [InlineSnapshot]

    var enclosingTypes: [[String]] {
        recordings.first?.enclosingTypes ?? []
    }

    func descriptors(after descriptor: InlineSnapshotSyntaxDescriptor) -> [InlineSnapshotSyntaxDescriptor] {
        recordings.map(\.syntaxDescriptor).filter { $0.trailingClosureOffset > descriptor.trailingClosureOffset }
    }
}

/// An expectation that a call doesn't have yet.
private struct NewClosure {
    let descriptor: InlineSnapshotSyntaxDescriptor
    let source: String

    var labeledSource: String {
        "\(descriptor.trailingClosureLabel): \(source)"
    }
}

/// Where a call keeps the expectation of a snapshot.
private enum Expectation {
    case argument(LabeledExprSyntax)
    case trailingClosure(ClosureExprSyntax)
    case additionalTrailingClosure(MultipleTrailingClosureElementSyntax)

    var closure: ClosureExprSyntax? {
        switch self {
            case let .argument(argument):
                argument.expression.as(ClosureExprSyntax.self)
            case let .trailingClosure(closure):
                closure
            case let .additionalTrailingClosure(element):
                element.closure
        }
    }

    var label: TokenSyntax? {
        switch self {
            case let .argument(argument):
                argument.label
            case .trailingClosure:
                nil
            case let .additionalTrailingClosure(element):
                element.label
        }
    }

    var node: Syntax {
        switch self {
            case let .argument(argument):
                Syntax(argument)
            case let .trailingClosure(closure):
                Syntax(closure)
            case let .additionalTrailingClosure(element):
                Syntax(element)
        }
    }
}

private enum ExpectationValue {
    case known(String?)

    /// The value is only known when the test runs.
    case unknown

    var isNil: Bool {
        if case .known(nil) = self {
            return true
        }
        return false
    }

    func isText(_ text: String?) -> Bool {
        if case let .known(value?) = self, text != nil {
            return Optional(value).hasSameText(as: text)
        }
        return false
    }
}

private enum ExpectationState: Equatable {
    case asRecorded
    case alreadyWritten
    case unplaced(UnplacedInlineSnapshot.Reason)
}

private struct Edit {
    let range: Range<Int>
    let replacement: String

    func overlaps(_ other: Edit) -> Bool {
        range.lowerBound < other.range.upperBound && other.range.lowerBound < range.upperBound
    }
}

/// A function, and the types that contain it from the outermost one to the innermost one.
private struct Declaration: Hashable {
    /// The value of `#function`.
    let name: String
    let types: [String]
}

// NB: Syntax trees never change, but older versions of swift-syntax don't declare them as sendable.
struct InlineSnapshotRewriter: @unchecked Sendable {
    private let text: SourceText
    private var sites: [CallSite] = []
    private var functions: Set<Declaration> = []

    /// The names of the library's assertions, and of the helpers in this file that call them.
    private var assertionNames: Set = ["assertInlineSnapshot", "assertInlineSnapshotAsync"]

    init(source: String) {
        self.text = SourceText(source)

        // NB: Older parser versions don't know raw identifiers, so parse a plain name of the same length.
        let rawName = /\b((?:func|struct|class|enum|actor|extension)[ \t]+`)([^`\n]+)`/
        let plainSource = source.replacing(rawName.matchingSemantics(.unicodeScalar)) {
            "\($0.1)\(String(repeating: "x", count: $0.2.utf8.count))`"
        }
        // NB: Debug builds of the parser stop at 25 nested brackets by default.
        var parser = Parser(plainSource, maximumNestingLevel: 256)
        var helpers: [FunctionDeclSyntax] = []
        var nodes: [(node: Syntax, macro: Int?)] = [(Syntax(SourceFileSyntax.parse(from: &parser)), nil)]
        while let (node, enclosingMacro) = nodes.popLast() {
            var macro = enclosingMacro
            if let call = node.as(FunctionCallExprSyntax.self) {
                if let macro {
                    sites[macro].calls.append(call)
                } else {
                    sites.append(CallSite(positions: positions(of: call), calls: [call]))
                }
            } else if macro == nil, node.is(MacroExpansionExprSyntax.self) || node.is(MacroExpansionDeclSyntax.self) {
                macro = sites.count
                sites.append(CallSite(positions: [text.position(of: node)], calls: []))
            } else if let function = node.as(FunctionDeclSyntax.self) {
                functions.formUnion(declarations(around: Syntax(function.signature)))
                if function.signature.parameterClause.parameters.contains(where: passesOnColumn) {
                    helpers.append(function)
                }
            }
            nodes.append(contentsOf: node.children(viewMode: .sourceAccurate).reversed().map { ($0, macro) })
        }
        sites.sort { ($0.positions[0].line, $0.positions[0].column) < ($1.positions[0].line, $1.positions[0].column) }

        // NB: A helper can call another helper, so repeat this until no name is new.
        let calledNames = helpers.map { helper in
            (name(helper.name), Set(helper.body?.tokens(viewMode: .sourceAccurate).map(\.text) ?? []))
        }
        while let (helper, _) = calledNames.first(where: { helper, calledNames in
            !assertionNames.contains(helper) && !assertionNames.isDisjoint(with: calledNames)
        }) {
            assertionNames.insert(helper)
        }
    }

    /// Whether a parameter is the column of the call by default, as in every helper that asserts.
    private func passesOnColumn(_ parameter: FunctionParameterSyntax) -> Bool {
        parameter.defaultValue?.value.lastToken(viewMode: .sourceAccurate)?.text == "column"
    }

    /// The line of the expectation in the call that the compiler reports at a position.
    func expectationLine(for descriptor: InlineSnapshotSyntaxDescriptor, line: UInt, column: UInt) -> Int? {
        let position = SourcePosition(line: Int(clamping: line), column: Int(clamping: column))
        guard let calls = sites.first(where: { $0.positions.contains(position) })?.calls, calls.count == 1 else {
            return nil
        }
        return expectation(for: descriptor, in: calls[0]).map { text.position(of: $0.node).line }
    }

    private func positions(of call: FunctionCallExprSyntax) -> [SourcePosition] {
        if let leftParen = call.leftParen {
            return [text.position(of: leftParen)]
        }
        let calleeEnd = text.position(at: call.calledExpression.endPositionBeforeTrailingTrivia.utf8Offset)
        return call.trailingClosure.map { [text.position(of: $0), calleeEnd] } ?? [calleeEnd]
    }

    func rewrite(_ recordings: [InlineSnapshot], sourceChangedSinceBuild: Bool) -> InlineSnapshotRewrite {
        var unplaced: [UnplacedInlineSnapshot] = []
        let recordedCalls = recordedCalls(recordings, unplaced: &unplaced)
        let calls = sourceChangedSinceBuild
            ? callsInOrder(for: recordedCalls)
            : recordedCalls.map(callAtPosition(of:))

        var edits: [Edit] = []
        for (recordedCall, call) in zip(recordedCalls, calls) {
            switch call {
                case let .success(call):
                    var writable: [InlineSnapshot] = []
                    for recording in recordedCall.recordings where !recording.isUnchanged {
                        switch state(of: recording, from: recordedCall, in: call, sourceChangedSinceBuild: sourceChangedSinceBuild) {
                            case .asRecorded where losesComments(self.edits(for: [recording], of: recordedCall, in: call), in: call):
                                unplaced.append(UnplacedInlineSnapshot(recording: recording, reason: .comments))
                            case .asRecorded:
                                writable.append(recording)
                            case .alreadyWritten:
                                continue
                            case let .unplaced(reason):
                                unplaced.append(UnplacedInlineSnapshot(recording: recording, reason: reason))
                        }
                    }
                    let newEdits = self.edits(for: writable, of: recordedCall, in: call)
                    if newEdits.indices.contains(where: { newEdits[..<$0].contains(where: newEdits[$0].overlaps) }) {
                        unplaced += writable.unplaced(.notRewritable)
                    } else if losesComments(newEdits, in: call) {
                        unplaced += writable.unplaced(.comments)
                    } else if newEdits.contains(where: { edits.contains(where: $0.overlaps) }) {
                        // NB: The call is inside an expectation that is replaced.
                        unplaced += writable.unplaced(.assertionNotFound)
                    } else {
                        edits += newEdits
                    }
                case let .failure(error):
                    unplaced += recordedCall.recordings.unplaced(error.reason)
            }
        }
        return InlineSnapshotRewrite(source: applying(edits), unplaced: unplaced)
    }

    /// Changes the text. The edits must not overlap.
    private func applying(_ edits: [Edit]) -> String {
        var output = ""
        var end = 0
        let ordered = edits.enumerated().sorted {
            ($0.element.range.lowerBound, $0.element.range.upperBound, $0.offset)
                < ($1.element.range.lowerBound, $1.element.range.upperBound, $1.offset)
        }
        for (_, edit) in ordered {
            output += text[end ..< edit.range.lowerBound]
            output += edit.replacement
            end = edit.range.upperBound
        }
        return output + text[end ..< text.source.utf8.count]
    }

    /// Groups recordings by the call they come from, in source order.
    private func recordedCalls(
        _ recordings: [InlineSnapshot],
        unplaced: inout [UnplacedInlineSnapshot]
    ) -> [RecordedCall] {
        struct Key: Hashable {
            let position: SourcePosition
            let function: String
        }
        var calls: [Key: RecordedCall] = [:]
        for assertion in InlineSnapshotLog(recordings).assertions {
            let recording = assertion.recording
            if let conflict = assertion.conflict {
                unplaced += [recording, conflict].unplaced(.conflictingValues)
                continue
            }
            let position = SourcePosition(line: Int(clamping: recording.line), column: Int(clamping: recording.column))
            let call = RecordedCall(position: position, function: recording.function, recordings: [])
            calls[Key(position: position, function: recording.function), default: call].recordings.append(recording)
        }
        return calls.values
            .map { call in
                var call = call
                call.recordings.sort {
                    $0.syntaxDescriptor.trailingClosureOffset < $1.syntaxDescriptor.trailingClosureOffset
                }
                return call
            }
            .sorted {
                ($0.position.line, $0.position.column, $0.function) < ($1.position.line, $1.position.column, $1.function)
            }
    }
}

// MARK: Finding the recorded call

private struct UnplacedError: Error {
    let reason: UnplacedInlineSnapshot.Reason
}

private extension InlineSnapshotRewriter {
    /// Finds a call where the compiler reported it.
    ///
    /// Only calls inside a macro have the same position. If there is one call, it is the recorded one, also if
    /// a helper reports its own function.
    func callAtPosition(of recordedCall: RecordedCall) -> Result<FunctionCallExprSyntax, UnplacedError> {
        guard let site = sites.first(where: { $0.positions.contains(recordedCall.position) }) else {
            return .failure(UnplacedError(reason: .assertionNotFound))
        }
        if site.calls.count == 1 {
            return .success(site.calls[0])
        }
        let calls = site.calls.filter { call in
            declarations(around: Syntax(call)).contains { $0.name == recordedCall.function }
        }
        if calls.count == 1 {
            return .success(calls[0])
        }
        let assertions = calls.filter { isAssertion($0, of: recordedCall) }
        return call(for: recordedCall, in: assertions.isEmpty ? calls : assertions, sourceChangedSinceBuild: false)
    }

    /// Finds the calls after lines were added or removed.
    ///
    /// The calls of a function keep their column, their expectation and their order. A call is only found
    /// if no other assignment of recorded calls to calls in the source is possible.
    func callsInOrder(for recordedCalls: [RecordedCall]) -> [Result<FunctionCallExprSyntax, UnplacedError>] {
        var sites: [String: [CallSite]] = [:]
        for site in self.sites {
            for function in Set(site.calls.flatMap { functionNames(around: Syntax($0)) }) {
                sites[function, default: []].append(site)
            }
        }
        var results: [Int: Result<FunctionCallExprSyntax, UnplacedError>] = [:]
        for (function, indices) in Dictionary(grouping: recordedCalls.indices, by: { recordedCalls[$0].function }) {
            let sites = sites[function] ?? []
            let first = assign(indices, of: recordedCalls, to: Array(sites.indices), in: sites)
            let last = assign(indices.reversed(), of: recordedCalls, to: sites.indices.reversed(), in: sites)
            for index in indices {
                if let first = first[index], first == last[index] {
                    results[index] = call(for: recordedCalls[index], atMoved: sites[first])
                } else {
                    let reasons = sites.lazy.map { site -> UnplacedInlineSnapshot.Reason in
                        switch call(for: recordedCalls[index], atMoved: site) {
                            case .success: .ambiguous
                            case let .failure(error): error.reason
                        }
                    }
                    results[index] = .failure(UnplacedError(
                        reason: first[index] != nil || last[index] != nil || reasons.contains(.ambiguous) ? .ambiguous
                            : reasons.contains(.expectationChanged) ? .expectationChanged : .assertionNotFound
                    ))
                }
            }
        }
        return recordedCalls.indices.map { results[$0] ?? .failure(UnplacedError(reason: .assertionNotFound)) }
    }

    /// Gives each recorded call the next site that can be the recorded one.
    private func assign(
        _ indices: [Int],
        of recordedCalls: [RecordedCall],
        to siteIndices: [Int],
        in sites: [CallSite]
    ) -> [Int: Int] {
        var assigned: [Int: Int] = [:]
        var remaining = siteIndices[...]
        for index in indices {
            let position = remaining.firstIndex {
                if case .success = call(for: recordedCalls[index], atMoved: sites[$0]) {
                    return true
                }
                return false
            }
            if let position {
                assigned[index] = remaining[position]
                remaining = remaining[(position + 1)...]
            }
        }
        return assigned
    }

    /// Finds a recorded call at a site, whose line can be another one than when the test was built.
    private func call(
        for recordedCall: RecordedCall,
        atMoved site: CallSite
    ) -> Result<FunctionCallExprSyntax, UnplacedError> {
        guard site.positions.contains(where: { $0.column == recordedCall.position.column }) else {
            return .failure(UnplacedError(reason: .assertionNotFound))
        }
        // NB: If the test's type doesn't have the function, it is in a helper that can be in any type.
        let testTypes = recordedCall.enclosingTypes.filter {
            functions.contains(Declaration(name: recordedCall.function, types: $0))
        }
        let calls = site.calls.filter { call in
            isAssertion(call, of: recordedCall) && declarations(around: Syntax(call)).contains {
                $0.name == recordedCall.function && (testTypes.isEmpty || testTypes.contains($0.types))
            }
        }
        return call(for: recordedCall, in: calls, sourceChangedSinceBuild: true)
    }

    /// Finds the only call that has the expectation of a recorded call.
    private func call(
        for recordedCall: RecordedCall,
        in calls: [FunctionCallExprSyntax],
        sourceChangedSinceBuild: Bool
    ) -> Result<FunctionCallExprSyntax, UnplacedError> {
        let matches = calls.filter { call in
            recordedCall.recordings.allSatisfy {
                state(of: $0, from: recordedCall, in: call, sourceChangedSinceBuild: sourceChangedSinceBuild)
                    != .unplaced(.expectationChanged)
            }
        }
        return switch matches.count {
            case 1:
                .success(matches[0])
            case 0:
                .failure(UnplacedError(reason: calls.isEmpty ? .assertionNotFound : .expectationChanged))
            default:
                .failure(UnplacedError(reason: .ambiguous))
        }
    }

    /// Whether a call is known to be an inline snapshot assertion.
    ///
    /// Any function can be a helper from another file. It is known to be one if it has the text of the
    /// expectation.
    private func isAssertion(_ call: FunctionCallExprSyntax, of recordedCall: RecordedCall) -> Bool {
        if let callee = call.calledExpression.lastToken(viewMode: .sourceAccurate), assertionNames.contains(name(callee)) {
            return true
        }
        return expectations(of: call).compactMap(\.closure).map(value).contains { value in
            recordedCall.recordings.contains { value.isText($0.expected) || value.isText($0.actual) }
        }
    }

    /// The functions that `#function` can name in a node.
    func declarations(around syntax: Syntax) -> [Declaration] {
        let types = types(around: syntax)
        return functionNames(around: syntax).map { Declaration(name: $0, types: types) }
    }

    private func types(around syntax: Syntax) -> [String] {
        var types: [String] = []
        var node = syntax
        while let parent = node.parent {
            node = parent
            if let type = parent.as(ExtensionDeclSyntax.self) {
                types = type.extendedType.tokens(viewMode: .sourceAccurate).map(name).filter { $0 != "." } + types
            } else if parent.asProtocol((any DeclGroupSyntax).self) != nil,
                      let type = parent.asProtocol((any NamedDeclSyntax).self) {
                types.insert(name(type.name), at: 0)
            }
        }
        return types
    }

    /// The values that `#function` can have in a node.
    private func functionNames(around syntax: Syntax) -> [String] {
        var names: [String] = []
        var node = syntax
        while let parent = node.parent {
            defer { node = parent }
            if let function = parent.as(FunctionDeclSyntax.self) {
                let isOperator = if case .identifier = function.name.tokenKind {
                    false
                } else {
                    true
                }
                return [name(function.name) + labels(function.signature.parameterClause, areOmitted: isOperator)]
            } else if let initializer = parent.as(InitializerDeclSyntax.self) {
                return ["init" + labels(initializer.signature.parameterClause)]
            } else if let function = parent.as(SubscriptDeclSyntax.self) {
                return ["subscript" + labels(function.parameterClause, areOmitted: true)]
            } else if parent.is(DeinitializerDeclSyntax.self) {
                return ["deinit"]
            } else if let binding = parent.as(PatternBindingSyntax.self),
                      let pattern = binding.pattern.as(IdentifierPatternSyntax.self) {
                if node.is(AccessorBlockSyntax.self) {
                    return [name(pattern.identifier)]
                }
                // NB: The value of a stored property. In a function, the function's name follows.
                names.append(name(pattern.identifier))
            } else if let type = parent.asProtocol((any NamedDeclSyntax).self) {
                return names + [name(type.name)]
            } else if let type = parent.as(ExtensionDeclSyntax.self) {
                return names + [type.extendedType.lastToken(viewMode: .sourceAccurate).map(name) ?? ""]
            }
        }
        return names
    }

    private func name(_ token: TokenSyntax) -> String {
        text[range(of: token)].trimmingCharacters(in: ["`"])
    }

    /// - Parameter areOmitted: Whether a parameter with one name has no argument label.
    private func labels(_ parameters: FunctionParameterClauseSyntax, areOmitted: Bool = false) -> String {
        let labels = parameters.parameters.map {
            $0.secondName == nil && areOmitted ? "_:" : name($0.firstName) + ":"
        }
        return "(\(labels.joined()))"
    }
}

// MARK: Reading and writing expectations

private extension InlineSnapshotRewriter {
    func state(
        of recording: InlineSnapshot,
        from recordedCall: RecordedCall,
        in call: FunctionCallExprSyntax,
        sourceChangedSinceBuild: Bool
    ) -> ExpectationState {
        sourceChangedSinceBuild
            ? state(of: recording, from: recordedCall, inChanged: call)
            : state(of: recording, from: recordedCall, inUnchanged: call)
    }

    /// Whether edits delete or replace a comment of a call.
    func losesComments(_ edits: [Edit], in call: FunctionCallExprSyntax) -> Bool {
        func isLost(_ trivia: Trivia, at start: Int) -> Bool {
            var start = start
            return trivia.contains { piece in
                let range = start ..< start + piece.sourceLength.utf8Length
                start = range.upperBound
                return piece.isComment && edits.contains { $0.range.overlaps(range) }
            }
        }
        return call.tokens(viewMode: .sourceAccurate).contains {
            isLost($0.leadingTrivia, at: $0.position.utf8Offset) || isLost($0.trailingTrivia, at: end(of: $0))
        }
    }

    /// A call that is as the test ran it. Its text can be another one than the recorded expectation, because
    /// a helper can change it.
    private func state(
        of recording: InlineSnapshot,
        from recordedCall: RecordedCall,
        inUnchanged call: FunctionCallExprSyntax
    ) -> ExpectationState {
        guard let expectation = expectation(for: recording.syntaxDescriptor, in: call) else {
            let others = otherClosures(than: recordedCall, in: call)
            return if recording.expected == nil {
                others.contains { value(of: $0).isNil } ? .unplaced(.anotherClosure) : .asRecorded
            } else {
                .unplaced(others.isEmpty ? .notRewritable : .anotherClosure)
            }
        }
        guard let closure = expectation.closure else {
            return .unplaced(.notRewritable)
        }
        let value = value(of: closure)
        guard recording.expected != nil else {
            return value.isNil ? .asRecorded : .unplaced(.anotherClosure)
        }
        // NB: With several closures without a label, the default offset can be wrong.
        let isCertain = value.isText(recording.expected) || expectation.label != nil
            || recording.syntaxDescriptor.trailingClosureOffset > 0
            || expectations(of: call).count { $0.closure != nil && $0.label == nil } == 1
        return isCertain ? .asRecorded : .unplaced(.anotherClosure)
    }

    /// A call that can have changed since the test ran it.
    private func state(
        of recording: InlineSnapshot,
        from recordedCall: RecordedCall,
        inChanged call: FunctionCallExprSyntax
    ) -> ExpectationState {
        guard let expectation = expectation(for: recording.syntaxDescriptor, in: call) else {
            let others = otherClosures(than: recordedCall, in: call)
            if recording.expected == nil {
                // NB: This can be the expectation that was written since the build, without a label.
                let isUncertain = others.map(value).contains { $0.isNil || $0.isText(recording.actual) }
                return isUncertain ? .unplaced(.anotherClosure) : .asRecorded
            }
            if recording.actual == nil {
                return others.isEmpty ? .alreadyWritten : .unplaced(.anotherClosure)
            }
            let isUncertain = others.map(value).contains { $0.isText(recording.expected) }
            return .unplaced(isUncertain ? .anotherClosure : .expectationChanged)
        }
        guard let closure = expectation.closure else {
            return .unplaced(.notRewritable)
        }
        guard case let .known(value) = value(of: closure) else {
            return .unplaced(.expectationChanged)
        }
        if value.hasSameText(as: recording.expected) {
            return .asRecorded
        }
        return value.hasSameText(as: recording.actual) ? .alreadyWritten : .unplaced(.expectationChanged)
    }

    /// The value of a closure that only contains `nil` or a string literal without interpolation.
    private func value(of closure: ClosureExprSyntax) -> ExpectationValue {
        if expression(in: closure)?.is(NilLiteralExprSyntax.self) == true {
            return .known(nil)
        }
        return literal(in: closure)
            .flatMap { literal -> String? in
                // NB: The compiler reads any line ending as a line feed, but older parser versions don't.
                var parser = Parser(text[range(of: literal)].replacingOccurrences(of: "\r\n", with: "\n"))
                return ExprSyntax.parse(from: &parser).as(StringLiteralExprSyntax.self)?.representedLiteralValue
            }
            .map { .known($0) } ?? .unknown
    }

    func literal(in closure: ClosureExprSyntax) -> StringLiteralExprSyntax? {
        expression(in: closure)?.as(StringLiteralExprSyntax.self)
    }

    /// The expression of a closure that has nothing else, with or without `return`.
    private func expression(in closure: ClosureExprSyntax) -> ExprSyntax? {
        guard closure.signature == nil, closure.statements.count == 1, let item = closure.statements.first?.item else {
            return nil
        }
        return item.as(ReturnStmtSyntax.self)?.expression ?? item.as(ExprSyntax.self)
    }

    /// Finds an expectation by its label, then by its position, which only counts closure literals.
    ///
    /// Any other closure belongs to the user, whatever its text is.
    func expectation(
        for descriptor: InlineSnapshotSyntaxDescriptor,
        in call: FunctionCallExprSyntax
    ) -> Expectation? {
        if let argument = call.arguments.first(where: { $0.label.map { descriptor.contains(name($0)) } ?? false }) {
            return .argument(argument)
        }
        if let element = call.additionalTrailingClosures.first(where: { descriptor.contains(name($0.label)) }) {
            return .additionalTrailingClosure(element)
        }
        let arguments = Array(call.arguments)
        let offset = firstTrailingClosureOffset(in: call.arguments) + descriptor.trailingClosureOffset
        if arguments.indices.contains(offset), arguments[offset].label == nil {
            return .argument(arguments[offset])
        }
        return offset == arguments.count ? call.trailingClosure.map(Expectation.trailingClosure) : nil
    }

    /// The closures of a call that can be any of its parameters, and that are no expectation of a recording.
    ///
    /// Their text doesn't tell what they are: a helper can use its input as the expectation.
    private func otherClosures(than recordedCall: RecordedCall, in call: FunctionCallExprSyntax) -> [ClosureExprSyntax] {
        let known = recordedCall.recordings.compactMap { expectation(for: $0.syntaxDescriptor, in: call)?.node }
        return expectations(of: call).filter { !known.contains($0.node) }.compactMap(\.closure)
    }

    /// Everything in a call that can be an expectation.
    private func expectations(of call: FunctionCallExprSyntax) -> [Expectation] {
        [call.trailingClosure.map(Expectation.trailingClosure)].compactMap(\.self)
            + call.arguments.map(Expectation.argument)
            + call.additionalTrailingClosures.map(Expectation.additionalTrailingClosure)
    }

    private func firstTrailingClosureOffset(in arguments: LabeledExprListSyntax) -> Int {
        arguments
            .enumerated()
            .reversed()
            .prefix { $0.element.expression.is(ClosureExprSyntax.self) }
            .last?.offset
            ?? arguments.count
    }

    /// The edits that write recordings of one call.
    ///
    /// The first trailing closure has no label, so it only is the expected one if the call has every closure
    /// before it. Otherwise, expectations are written as arguments.
    func edits(
        for recordings: [InlineSnapshot],
        of recordedCall: RecordedCall,
        in call: FunctionCallExprSyntax
    ) -> [Edit] {
        var edits: [Edit] = []
        var newClosures: [NewClosure] = []
        var removed: [Syntax] = []
        for recording in recordings {
            switch (expectation(for: recording.syntaxDescriptor, in: call), recording.actual) {
                case let (expectation?, actual?):
                    edits += replace(expectation, with: actual, descriptor: recording.syntaxDescriptor, in: call)
                case let (expectation?, nil):
                    removed.append(expectation.node)
                case let (nil, actual?):
                    newClosures.append(NewClosure(
                        descriptor: recording.syntaxDescriptor,
                        source: closure(returning: actual, in: call)
                    ))
                case (nil, nil):
                    break
            }
        }
        edits += removeArguments(removed, from: call)

        if let trailingClosure = call.trailingClosure {
            let recording = recordedCall.recordings.first {
                expectation(for: $0.syntaxDescriptor, in: call)?.node == Syntax(trailingClosure)
            }
            let losesClosureBefore = recording.map { recording in
                recordedCall.recordings.contains {
                    $0.syntaxDescriptor.trailingClosureOffset < recording.syntaxDescriptor.trailingClosureOffset
                        && $0.actual == nil && $0.expected != nil
                }
            } ?? false
            guard !losesClosureBefore, !removed.contains(Syntax(trailingClosure)) else {
                return edits + moveClosuresIntoParentheses(
                    of: call,
                    recordedCall: recordedCall,
                    trailingClosureLabel: recording?.syntaxDescriptor.trailingClosureLabel ?? "",
                    removing: removed,
                    adding: newClosures
                )
            }
        }

        edits += removeTrailingClosures(removed, from: call)
        var hasTrailingClosure = call.trailingClosure != nil
        var newArguments: [NewClosure] = []
        for closure in newClosures {
            if hasTrailingClosure {
                let previous = call.additionalTrailingClosures
                    .prefix(index(for: closure.descriptor, of: recordedCall, in: call)).last.map(Syntax.init)
                    ?? call.trailingClosure.map(Syntax.init)
                    ?? Syntax(call)
                let position = end(of: previous)
                edits.append(Edit(range: position ..< position, replacement: " \(closure.labeledSource)"))
            } else if needsLabel(closure.descriptor, of: recordedCall, in: call) {
                newArguments.append(closure)
            } else {
                hasTrailingClosure = true
                let parentheses = end(of: call.calledExpression) ..< end(of: call)
                let range = text[parentheses] == "()" ? parentheses : end(of: call) ..< end(of: call)
                edits.append(Edit(range: range, replacement: " \(closure.source)"))
            }
        }
        return newArguments.isEmpty ? edits : edits + add(newArguments, to: call, of: recordedCall, removing: removed)
    }

    /// Whether a new expectation must be an argument with a label.
    ///
    /// Without a label it would be the first closure that a helper takes and that the call leaves out. It also
    /// can't come after the arguments that pass on the source location.
    private func needsLabel(
        _ descriptor: InlineSnapshotSyntaxDescriptor,
        of recordedCall: RecordedCall,
        in call: FunctionCallExprSyntax
    ) -> Bool {
        let hasLocation = call.arguments.contains { argument in
            ["fileID", "filePath", "line", "column"].contains(argument.label.map(name) ?? "")
        }
        return descriptor.trailingClosureOffset > 0
            || hasLocation
            || call.arguments.contains { $0.expression.is(ClosureExprSyntax.self) }
            || recordedCall.recordings.contains { expectation(for: $0.syntaxDescriptor, in: call) != nil }
    }

    private func replace(
        _ expectation: Expectation,
        with actual: String,
        descriptor: InlineSnapshotSyntaxDescriptor,
        in call: FunctionCallExprSyntax
    ) -> [Edit] {
        var edits: [Edit] = []
        if let label = expectation.label, descriptor.deprecatedTrailingClosureLabels.contains(name(label)) {
            edits.append(Edit(range: range(of: label), replacement: descriptor.trailingClosureLabel))
        }
        if let oldClosure = expectation.closure {
            edits.append(replace(oldClosure, with: actual, in: call))
        }
        return edits
    }

    /// Replaces only the literal, unless the closure is on one line without anything else.
    private func replace(
        _ closure: ClosureExprSyntax,
        with actual: String,
        in call: FunctionCallExprSyntax
    ) -> Edit {
        if let literal = literal(in: closure) {
            if text.position(of: literal).line > text.position(of: closure).line {
                let indentation = text.indentation(at: start(of: literal))
                return Edit(range: range(of: literal), replacement: self.literal(actual, indentation: indentation))
            }
            // NB: Keep comments and 'return'.
            let surroundings = text[start(of: closure) ..< start(of: literal)] + text[end(of: literal) ..< end(of: closure)]
            if surroundings.contains(where: { !$0.isWhitespace && $0 != "{" && $0 != "}" }) {
                let replacement = self.literal(actual, indentation: literalIndentation(in: call))
                return Edit(range: range(of: literal), replacement: replacement)
            }
        }
        return Edit(range: range(of: closure), replacement: self.closure(returning: actual, in: call))
    }

    private func removeArguments(_ removed: [Syntax], from call: FunctionCallExprSyntax) -> [Edit] {
        let arguments = Array(call.arguments)
        return arguments.enumerated().filter { removed.contains(Syntax($0.element)) }.map { index, argument in
            let range = if arguments[..<index].contains(where: { !removed.contains(Syntax($0)) }) {
                end(of: arguments[index - 1].expression) ..< end(of: argument.expression)
            } else {
                start(of: argument) ..< (index + 1 < arguments.count ? start(of: arguments[index + 1]) : end(of: argument))
            }
            return Edit(range: range, replacement: "")
        }
    }

    /// Removes labeled trailing closures.
    private func removeTrailingClosures(_ removed: [Syntax], from call: FunctionCallExprSyntax) -> [Edit] {
        var previousEnd = call.trailingClosure.map(end(of:)) ?? end(of: call)
        var edits: [Edit] = []
        for closure in call.additionalTrailingClosures {
            if removed.contains(Syntax(closure)) {
                edits.append(Edit(range: previousEnd ..< end(of: closure), replacement: ""))
            }
            previousEnd = end(of: closure)
        }
        return edits
    }

    /// Moves all trailing closures into the parentheses, where each one has a label.
    private func moveClosuresIntoParentheses(
        of call: FunctionCallExprSyntax,
        recordedCall: RecordedCall,
        trailingClosureLabel: String,
        removing removed: [Syntax],
        adding newClosures: [NewClosure]
    ) -> [Edit] {
        var arguments: [(node: Syntax?, prefix: String)] = []
        let closures = [(call.trailingClosure.map(Syntax.init), "\(trailingClosureLabel): ")]
            + call.additionalTrailingClosures.map { (Syntax($0), "") }
        for (index, (node, label)) in closures.enumerated() {
            if let node, !removed.contains(node) {
                arguments.append((node, label))
            }
            for closure in newClosures where self.index(for: closure.descriptor, of: recordedCall, in: call) == index {
                arguments.append((nil, closure.labeledSource))
            }
        }

        var needsComma = call.arguments.contains { !removed.contains(Syntax($0)) } && call.arguments.last?.trailingComma == nil
        var position = call.rightParen.map(start(of:)) ?? end(of: call.calledExpression)
        var replacement = call.leftParen == nil ? "(" : ""
        var edits: [Edit] = []
        for (node, prefix) in arguments {
            replacement += (needsComma ? ", " : "") + prefix
            needsComma = true
            if let node {
                edits.append(Edit(range: position ..< start(of: node), replacement: replacement))
                position = end(of: node)
                replacement = ""
            }
        }
        edits.append(Edit(range: position ..< end(of: call), replacement: replacement + ")"))
        return edits
    }

    /// Adds arguments in the order of their closures, and before the arguments that pass on the source
    /// location, which are last by convention.
    private func add(
        _ newArguments: [NewClosure],
        to call: FunctionCallExprSyntax,
        of recordedCall: RecordedCall,
        removing removed: [Syntax]
    ) -> [Edit] {
        let arguments = Array(call.arguments)
        let isKept = arguments.map { !removed.contains(Syntax($0)) }
        guard isKept.contains(true) else {
            let position = arguments.last.map(end(of:)) ?? call.leftParen.map(end(of:)) ?? end(of: call)
            let replacement = newArguments.map(\.labeledSource).joined(separator: ", ")
            return [Edit(range: position ..< position, replacement: replacement)]
        }
        return newArguments.map { argument in
            let laterDescriptors = recordedCall.descriptors(after: argument.descriptor)
            let index = arguments.firstIndex { other in
                let label = other.label.map(name) ?? ""
                return ["fileID", "file", "filePath", "function", "line", "column"].contains(label)
                    || laterDescriptors.contains { $0.contains(label) }
            } ?? arguments.count
            if isKept[..<index].contains(true) {
                let position = end(of: arguments[index - 1].expression)
                return Edit(range: position ..< position, replacement: ", \(argument.labeledSource)")
            }
            let position = start(of: arguments[index])
            return Edit(range: position ..< position, replacement: "\(argument.labeledSource), ")
        }
    }

    /// The index of the labeled trailing closure that a new one comes before.
    private func index(
        for descriptor: InlineSnapshotSyntaxDescriptor,
        of recordedCall: RecordedCall,
        in call: FunctionCallExprSyntax
    ) -> Int {
        let closuresInParentheses = call.arguments.count - firstTrailingClosureOffset(in: call.arguments)
        let laterDescriptors = recordedCall.descriptors(after: descriptor)
        let labels = call.additionalTrailingClosures.map { name($0.label) }
        let laterIndex = labels.firstIndex { label in laterDescriptors.contains { $0.contains(label) } } ?? labels.count
        return max(0, min(descriptor.trailingClosureOffset - closuresInParentheses - 1, laterIndex))
    }

    /// The source of a closure that returns a string, for the line that a call's arguments start in.
    private func closure(returning value: String, in call: FunctionCallExprSyntax) -> String {
        let literalIndentation = literalIndentation(in: call)
        return "{" + text.newline
            + literalIndentation + literal(value, indentation: literalIndentation) + text.newline
            + indentation(of: call) + "}"
    }

    private func indentation(of call: FunctionCallExprSyntax) -> String {
        text.indentation(at: call.calledExpression.endPosition.utf8Offset)
    }

    private func literalIndentation(in call: FunctionCallExprSyntax) -> String {
        indentation(of: call) + text.indentUnit
    }

    /// A multiline string literal with a value. The first line is not indented.
    private func literal(_ value: String, indentation: String) -> String {
        let delimiter = String(repeating: "#", count: delimiterLength(for: value))
        var literal = "\(delimiter)\"\"\"\(text.newline)"
        var isLineStart = true
        for scalar in value.unicodeScalars {
            if isLineStart, scalar != "\n" {
                literal += indentation
            }
            isLineStart = scalar == "\n"
            switch scalar {
                case "\r":
                    literal += "\\\(delimiter)r"
                case "\n":
                    literal += text.newline
                case "\t":
                    literal.unicodeScalars.append(scalar)
                case "\0" ..< " ",
                     "\u{7F}":
                    // NB: The compiler rejects other control characters in source files.
                    literal += "\\\(delimiter)u{\(String(scalar.value, radix: 16, uppercase: true))}"
                default:
                    literal.unicodeScalars.append(scalar)
            }
        }
        return literal + "\(text.newline)\(indentation)\"\"\"\(delimiter)"
    }

    /// The number of `#` that keeps all backslashes and quotes of a value from ending or escaping
    /// something in a literal: more than follow any backslash or any three quotes.
    private func delimiterLength(for value: String) -> Int {
        var length = 0
        var quotes = 0
        var pounds: Int?
        for scalar in value.unicodeScalars {
            quotes = scalar == "\"" ? quotes + 1 : 0
            switch scalar {
                case "\\":
                    pounds = 0
                case "\"":
                    pounds = quotes >= 3 ? 0 : nil
                case "#":
                    pounds = pounds.map { $0 + 1 }
                default:
                    pounds = nil
            }
            if let pounds {
                length = max(length, pounds + 1)
            }
        }
        return length
    }

    private func range(of node: some SyntaxProtocol) -> Range<Int> {
        start(of: node) ..< end(of: node)
    }

    private func start(of node: some SyntaxProtocol) -> Int {
        node.positionAfterSkippingLeadingTrivia.utf8Offset
    }

    private func end(of node: some SyntaxProtocol) -> Int {
        node.endPositionBeforeTrailingTrivia.utf8Offset
    }
}

extension InlineSnapshot {
    var isUnchanged: Bool {
        expected.hasSameText(as: actual)
    }
}

extension [InlineSnapshot] {
    /// Reports the recordings that change something.
    func unplaced(_ reason: UnplacedInlineSnapshot.Reason) -> [UnplacedInlineSnapshot] {
        filter { !$0.isUnchanged }.map { UnplacedInlineSnapshot(recording: $0, reason: reason) }
    }
}

extension String? {
    /// Compares the exact text. `==` ignores how characters are composed.
    func hasSameText(as other: String?) -> Bool {
        map { Array($0.utf8) } == other.map { Array($0.utf8) }
    }
}

private extension TriviaPiece {
    var isComment: Bool {
        switch self {
            case .lineComment,
                 .blockComment,
                 .docLineComment,
                 .docBlockComment: true
            default: false
        }
    }
}
