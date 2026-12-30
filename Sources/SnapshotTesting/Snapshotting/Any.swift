import Foundation

public extension Snapshotting where Format == String {
    /// A snapshot strategy that captures a value's textual description from `String`'s
    /// `init(describing:)` initializer.
    ///
    /// ``` swift
    /// assertSnapshot(of: user, as: .description)
    /// ```
    ///
    /// Records:
    ///
    /// ```
    /// User(bio: "Blobbed around the world.", id: 1, name: "Blobby")
    /// ```
    ///
    /// > Important: The order of sets and dictionaries, and the addresses in the default description of
    /// > `NSObject` subclasses, change from run to run. See
    /// > <doc:Snapshotting#Values-without-an-order>.
    static var description: Snapshotting {
        SimplySnapshotting.lines.pullback(String.init(describing:))
    }
}

@available(macOS 10.13, watchOS 4.0, tvOS 11.0, *) public extension Snapshotting where Format == String {
    /// A snapshot strategy for comparing any structure based on their JSON representation.
    ///
    /// Keys are sorted. Arrays keep their order, so sort an array that you create from a set.
    static var json: Snapshotting {
        let options: JSONSerialization.WritingOptions = [
            .prettyPrinted,
            .sortedKeys
        ]

        var snapshotting = SimplySnapshotting.lines.throwingPullback { (data: Value) in
            // NB: `data(withJSONObject:)` raises an Objective-C exception for invalid objects.
            guard JSONSerialization.isValidJSONObject(data) else {
                throw SnapshotError("Could not serialize value of type '\(Value.self)' as JSON.")
            }
            let json = try JSONSerialization.data(withJSONObject: data, options: options)
            guard let string = String(bytes: json, encoding: .utf8) else {
                throw SnapshotError("Expected JSONSerialization to produce UTF-8.")
            }
            return string
        }
        snapshotting.pathExtension = "json"
        return snapshotting
    }
}

/// Removes the addresses of objects from the description of a view or view controller.
func purgePointers(_ string: String) -> String {
    // NB: Only match an address after the name of a class, like `<UIView: 0x…`, `<UIView 0x…`, or
    //     `[ AF ] h=--- v=--- NSView 0x…` at the start of a line. Other text can be part of a label.
    //     Objects are never in the first 4 GB of memory, so their addresses have 9 digits or more.
    string.replacingOccurrences(
        of: #"(?m)(<[\w.$]+|^ *\[[^\]\n]*\] h=\S+ v=\S+ [\w.$]+)(?::\s*|\s+)0x[\da-f]{9,16}\b"#,
        with: "$1",
        options: .regularExpression
    )
}
