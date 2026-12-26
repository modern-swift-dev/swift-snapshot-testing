#if canImport(CoreMotion)
    public import CoreMotion

    @available(iOS 11, watchOS 4, *) extension CMAuthorizationStatus: CustomDumpStringConvertible {
        /// The qualified case name, such as `CMAuthorizationStatus.authorized`. A case unknown to
        /// the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .authorized:
                    "CMAuthorizationStatus.authorized"
                case .denied:
                    "CMAuthorizationStatus.denied"
                case .notDetermined:
                    "CMAuthorizationStatus.notDetermined"
                case .restricted:
                    "CMAuthorizationStatus.restricted"
                @unknown default:
                    "CMAuthorizationStatus.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    extension CMDeviceMotion.SensorLocation: CustomDumpStringConvertible {
        /// The qualified case name, such as `CMDeviceMotion.SensorLocation.headphoneLeft`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .default:
                    "CMDeviceMotion.SensorLocation.default"
                case .headphoneLeft:
                    "CMDeviceMotion.SensorLocation.headphoneLeft"
                case .headphoneRight:
                    "CMDeviceMotion.SensorLocation.headphoneRight"
                @unknown default:
                    "CMDeviceMotion.SensorLocation.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS, unavailable)
    @available(macOS, unavailable)
    @available(tvOS, unavailable)
    @available(watchOS 7.2, *) extension CMFallDetectionEvent.UserResolution: CustomDumpStringConvertible {
        /// The qualified case name, such as `CMFallDetectionEvent.UserResolution.confirmed`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .confirmed:
                    "CMFallDetectionEvent.UserResolution.confirmed"
                case .dismissed:
                    "CMFallDetectionEvent.UserResolution.dismissed"
                case .rejected:
                    "CMFallDetectionEvent.UserResolution.rejected"
                case .unresponsive:
                    "CMFallDetectionEvent.UserResolution.unresponsive"
                @unknown default:
                    "CMFallDetectionEvent.UserResolution.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    extension CMMotionActivityConfidence: CustomDumpStringConvertible {
        /// The qualified case name, such as `CMMotionActivityConfidence.high`. A case unknown to
        /// the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .high:
                    "CMMotionActivityConfidence.high"
                case .low:
                    "CMMotionActivityConfidence.low"
                case .medium:
                    "CMMotionActivityConfidence.medium"
                @unknown default:
                    "CMMotionActivityConfidence.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 10, watchOS 3, *) extension CMPedometerEventType: CustomDumpStringConvertible {
        /// The qualified case name, such as `CMPedometerEventType.pause`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .pause:
                    "CMPedometerEventType.pause"
                case .resume:
                    "CMPedometerEventType.resume"
                @unknown default:
                    "CMPedometerEventType.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }
#endif
