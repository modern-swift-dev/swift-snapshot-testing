#if canImport(UserNotificationsUI)
    public import UserNotificationsUI

    @available(iOS 10, macCatalyst 14, macOS 11, *)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable) extension UNNotificationContentExtensionMediaPlayPauseButtonType: CustomDumpStringConvertible {
        /// The qualified case name, such as
        /// `UNNotificationContentExtensionMediaPlayPauseButtonType.overlay`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .default:
                    "UNNotificationContentExtensionMediaPlayPauseButtonType.default"
                case .none:
                    "UNNotificationContentExtensionMediaPlayPauseButtonType.none"
                case .overlay:
                    "UNNotificationContentExtensionMediaPlayPauseButtonType.overlay"
                @unknown default:
                    "UNNotificationContentExtensionMediaPlayPauseButtonType.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 10, macCatalyst 14, macOS 11, *)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable) extension UNNotificationContentExtensionResponseOption: CustomDumpStringConvertible {
        /// The qualified case name, such as `UNNotificationContentExtensionResponseOption.dismiss`.
        /// A case unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .dismiss:
                    "UNNotificationContentExtensionResponseOption.dismiss"
                case .dismissAndForwardAction:
                    "UNNotificationContentExtensionResponseOption.dismissAndForwardAction"
                case .doNotDismiss:
                    "UNNotificationContentExtensionResponseOption.doNotDismiss"
                @unknown default:
                    "UNNotificationContentExtensionResponseOption.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }
#endif
