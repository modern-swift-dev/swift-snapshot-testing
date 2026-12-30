#if canImport(UserNotifications)
    public import UserNotifications

    #if !os(macOS) && !os(tvOS)
        private let legacyAnnouncement = UNAuthorizationOptions(rawValue: 1 << 7)
    #endif
    private let legacyTimeSensitive = UNAuthorizationOptions(rawValue: 1 << 8)
    private let legacyAlert = UNNotificationPresentationOptions(rawValue: 1 << 2)

    @available(iOS 10, macOS 10.14, *)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable) extension UNAlertStyle: CustomDumpStringConvertible {
        /// The qualified case name, such as `UNAlertStyle.banner`. A case unknown to the library is
        /// shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .alert:
                    "UNAlertStyle.alert"
                case .banner:
                    "UNAlertStyle.banner"
                case .none:
                    "UNAlertStyle.none"
                @unknown default:
                    "UNAlertStyle.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 10, macOS 10.14, tvOS 10, watchOS 3, *) extension UNAuthorizationOptions: CustomDumpReflectable {
        /// Dumps the set as the names of the options it contains. Bits without a name are combined
        /// into one `UNAuthorizationOptions(rawValue:)` element.
        public var customDumpMirror: Mirror {
            struct Option: CustomDumpStringConvertible {
                var rawValue: UNAuthorizationOptions

                var customDumpDescription: String {
                    // Conditional cases make SwiftFormat and SwiftLint disagree about indentation.
                    // swiftlint:disable switch_case_alignment
                    switch self.rawValue {
                        case .alert:
                            "UNAuthorizationOptions.alert"
                        #if !os(macOS) && !os(tvOS)
                            case legacyAnnouncement:
                                "UNAuthorizationOptions.announcement"
                        #endif
                    case .badge:
                            "UNAuthorizationOptions.badge"
                    case .carPlay:
                            "UNAuthorizationOptions.carPlay"
                    case .criticalAlert:
                            "UNAuthorizationOptions.criticalAlert"
                    case .providesAppNotificationSettings:
                            "UNAuthorizationOptions.providesAppNotificationSettings"
                    case .provisional:
                            "UNAuthorizationOptions.provisional"
                    case .sound:
                            "UNAuthorizationOptions.sound"
                    case legacyTimeSensitive:
                            "UNAuthorizationOptions.timeSensitive"
                    default:
                            "UNAuthorizationOptions(rawValue: \(self.rawValue.rawValue))"
                    }
                    // swiftlint:enable switch_case_alignment
                }
            }

            var options = self
            var children: [Option] = []
            var allCases: [UNAuthorizationOptions] = [
                .alert
            ]
            #if !os(macOS) && !os(tvOS)
                allCases.append(legacyAnnouncement)
            #endif
            allCases.append(contentsOf: [
                .badge,
                .carPlay,
                .criticalAlert,
                .providesAppNotificationSettings,
                .provisional,
                .sound,
                legacyTimeSensitive
            ])
            for option in allCases where options.contains(option) {
                children.append(.init(rawValue: option))
                options.subtract(option)
            }
            if !options.isEmpty {
                children.append(.init(rawValue: options))
            }

            return .init(
                self,
                unlabeledChildren: children,
                displayStyle: .set
            )
        }
    }

    @available(iOS 10, macOS 10.14, tvOS 10, watchOS 3, *) extension UNAuthorizationStatus: CustomDumpStringConvertible {
        /// The qualified case name, such as `UNAuthorizationStatus.provisional`. A case unknown to
        /// the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .authorized:
                    "UNAuthorizationStatus.authorized"
                case .denied:
                    "UNAuthorizationStatus.denied"
                case .ephemeral:
                    "UNAuthorizationStatus.ephemeral"
                case .notDetermined:
                    "UNAuthorizationStatus.notDetermined"
                case .provisional:
                    "UNAuthorizationStatus.provisional"
                @unknown default:
                    "UNAuthorizationStatus.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 15, macOS 12, tvOS 15, watchOS 8, *) extension UNNotificationInterruptionLevel: CustomDumpStringConvertible {
        /// The qualified case name, such as `UNNotificationInterruptionLevel.passive`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .active:
                    "UNNotificationInterruptionLevel.active"
                case .critical:
                    "UNNotificationInterruptionLevel.critical"
                case .passive:
                    "UNNotificationInterruptionLevel.passive"
                case .timeSensitive:
                    "UNNotificationInterruptionLevel.timeSensitive"
                @unknown default:
                    "UNNotificationInterruptionLevel.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 10, macOS 10.14, tvOS 10, watchOS 3, *) extension UNNotificationPresentationOptions: CustomDumpReflectable {
        /// Dumps the set as the names of the options it contains, including the deprecated `alert`.
        /// Bits without a name are combined into one `UNNotificationPresentationOptions(rawValue:)`
        /// element.
        public var customDumpMirror: Mirror {
            struct Option: CustomDumpStringConvertible {
                var rawValue: UNNotificationPresentationOptions
                var customDumpDescription: String {
                    if self.rawValue == legacyAlert {
                        return "UNNotificationPresentationOptions.alert"
                    }
                    if self.rawValue == .badge {
                        return "UNNotificationPresentationOptions.badge"
                    }
                    if self.rawValue == .banner {
                        return "UNNotificationPresentationOptions.banner"
                    }
                    if self.rawValue == .list {
                        return "UNNotificationPresentationOptions.list"
                    }
                    if self.rawValue == .sound {
                        return "UNNotificationPresentationOptions.sound"
                    }
                    return "UNNotificationPresentationOptions(rawValue: \(self.rawValue.rawValue))"
                }
            }

            var options = self
            var children: [Option] = []
            var allCases: [UNNotificationPresentationOptions] = [legacyAlert, .badge, .banner, .list]
            allCases.append(.sound)
            for option in allCases where options.contains(option) {
                children.append(.init(rawValue: option))
                options.subtract(option)
            }
            if !options.isEmpty {
                children.append(.init(rawValue: options))
            }

            return .init(
                self,
                unlabeledChildren: children,
                displayStyle: .set
            )
        }
    }

    @available(iOS 10, macOS 10.14, tvOS 10, watchOS 3, *) extension UNNotificationSetting: CustomDumpStringConvertible {
        /// The qualified case name, such as `UNNotificationSetting.enabled`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .disabled:
                    "UNNotificationSetting.disabled"
                case .enabled:
                    "UNNotificationSetting.enabled"
                case .notSupported:
                    "UNNotificationSetting.notSupported"
                @unknown default:
                    "UNNotificationSetting.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 11, macOS 10.14, *)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable) extension UNShowPreviewsSetting: CustomDumpStringConvertible {
        /// The qualified case name, such as `UNShowPreviewsSetting.whenAuthenticated`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .always:
                    "UNShowPreviewsSetting.always"
                case .never:
                    "UNShowPreviewsSetting.never"
                case .whenAuthenticated:
                    "UNShowPreviewsSetting.whenAuthenticated"
                @unknown default:
                    "UNShowPreviewsSetting.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }
#endif
