import Foundation

extension Character: CustomDumpRepresentable {
    /// Dumps the character as a one-character string.
    public var customDumpValue: Any {
        String(self)
    }
}

#if os(iOS) || os(macOS) || os(tvOS) || os(watchOS)
    @available(macOS 13, iOS 16, watchOS 9, tvOS 16, *) extension Duration: CustomDumpStringConvertible {
        /// The duration in spelled-out units for the current locale, such as `1 hour, 1 minute, 1
        /// second, 500 milliseconds`.
        public var customDumpDescription: String {
            self.formatted(
                .units(
                    allowed: [.days, .hours, .minutes, .seconds, .milliseconds, .microseconds, .nanoseconds],
                    width: .wide
                )
            )
        }
    }
#endif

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
