#if canImport(Photos)
    public import Photos

    @available(iOS 14, macCatalyst 14, macOS 11, tvOS 14, *) extension PHAccessLevel: CustomDumpStringConvertible {
        /// The qualified case name, such as `PHAccessLevel.readWrite`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .addOnly:
                    "PHAccessLevel.addOnly"
                case .readWrite:
                    "PHAccessLevel.readWrite"
                @unknown default:
                    "PHAccessLevel.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 8, macCatalyst 13, macOS 10.13, tvOS 10, *) extension PHAuthorizationStatus: CustomDumpStringConvertible {
        /// The qualified case name, such as `PHAuthorizationStatus.limited`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .authorized:
                    "PHAuthorizationStatus.authorized"
                case .denied:
                    "PHAuthorizationStatus.denied"
                case .notDetermined:
                    "PHAuthorizationStatus.notDetermined"
                case .restricted:
                    "PHAuthorizationStatus.restricted"
                case .limited:
                    "PHAuthorizationStatus.limited"
                @unknown default:
                    "PHAuthorizationStatus.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

#endif
