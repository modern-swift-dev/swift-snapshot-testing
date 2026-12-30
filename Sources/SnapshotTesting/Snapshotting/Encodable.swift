import Foundation

/// Foundation's `PropertyListEncoder`, the encoder type that the `plist` strategy accepts.
public typealias PropertyListEncoder = Foundation.PropertyListEncoder
/// Foundation's `PropertyListDecoder`.
public typealias PropertyListDecoder = Foundation.PropertyListDecoder

@MainActor public extension Snapshotting where Value: Encodable, Format == String {
    /// A snapshot strategy for comparing encodable structures based on their JSON representation.
    ///
    /// ```swift
    /// assertSnapshot(of: user, as: .json)
    /// ```
    ///
    /// Records:
    ///
    /// ```json
    /// {
    ///   "bio" : "Blobbed around the world.",
    ///   "id" : 1,
    ///   "name" : "Blobby"
    /// }
    /// ```
    ///
    /// > Important: Some sets and dictionaries have a random order. See <doc:Snapshotting#Values-without-an-order>.
    @available(iOS 11.0, macOS 10.13, tvOS 11.0, watchOS 4.0, *) static var json: Snapshotting {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return .json(encoder)
    }

    /// A snapshot strategy for comparing encodable structures based on their JSON representation.
    ///
    /// > Important: Without `.sortedKeys`, all keys change their order at random. See
    /// > <doc:Snapshotting#Values-without-an-order>.
    ///
    /// - Parameter encoder: A JSON encoder.
    static func json(_ encoder: JSONEncoder) -> Snapshotting {
        var snapshotting = SimplySnapshotting.lines.throwingPullback { (encodable: Value) in
            do {
                let data = try encoder.encode(encodable)
                guard let string = String(bytes: data, encoding: .utf8) else {
                    throw SnapshotError("JSONEncoder must produce UTF-8 data")
                }
                return string
            } catch {
                throw SnapshotError("Failed to encode JSON: \(error)")
            }
        }
        snapshotting.pathExtension = "json"
        return snapshotting
    }

    /// A snapshot strategy for comparing encodable structures based on their property list
    /// representation.
    ///
    /// ```swift
    /// assertSnapshot(of: user, as: .plist)
    /// ```
    ///
    /// Records:
    ///
    /// ```xml
    /// <?xml version="1.0" encoding="UTF-8"?>
    /// <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
    ///  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    /// <plist version="1.0">
    /// <dict>
    ///   <key>bio</key>
    ///   <string>Blobbed around the world.</string>
    ///   <key>id</key>
    ///   <integer>1</integer>
    ///   <key>name</key>
    ///   <string>Blobby</string>
    /// </dict>
    /// </plist>
    /// ```
    ///
    /// > Important: Some sets and dictionaries have a random order. See <doc:Snapshotting#Values-without-an-order>.
    static var plist: Snapshotting {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        return .plist(encoder)
    }

    /// A snapshot strategy for comparing encodable structures based on their property list
    /// representation.
    ///
    /// > Important: Some sets and dictionaries have a random order. See <doc:Snapshotting#Values-without-an-order>.
    ///
    /// - Parameter encoder: A property list encoder. Its `outputFormat` must be `.xml`, which is not the
    ///   default.
    static func plist(_ encoder: PropertyListEncoder) -> Snapshotting {
        var snapshotting = SimplySnapshotting.lines.throwingPullback { (encodable: Value) in
            do {
                let data = try encoder.encode(encodable)
                guard let string = String(bytes: data, encoding: .utf8) else {
                    throw SnapshotError(
                        "The encoder must produce text. Set the 'outputFormat' of the PropertyListEncoder to '.xml'."
                    )
                }
                return string
            } catch {
                throw SnapshotError("Failed to encode property list: \(error)")
            }
        }
        snapshotting.pathExtension = "plist"
        return snapshotting
    }
}
