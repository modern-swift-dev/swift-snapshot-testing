import Foundation
import XCTest

public extension Snapshotting where Value == String, Format == String {
    /// A snapshot strategy for comparing UTF-8 strings by line, treating LF, CRLF, and CR line
    /// endings as equivalent.
    ///
    /// Any other difference fails, even one that is not visible, like a precomposed and a decomposed
    /// `é`.
    static let lines = Snapshotting(pathExtension: "txt", diffing: .lines)
}

public extension Diffing where Value == String {
    /// A line-diffing strategy for UTF-8 text that treats LF, CRLF, and CR line endings as
    /// equivalent.
    static let lines = Diffing.diff(
        toData: { Data($0.utf8) },
        // swiftlint:disable:next optional_data_string_conversion
        fromData: { String(decoding: $0, as: UTF8.self) },
        diffV2: { old, new in
            // NB: Comparing data is much faster than comparing lines.
            guard Data(old.utf8) != Data(new.utf8) else {
                return nil
            }
            let old = old.utf8Lines
            let new = new.utf8Lines
            guard old != new else {
                return nil
            }
            let differences = SnapshotTesting.diff(old, new).map { difference in
                Difference<String>(
                    // swiftlint:disable:next optional_data_string_conversion
                    elements: difference.elements.map { String(decoding: $0, as: UTF8.self) },
                    which: difference.which
                )
            }
            let patch =
                chunk(diff: differences)
                    .flatMap { [$0.patchMark] + $0.lines }
                    .joined(separator: "\n")
            let attachment = DiffAttachment.data(Data(patch.utf8), name: "difference.patch")
            return (patch + hiddenDifferenceNote(for: differences), [attachment])
        }
    )
}

/// Explains a difference between lines that are displayed the same, like a precomposed and a
/// decomposed `é`.
private func hiddenDifferenceNote(for differences: [Difference<String>]) -> String {
    let removed = Set(differences.filter { $0.which == .first }.flatMap(\.elements))
    for line in differences.filter({ $0.which == .second }).flatMap(\.elements) {
        // NB: Strings are equal if they are canonically equivalent.
        guard let index = removed.firstIndex(of: line), !removed[index].utf8.elementsEqual(line.utf8) else {
            continue
        }
        func escaped(_ line: String) -> String {
            line.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
        }
        return """


        Some lines look the same, but consist of different Unicode characters, like:
        \(minus)\(escaped(removed[index]))
        \(plus)\(escaped(line))
        """
    }
    return ""
}

private extension String {
    /// The bytes of every line, split at LF, CRLF and CR.
    ///
    /// Works on bytes because strings compare canonically equivalent characters as equal, and because
    /// a line ending can combine with the character after it.
    var utf8Lines: [[UInt8]] {
        var lines: [[UInt8]] = [[]]
        var previous: UInt8?
        for byte in utf8 {
            switch byte {
                case UInt8(ascii: "\n") where previous == UInt8(ascii: "\r"): break
                case UInt8(ascii: "\n"),
                     UInt8(ascii: "\r"): lines.append([])
                default: lines[lines.count - 1].append(byte)
            }
            previous = byte
        }
        return lines
    }
}
