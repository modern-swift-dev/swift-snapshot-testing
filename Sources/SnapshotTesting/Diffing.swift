import Foundation
import XCTest

/// The ability to compare `Value`s and convert them to and from `Data`.
public struct Diffing<Value>: Sendable {
    /// Converts a value _to_ data.
    public var toData: @MainActor @Sendable (Value) -> Data

    /// Produces a value _from_ data.
    public var fromData: @MainActor @Sendable (Data) -> Value {
        didSet {
            fromDataOptional = fromData
        }
    }

    var fromDataOptional: @MainActor @Sendable (Data) -> Value?

    /// Compares two values. If the values do not match, returns a failure message and artifacts
    /// describing the failure.
    @available(*, deprecated, message: "Use 'diffV2'") public var diff:
        @MainActor @Sendable (Value, Value) -> (String, [XCTAttachment])? {
        @storageRestrictions(initializes: diffV2) init(diff) {
            self.diffV2 = {
                guard let (message, attachments) = diff($0, $1) else {
                    return nil
                }
                return (message, attachments.map(DiffAttachment.init))
            }
        }
        get {
            {
                guard let (message, attachments) = diffV2($0, $1) else {
                    return nil
                }
                return (message, attachments.map(\.xcTestAttachment))
            }
        }
        set {
            diffV2 = {
                guard let (message, attachments) = newValue($0, $1) else {
                    return nil
                }
                return (message, attachments.map(DiffAttachment.init))
            }
        }
    }

    /// Compares two values. If the values do not match, returns a failure message and artifacts
    /// describing the failure.
    public var diffV2: @MainActor @Sendable (Value, Value) -> (String, [DiffAttachment])?

    /// Creates a new `Diffing` on `Value`.
    ///
    /// - Parameters:
    ///   - toData: A function used to convert a value _to_ data.
    ///   - fromData: A function used to produce a value _from_ data.
    ///   - diff: A function used to compare two values. If the values do not match, returns a failure
    @available(*, deprecated, message: "Use 'Diffing.diff'") public init(
        toData: @escaping @MainActor @Sendable (_ value: Value) -> Data,
        fromData: @escaping @MainActor @Sendable (_ data: Data) -> Value,
        diff: @escaping @MainActor @Sendable (
            _ lhs: Value, _ rhs: Value
        ) -> (String, [XCTAttachment])?
    ) {
        self.toData = toData
        self.fromData = fromData
        fromDataOptional = fromData
        self.diff = diff
    }

    init(
        toData: @escaping @MainActor @Sendable (Value) -> Data,
        fromDataOptional: @escaping @MainActor @Sendable (Data) -> Value?,
        diffV2: @escaping @MainActor @Sendable (Value, Value) -> (String, [DiffAttachment])?
    ) {
        self.toData = toData
        self.fromData = {
            guard let value = fromDataOptional($0) else {
                preconditionFailure("Could not decode value from data.")
            }
            return value
        }
        self.fromDataOptional = fromDataOptional
        self.diffV2 = diffV2
    }

    /// Creates a diffing strategy whose comparison returns ``DiffAttachment`` values.
    ///
    /// - Parameters:
    ///   - toData: Converts a value to the data written to a reference file.
    ///   - fromData: Reads a value back from the data of a reference file.
    ///   - diffV2: Compares the reference value with the new value. Returns `nil` if they match, or
    ///     a failure message and files to attach to the test results.
    /// - Returns: The diffing strategy.
    public static func diff(
        toData: @escaping @MainActor @Sendable (_ value: Value) -> Data,
        fromData: @escaping @MainActor @Sendable (_ data: Data) -> Value,
        diffV2: @escaping @MainActor @Sendable (
            _ lhs: Value, _ rhs: Value
        ) -> (String, [DiffAttachment])?
    ) -> Self {
        Diffing(toData: toData, fromDataOptional: fromData, diffV2: diffV2)
    }
}

/// A file to attach to the test results when a comparison fails.
public enum DiffAttachment {
    /// An XCTest attachment. It is ignored in Swift Testing tests.
    @available(*, deprecated)
    case xcTest(XCTAttachment)
    /// The contents of a file and its name.
    ///
    /// Swift Testing records it as an attachment. XCTest attaches it only when the tests are run by
    /// Xcode, taking the content type from the name's extension.
    case data(Data, name: String)
}

/// The contents and name of a ``DiffAttachment/data(_:name:)``.
final class AttachedFile: Sendable {
    let data: Data
    let name: String

    init(data: Data, name: String) {
        self.data = data
        self.name = name
    }
}

extension DiffAttachment {
    /// Restores an attachment that went through the deprecated API, which knows only XCTest's type.
    init(_ attachment: XCTAttachment) {
        self = attachment.file.map { .data($0.data, name: $0.name) } ?? .xcTest(attachment)
    }

    var xcTestAttachment: XCTAttachment {
        switch self {
            case let .xcTest(attachment):
                attachment
            case let .data(data, name):
                XCTAttachment(file: AttachedFile(data: data, name: name))
        }
    }
}

#if !os(Linux) && !os(Android) && !os(Windows)
    // NB: Only the address is used, as the key of an associated object.
    private nonisolated(unsafe) var fileKey: UInt8 = 0

    private extension XCTAttachment {
        /// The file that the attachment was made from, if it comes from a ``DiffAttachment``.
        var file: AttachedFile? {
            objc_getAssociatedObject(self, &fileKey) as? AttachedFile
        }

        convenience init(file: AttachedFile) {
            self.init(
                uniformTypeIdentifier: SnapshotTesting.uniformTypeIdentifier(fromExtension: (file.name as NSString).pathExtension),
                name: file.name,
                payload: file.data
            )
            objc_setAssociatedObject(self, &fileKey, file, .OBJC_ASSOCIATION_RETAIN)
        }
    }
#endif
