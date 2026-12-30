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

        /// The test ran without an expectation, but the call has a closure where it belongs.
        case anotherClosure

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
                The call has another closure where the snapshot belongs. If the helper takes a closure before the \
                snapshot, set the 'trailingClosureOffset' of its syntax descriptor.
                """

            case .conflictingValues:
                "The assertion ran more than once with different values. Use a separate assertion for each value."

            case let .fileError(error):
                error
        }
    }
}

/// Writes recordings into source text, without file access.
///
/// A recording is only written to the call that made it, and only if the call still has the expectation
/// the test ran with. If the source changed after the test was built, the recorded line is not used.
/// Instead, the function's assertions are matched in order, and a recording that fits more than one of
/// them, or only calls that may not be assertions, is not written.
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
private func withLargeStack<Value: Sendable>(_ work: @escaping @Sendable () -> Value) -> Value {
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
}

private enum ExpectationState {
    case asRecorded
    case alreadyWritten
    case changed
    case anotherClosure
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

private struct InlineSnapshotRewriter {
    private let text: SourceText
    private var sites: [CallSite] = []
    private var functions: Set<Declaration> = []

    /// The names of the library's assertions, and of the helpers in this file that call them.
    private var assertionNames: Set = ["assertInlineSnapshot", "assertInlineSnapshotAsync"]

    init(source: String) {
        self.text = SourceText(source)

        // NB: Older parser versions don't know raw identifiers, so parse a plain name of the same length.
        let plainSource = source.replacing(/\b((?:func|struct|class|enum|actor|extension)[ \t]+`)([^`\n]+)`/) {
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
                        switch state(of: recording, in: call, sourceChangedSinceBuild: sourceChangedSinceBuild) {
                            case .asRecorded:
                                writable.append(recording)
                            case .alreadyWritten:
                                continue
                            case .changed:
                                unplaced.append(UnplacedInlineSnapshot(recording: recording, reason: .expectationChanged))
                            case .anotherClosure:
                                unplaced.append(UnplacedInlineSnapshot(recording: recording, reason: .anotherClosure))
                        }
                    }
                    let newEdits = self.edits(for: writable, in: call)
                    if edits.contains(where: { edit in newEdits.contains { $0.overlaps(edit) } }) {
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

    private func applying(_ edits: [Edit]) -> String {
        var output = ""
        var end = 0
        let ordered = edits.enumerated().sorted {
            ($0.element.range.lowerBound, $0.offset) < ($1.element.range.lowerBound, $1.offset)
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
                state(of: $0, in: call, sourceChangedSinceBuild: sourceChangedSinceBuild) != .changed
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
        return recordedCall.recordings.contains { recording in
            guard let value = expectation(for: recording.syntaxDescriptor, in: call)?.closure.flatMap(literalValue) else {
                return false
            }
            return Optional(value).hasSameText(as: recording.expected) || Optional(value).hasSameText(as: recording.actual)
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
        in call: FunctionCallExprSyntax,
        sourceChangedSinceBuild: Bool
    ) -> ExpectationState {
        let expectation = expectation(for: recording.syntaxDescriptor, in: call)
        if !sourceChangedSinceBuild, recording.expected == nil, expectation != nil {
            return .anotherClosure
        }
        let value: String?
        if let expectation {
            guard let text = expectation.closure.flatMap(literalValue(of:)) else {
                // NB: The value is only known when the test runs.
                return sourceChangedSinceBuild ? .changed : .asRecorded
            }
            value = text
        } else {
            value = nil
        }
        if value.hasSameText(as: recording.expected) {
            return .asRecorded
        }
        return value.hasSameText(as: recording.actual) ? .alreadyWritten : .changed
    }

    /// The value of a closure that only contains a string literal without interpolation.
    func literalValue(of closure: ClosureExprSyntax) -> String? {
        literal(in: closure).flatMap {
            // NB: The compiler reads any line ending as a line feed, but older parser versions don't.
            var parser = Parser(text[range(of: $0)].replacingOccurrences(of: "\r\n", with: "\n"))
            return ExprSyntax.parse(from: &parser).as(StringLiteralExprSyntax.self)?.representedLiteralValue
        }
    }

    func literal(in closure: ClosureExprSyntax) -> StringLiteralExprSyntax? {
        guard closure.signature == nil, closure.statements.count == 1 else {
            return nil
        }
        return closure.statements.first?.item.as(StringLiteralExprSyntax.self)
    }

    func expectation(
        for descriptor: InlineSnapshotSyntaxDescriptor,
        in call: FunctionCallExprSyntax
    ) -> Expectation? {
        let arguments = Array(call.arguments)
        let offset = firstTrailingClosureOffset(in: call.arguments) + descriptor.trailingClosureOffset
        if arguments.indices.contains(offset) {
            return .argument(arguments[offset])
        }
        if offset == arguments.count {
            return call.trailingClosure.map(Expectation.trailingClosure)
        }
        return call.additionalTrailingClosures
            .first { descriptor.contains($0.label.text) }
            .map(Expectation.additionalTrailingClosure)
    }

    /// The edits that write the recordings of one call, in the order of their closures.
    func edits(for recordings: [InlineSnapshot], in call: FunctionCallExprSyntax) -> [Edit] {
        var hasTrailingClosure = call.trailingClosure != nil
        return recordings.flatMap { recording -> [Edit] in
            switch (expectation(for: recording.syntaxDescriptor, in: call), recording.actual) {
                case let (expectation?, actual?):
                    return replace(expectation, with: actual, label: recording.syntaxDescriptor.trailingClosureLabel, in: call)
                case let (expectation?, nil):
                    return [remove(expectation, from: call)]
                case let (nil, actual?):
                    defer { hasTrailingClosure = true }
                    return [insert(actual, for: recording.syntaxDescriptor, in: call, hasTrailingClosure: hasTrailingClosure)]
                case (nil, nil):
                    return []
            }
        }
    }

    private func replace(
        _ expectation: Expectation,
        with actual: String,
        label: String,
        in call: FunctionCallExprSyntax
    ) -> [Edit] {
        guard let closure = expectation.closure else {
            return []
        }
        var edits: [Edit] = []
        let oldLabel: TokenSyntax? = switch expectation {
            case let .argument(argument): argument.label
            case .trailingClosure: nil
            case let .additionalTrailingClosure(element): element.label
        }
        if let oldLabel, oldLabel.text != label {
            edits.append(Edit(range: range(of: oldLabel), replacement: label))
        }
        edits.append(Edit(range: range(of: closure), replacement: self.closure(returning: actual, in: call)))
        return edits
    }

    private func insert(
        _ actual: String,
        for descriptor: InlineSnapshotSyntaxDescriptor,
        in call: FunctionCallExprSyntax,
        hasTrailingClosure: Bool
    ) -> Edit {
        let closure = closure(returning: actual, in: call)
        guard hasTrailingClosure else {
            let end = end(of: call)
            if call.arguments.isEmpty {
                return Edit(range: self.end(of: call.calledExpression) ..< end, replacement: " \(closure)")
            }
            return Edit(range: end ..< end, replacement: " \(closure)")
        }
        let firstOffset = firstTrailingClosureOffset(in: call.arguments) - call.arguments.count
        let index = firstOffset + descriptor.trailingClosureOffset - 1
        let previous = call.additionalTrailingClosures.prefix(max(0, index)).last.map(Syntax.init)
            ?? call.trailingClosure.map(Syntax.init)
            ?? Syntax(call)
        let position = end(of: previous)
        return Edit(range: position ..< position, replacement: " \(descriptor.trailingClosureLabel): \(closure)")
    }

    private func remove(_ expectation: Expectation, from call: FunctionCallExprSyntax) -> Edit {
        switch expectation {
            case let .argument(argument):
                let arguments = Array(call.arguments)
                let index = arguments.firstIndex(of: argument) ?? 0
                if index > 0 {
                    return Edit(range: end(of: arguments[index - 1].expression) ..< end(of: argument.expression), replacement: "")
                }
                let next = arguments.count > 1 ? start(of: arguments[1]) : end(of: argument)
                return Edit(range: start(of: argument) ..< next, replacement: "")

            case let .trailingClosure(closure):
                if let next = call.additionalTrailingClosures.first {
                    return Edit(range: start(of: closure) ..< start(of: next.closure), replacement: "")
                }
                if let rightParen = call.rightParen {
                    return Edit(range: end(of: rightParen) ..< end(of: closure), replacement: "")
                }
                return Edit(range: end(of: call.calledExpression) ..< end(of: closure), replacement: "()")

            case let .additionalTrailingClosure(element):
                let previous = call.additionalTrailingClosures.prefix { $0 != element }.last.map(Syntax.init)
                    ?? call.trailingClosure.map(Syntax.init)
                    ?? Syntax(call)
                return Edit(range: end(of: previous) ..< end(of: element), replacement: "")
        }
    }

    /// The source of a closure that returns a string, for the line that a call's arguments start in.
    private func closure(returning value: String, in call: FunctionCallExprSyntax) -> String {
        let indentation = text.indentation(at: call.calledExpression.endPosition.utf8Offset)
        let literalIndentation = indentation + text.indentUnit
        return """
        {
        \(literalIndentation)\(literal(value, indentation: literalIndentation))
        \(indentation)}
        """
    }

    /// A multiline string literal with a value. The first line is not indented.
    private func literal(_ value: String, indentation: String) -> String {
        let delimiter = String(repeating: "#", count: delimiterLength(for: value))
        var literal = "\(delimiter)\"\"\"\n"
        var isLineStart = true
        for scalar in value.unicodeScalars {
            if isLineStart, scalar != "\n" {
                literal += indentation
            }
            isLineStart = scalar == "\n"
            switch scalar {
                case "\r":
                    literal += "\\\(delimiter)r"
                case "\n",
                     "\t":
                    literal.unicodeScalars.append(scalar)
                case "\0" ..< " ",
                     "\u{7F}":
                    // NB: The compiler rejects other control characters in source files.
                    literal += "\\\(delimiter)u{\(String(scalar.value, radix: 16, uppercase: true))}"
                default:
                    literal.unicodeScalars.append(scalar)
            }
        }
        return literal + "\n\(indentation)\"\"\"\(delimiter)"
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
