public import Foundation

#if FoundationNetworking && canImport(FoundationNetworking)
    public import FoundationNetworking
#endif

extension AttributedString: CustomDumpRepresentable {
    /// Dumps only the characters, as a string. Attributes are not shown.
    public var customDumpValue: Any {
        String(self.characters)
    }
}

extension Calendar: CustomDumpReflectable {
    /// Dumps the identifier, locale, time zone, first weekday, and minimum days in the first week.
    public var customDumpMirror: Mirror {
        .init(
            self,
            children: [
                "identifier": self.identifier,
                "locale": self.locale as Any,
                "timeZone": self.timeZone,
                "firstWeekday": self.firstWeekday,
                "minimumDaysInFirstWeek": self.minimumDaysInFirstWeek
            ],
            displayStyle: .struct
        )
    }
}

#if !os(WASI)
    extension Data: CustomDumpStringConvertible {
        /// The byte count and the bytes, such as `Data(4 bytes, 0xdeadbeef)`. More than 32 bytes are
        /// shown as the first 16 and a checksum of all.
        public var customDumpDescription: String {
            func hex(_ bytes: some Collection<UInt8>) -> String {
                "0x" + bytes.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
            }
            let count = self.count == 1 ? "1 byte" : "\(self.count) bytes"
            switch self.count {
                case 0:
                    return "Data(\(count))"
                case 1 ... 32:
                    return "Data(\(count), \(hex(self)))"
                default:
                    let checksum = withUnsafeBytes { bytes in
                        // The FNV-1a hash is short, and the same on every platform.
                        bytes.reduce(0xCBF2_9CE4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
                    }
                    return "Data(\(count), \(hex(prefix(16)))…, checksum 0x\(String(checksum, radix: 16)))"
            }
        }
    }
#endif

#if !os(WASI)
    extension Date: CustomDumpStringConvertible {
        /// The date in GMT and the Gregorian calendar with milliseconds, such as
        /// `Date(1970-01-01T00:00:00.000Z)`, or with microseconds when it has any.
        public var customDumpDescription: String {
            let interval = self.timeIntervalSinceReferenceDate
            guard interval.isFinite else {
                return "Date(\(interval))"
            }
            var seconds = interval.rounded(.down)
            var microseconds = Int(((interval - seconds) * 1_000_000).rounded())
            if microseconds == 1_000_000 {
                seconds += 1
                microseconds = 0
            }
            let date = Self.formatter.string(from: Date(timeIntervalSinceReferenceDate: seconds))
            let fraction = microseconds.isMultiple(of: 1000)
                ? String(format: "%03d", microseconds / 1000)
                : String(format: "%06d", microseconds)
            return "Date(\(date).\(fraction)Z)"
        }

        private static var formatter: DateFormatter {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .gmt
            formatter.dateFormat = "uuuu-MM-dd'T'HH:mm:ss"
            return formatter
        }
    }
#endif

extension Decimal: CustomDumpStringConvertible {
    /// The number's `description`, without a type name.
    public var customDumpDescription: String {
        self.description
    }
}

extension Locale: CustomDumpStringConvertible {
    /// The identifier, such as `Locale(en_US)`.
    public var customDumpDescription: String {
        "Locale(\(self.identifier))"
    }
}

extension NSAttributedString: CustomDumpRepresentable {
    /// Dumps only the characters, as a string. Attributes are not shown.
    public var customDumpValue: Any {
        self.string
    }
}

extension NSCalendar: CustomDumpRepresentable {
    /// Dumps the value as `Calendar`.
    public var customDumpValue: Any {
        self as Calendar
    }
}

extension NSData: CustomDumpRepresentable {
    /// Dumps the value as `Data`.
    public var customDumpValue: Any {
        self as Data
    }
}

extension NSDate: CustomDumpRepresentable {
    /// Dumps the value as `Date`.
    public var customDumpValue: Any {
        self as Date
    }
}

extension NSError: CustomDumpReflectable {
    /// Dumps the domain, code, and user info. A Swift error bridged to `NSError` is dumped as the
    /// original Swift value.
    public var customDumpMirror: Mirror {
        let swiftError = self as any Error
        guard type(of: swiftError) is NSError.Type else {
            return Mirror(reflecting: swiftError)
        }
        return Mirror(
            self,
            children: [
                "domain": self.domain,
                "code": self.code,
                "userInfo": self.userInfo
            ],
            displayStyle: .class
        )
    }
}

// NB: `NSException` is unavailable on Linux
#if canImport(ObjectiveC)
    extension NSException: CustomDumpReflectable {
        /// Dumps the name, reason, and user info.
        public var customDumpMirror: Mirror {
            .init(
                self,
                children: [
                    "name": self.name,
                    "reason": self.reason as Any,
                    "userInfo": self.userInfo as Any
                ],
                displayStyle: .class
            )
        }
    }
#endif

extension NSExceptionName: CustomDumpStringConvertible {
    /// The raw value of the name.
    public var customDumpDescription: String {
        self.rawValue
    }
}

// NB: `NSExpression` is unavailable on Linux
#if canImport(ObjectiveC)
    extension NSExpression: CustomDumpStringConvertible {
        /// The expression's `debugDescription`.
        public var customDumpDescription: String {
            self.debugDescription
        }
    }
#endif

extension NSIndexPath: CustomDumpRepresentable {
    /// Dumps the value as `IndexPath`.
    public var customDumpValue: Any {
        self as IndexPath
    }
}

extension NSIndexSet: CustomDumpRepresentable {
    /// Dumps the value as `IndexSet`.
    public var customDumpValue: Any {
        self as IndexSet
    }
}

extension NSLocale: CustomDumpRepresentable {
    /// Dumps the value as `Locale`.
    public var customDumpValue: Any {
        self as Locale
    }
}

@available(iOS 10, macOS 10.12, tvOS 10, watchOS 3, *) extension NSMeasurement: CustomDumpRepresentable {
    /// Dumps the value as `Measurement`.
    public var customDumpValue: Any {
        self as Measurement
    }
}

#if !os(WASI)
    extension NSNotification: CustomDumpRepresentable {
        /// Dumps the value as `Notification`.
        public var customDumpValue: Any {
            self as Notification
        }
    }
#endif

extension NSOrderedSet: CustomDumpReflectable {
    /// Dumps the elements in their stored order, like an array.
    public var customDumpMirror: Mirror {
        .init(
            self,
            unlabeledChildren: self.array,
            displayStyle: .collection
        )
    }
}

extension NSPredicate: CustomDumpStringConvertible {
    /// The predicate's `debugDescription`.
    public var customDumpDescription: String {
        self.debugDescription
    }
}

extension NSRange: CustomDumpRepresentable {
    /// Dumps the value as a Swift `Range`, such as `1..<3` for location 1 and length 2. A range that
    /// was not found is dumped as `NSRange(location: NSNotFound, length: 0)`.
    public var customDumpValue: Any {
        struct NotFound: CustomDumpStringConvertible {
            let length: Int

            var customDumpDescription: String {
                "NSRange(location: NSNotFound, length: \(length))"
            }
        }
        return Range(self) ?? NotFound(length: self.length) as Any
    }
}

extension NSString: CustomDumpRepresentable {
    /// Dumps the value as `String`.
    public var customDumpValue: Any {
        self as String
    }
}

extension NSTimeZone: CustomDumpRepresentable {
    /// Dumps the value as `TimeZone`.
    public var customDumpValue: Any {
        #if canImport(ObjectiveC)
            self as TimeZone
        #else
            // NB: Cannot cast directly to `TimeZone` on Linux
            TimeZone(identifier: self.name) as Any
        #endif
    }
}

extension NSURL: CustomDumpRepresentable {
    /// Dumps the value as `URL`.
    public var customDumpValue: Any {
        self as URL
    }
}

extension NSURLComponents: CustomDumpRepresentable {
    /// Dumps the value as `URLComponents`.
    public var customDumpValue: Any {
        self as URLComponents
    }
}

extension NSURLQueryItem: CustomDumpRepresentable {
    /// Dumps the value as `URLQueryItem`.
    public var customDumpValue: Any {
        self as URLQueryItem
    }
}

#if canImport(ObjectiveC) || FoundationNetworking && canImport(FoundationNetworking)
    extension NSURLRequest: CustomDumpRepresentable {
        /// Dumps the value as `URLRequest`.
        public var customDumpValue: Any {
            self as URLRequest
        }
    }
#endif

extension NSUUID: CustomDumpRepresentable {
    /// Dumps the value as `UUID`.
    public var customDumpValue: Any {
        self as UUID
    }
}

extension NSValue: CustomDumpStringConvertible {
    /// The value's `debugDescription`. This also applies to subclasses such as `NSNumber`.
    public var customDumpDescription: String {
        self.debugDescription
    }
}

extension TimeZone: CustomDumpReflectable {
    /// Dumps the identifier. The abbreviation, the offset, and the daylight saving state depend on
    /// the locale and the current date.
    public var customDumpMirror: Mirror {
        .init(
            self,
            children: ["identifier": self.identifier],
            displayStyle: .struct
        )
    }
}

extension URL: CustomDumpStringConvertible {
    /// The absolute string, such as `URL(https://example.com)`.
    public var customDumpDescription: String {
        "URL(\(self.absoluteString))"
    }
}

#if canImport(ObjectiveC)
    extension URLRequest.NetworkServiceType: CustomDumpStringConvertible {
        /// The qualified case name, such as `URLRequest.NetworkServiceType.video`. A case unknown
        /// to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .avStreaming:
                    "URLRequest.NetworkServiceType.avStreaming"
                case .background:
                    "URLRequest.NetworkServiceType.background"
                case .callSignaling:
                    "URLRequest.NetworkServiceType.callSignaling"
                case .default:
                    "URLRequest.NetworkServiceType.default"
                case .responsiveAV:
                    "URLRequest.NetworkServiceType.responsiveAV"
                case .responsiveData:
                    "URLRequest.NetworkServiceType.responsiveData"
                case .video:
                    "URLRequest.NetworkServiceType.video"
                case .voice:
                    "URLRequest.NetworkServiceType.voice"
                case .voip:
                    "URLRequest.NetworkServiceType.voip"
                @unknown default:
                    "URLRequest.NetworkServiceType.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }
#elseif FoundationNetworking && canImport(FoundationNetworking)
    extension URLRequest.NetworkServiceType: CustomDumpStringConvertible {
        /// The qualified case name, such as `URLRequest.NetworkServiceType.video`.
        public var customDumpDescription: String {
            switch self {
                case .background:
                    "URLRequest.NetworkServiceType.background"
                case .default:
                    "URLRequest.NetworkServiceType.default"
                case .networkServiceTypeCallSignaling:
                    "URLRequest.NetworkServiceType.networkServiceTypeCallSignaling"
                case .video:
                    "URLRequest.NetworkServiceType.video"
                case .voice:
                    "URLRequest.NetworkServiceType.voice"
                case .voip:
                    "URLRequest.NetworkServiceType.voip"
            }
        }
    }
#endif

extension UUID: CustomDumpStringConvertible {
    /// The UUID string, such as `UUID(00000000-0000-0000-0000-000000000000)`.
    public var customDumpDescription: String {
        "UUID(\(self.uuidString))"
    }
}
