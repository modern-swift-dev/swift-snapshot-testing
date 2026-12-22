public import Foundation

#if FoundationNetworking && canImport(FoundationNetworking)
    public import FoundationNetworking
#endif

#if !targetEnvironment(macCatalyst) && (os(iOS) || os(tvOS) || os(watchOS))
    @available(iOS 15, macOS 12, tvOS 15, watchOS 8, *) extension AttributedString: CustomDumpRepresentable {
        /// Dumps only the characters, as a string. Attributes are not shown.
        public var customDumpValue: Any {
            NSAttributedString(self).string
        }
    }
#endif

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
        /// The byte count, not the contents, such as `Data(4 bytes)`. The number is formatted for
        /// the current locale.
        public var customDumpDescription: String {
            let formatter = ByteCountFormatter()
            formatter.allowedUnits = .useBytes
            return "Data(\(formatter.string(fromByteCount: .init(self.count))))"
        }
    }
#endif

#if !os(WASI)
    extension Date: CustomDumpStringConvertible {
        /// The date in GMT with milliseconds, such as `Date(1970-01-01T00:00:00.000Z)`. The
        /// formatter does not set a locale, so the current locale's calendar affects the year.
        public var customDumpDescription: String {
            "Date(\(Self.formatter.string(from: self)))"
        }

        private static var formatter: DateFormatter {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX"
            formatter.timeZone = .gmt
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

// NB: `NSException` in unavailable on Linux
#if os(iOS) || os(macOS) || os(tvOS) || os(watchOS)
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

// NB: `NSExpression` in unavailable on Linux
#if os(iOS) || os(macOS) || os(tvOS) || os(watchOS)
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
    /// Dumps the value as a Swift `Range`, such as `1..<3` for location 1 and length 2.
    public var customDumpValue: Any {
        Range(self) as Any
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
        #if os(iOS) || os(macOS) || os(tvOS) || os(watchOS)
            return self as TimeZone
        #else
            // NB: Cannot cast directly to `TimeZone` on Linux
            return TimeZone(identifier: self.name) as Any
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

#if FoundationNetworking && canImport(FoundationNetworking)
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
    /// Dumps the identifier, abbreviation, offset from GMT in seconds, and daylight saving flag.
    /// All but the identifier are computed for the current date, so they can change during the
    /// year.
    public var customDumpMirror: Mirror {
        .init(
            self,
            children: [
                "identifier": self.identifier,
                "abbreviation": self.abbreviation() as Any,
                "secondsFromGMT": self.secondsFromGMT(),
                "isDaylightSavingTime": self.isDaylightSavingTime()
            ],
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

#if FoundationNetworking && canImport(FoundationNetworking)
    extension URLRequest.NetworkServiceType: CustomDumpStringConvertible {
        /// The qualified case name, such as `URLRequest.NetworkServiceType.video`. A case unknown
        /// to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self { #if canImport(FoundationNetworking)
                case .background:
                    return "URLRequest.NetworkServiceType.background"
                case .default:
                    return "URLRequest.NetworkServiceType.default"
                case .networkServiceTypeCallSignaling:
                    return "URLRequest.NetworkServiceType.networkServiceTypeCallSignaling"
                case .video:
                    return "URLRequest.NetworkServiceType.video"
                case .voice:
                    return "URLRequest.NetworkServiceType.voice"
                case .voip:
                    return "URLRequest.NetworkServiceType.voip"
                #else
                case .avStreaming:
                    return "URLRequest.NetworkServiceType.avStreaming"
                case .background:
                    return "URLRequest.NetworkServiceType.background"
                case .callSignaling:
                    return "URLRequest.NetworkServiceType.callSignaling"
                case .default:
                    return "URLRequest.NetworkServiceType.default"
                case .responsiveAV:
                    return "URLRequest.NetworkServiceType.responsiveAV"
                case .responsiveData:
                    return "URLRequest.NetworkServiceType.responsiveData"
                case .video:
                    return "URLRequest.NetworkServiceType.video"
                case .voice:
                    return "URLRequest.NetworkServiceType.voice"
                case .voip:
                    return "URLRequest.NetworkServiceType.voip"
                    @unknown default:
                    return "URLRequest.NetworkServiceType.(@unknown default, rawValue: \(self.rawValue))"
                #endif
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
