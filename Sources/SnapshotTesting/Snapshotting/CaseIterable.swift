import Foundation

public extension Snapshotting where Value: CaseIterable, Format == String {
    /// A strategy for snapshotting the output for every input of a function. The format of the
    /// snapshot is a comma-separated value (CSV) file that shows the mapping of inputs to outputs.
    /// Every value is quoted, and a quote inside a value is doubled.
    ///
    /// - Parameter witness: A snapshotting value on the output of the function to be snapshot.
    /// - Returns: A snapshot strategy on functions `(Value) -> A` that feeds every possible input
    ///   into the function and records the output into a CSV file.
    ///
    /// ```swift
    /// enum Direction: String, CaseIterable {
    ///   case up, down, left, right
    ///   var rotatedLeft: Direction {
    ///     switch self {
    ///     case .up:    return .left
    ///     case .down:  return .right
    ///     case .left:  return .down
    ///     case .right: return .up
    ///     }
    ///   }
    /// }
    ///
    /// assertSnapshot(
    ///   of: { $0.rotatedLeft },
    ///   as: Snapshotting<Direction, String>.func(into: .description)
    /// )
    /// ```
    ///
    /// Records:
    ///
    /// ```csv
    /// "up","left"
    /// "down","right"
    /// "left","down"
    /// "right","up"
    /// ```
    static func `func`<A>(into witness: Snapshotting<A, Format>) -> Snapshotting<
        (Value) -> A, Format
    > {
        var snapshotting = Snapshotting<String, String>.lines.asyncPullback { (f: (Value) -> A) in
            Value.allCases.map { input in
                witness.snapshot(f(input))
                    .map { (input, $0) }
            }
            .sequence()
            .map { rows in
                rows.map { "\(csvField("\($0)")),\(csvField($1))" }
                    .joined(separator: "\n")
            }
        }

        snapshotting.pathExtension = "csv"

        return snapshotting
    }
}

/// Quotes a value as defined by RFC 4180.
private func csvField(_ value: String) -> String {
    // NB: A literal search also finds a quote that a combining character follows.
    "\"\(value.replacingOccurrences(of: "\"", with: "\"\"", options: .literal))\""
}
