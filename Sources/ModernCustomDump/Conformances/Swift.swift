import Foundation

extension Character: CustomDumpRepresentable {
    /// Dumps the character as a one-character string.
    public var customDumpValue: Any {
        String(self)
    }
}

extension Duration: CustomDumpStringConvertible {
    /// The duration in spelled-out English units, such as `1 hour, 1 minute, 1 second, 500
    /// milliseconds`.
    public var customDumpDescription: String {
        self.formatted(
            .units(
                allowed: [.days, .hours, .minutes, .seconds, .milliseconds, .microseconds, .nanoseconds],
                width: .wide
            )
            .locale(Locale(identifier: "en_US"))
        )
    }
}

extension ObjectIdentifier: CustomDumpStringConvertible {
    /// The identifier's `debugDescription` with the address's leading zeros removed.
    public var customDumpDescription: String {
        self.debugDescription
            .replacingOccurrences(of: "0x0*", with: "0x", options: .regularExpression)
    }
}

extension StaticString: CustomDumpRepresentable {
    /// Dumps the value as a string.
    public var customDumpValue: Any {
        "\(self)"
    }
}

extension UnicodeScalar: CustomDumpRepresentable {
    /// Dumps the scalar as a string.
    public var customDumpValue: Any {
        String(self)
    }
}

extension AnyHashable: CustomDumpRepresentable {
    /// Dumps the wrapped `base` value.
    public var customDumpValue: Any {
        base
    }
}
