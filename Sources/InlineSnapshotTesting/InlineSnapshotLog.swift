/// The snapshots that the assertions of one file recorded.
///
/// It keeps what is needed to write one snapshot for each assertion, however often the assertion runs.
@_spi(Internals) public struct InlineSnapshotLog: Sendable {
    struct Assertion {
        /// The first run that changes the snapshot, or the first run if none does.
        fileprivate(set) var recording: InlineSnapshot

        /// A run with another value than `recording`. No value is right for both.
        fileprivate(set) var conflict: InlineSnapshot?
    }

    private struct ID: Hashable {
        let function: String
        let line: UInt
        let column: UInt
        let syntaxDescriptor: InlineSnapshotSyntaxDescriptor
    }

    private(set) var assertions: [Assertion] = []
    private var indices: [ID: Int] = [:]

    public init(_ recordings: [InlineSnapshot] = []) {
        for recording in recordings {
            record(recording)
        }
    }

    /// The runs that decide what is written.
    public var recordings: [InlineSnapshot] {
        assertions.flatMap { [$0.recording, $0.conflict].compactMap(\.self) }
    }

    /// Adds a run of an assertion, and returns an earlier run that has another value.
    @discardableResult mutating func record(_ recording: InlineSnapshot) -> InlineSnapshot? {
        let id = ID(
            function: recording.function,
            line: recording.line,
            column: recording.column,
            syntaxDescriptor: recording.syntaxDescriptor
        )
        guard let index = indices[id] else {
            indices[id] = assertions.count
            assertions.append(Assertion(recording: recording))
            return nil
        }
        let earlier = assertions[index].recording
        let isFirstChange = earlier.isUnchanged && !recording.isUnchanged
        if isFirstChange {
            assertions[index].recording = recording
        }
        if earlier.actual.hasSameText(as: recording.actual) {
            return assertions[index].conflict
        }
        if isFirstChange || assertions[index].conflict == nil {
            assertions[index].conflict = isFirstChange ? earlier : recording
        }
        return earlier
    }

    /// Adds a test to the assertions that ran since the previous test.
    mutating func addRunningTest(_ test: RunningTest) {
        for index in assertions.indices.reversed() {
            guard assertions[index].recording.enclosingTypes == nil else {
                return
            }
            let function = assertions[index].recording.function
            assertions[index].recording.enclosingTypes = test.types(declaring: function)
        }
    }
}
