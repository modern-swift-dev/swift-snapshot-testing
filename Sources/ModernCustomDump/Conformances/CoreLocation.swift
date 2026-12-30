#if canImport(CoreLocation)
    public import CoreLocation

    // Availability guards preserve upstream platform compatibility.
    // swiftlint:disable deployment_target

    @available(iOS 13.4, macOS 10.15.4, tvOS 13.4, watchOS 6.2, *) extension CLLocation: CustomDumpReflectable {
        /// Dumps the coordinate, altitude, accuracies, course, speed, timestamp, source
        /// information, ellipsoidal altitude, and floor. `sourceInformation` is omitted when `nil`,
        /// while a missing floor is shown as `floor: nil`.
        public var customDumpMirror: Mirror {
            let children: KeyValuePairs<String, Any?> = [
                "coordinate": coordinate,
                "altitude": altitude,
                "horizontalAccuracy": horizontalAccuracy,
                "verticalAccuracy": verticalAccuracy,
                "course": course,
                "courseAccuracy": courseAccuracy,
                "speed": speed,
                "speedAccuracy": speedAccuracy,
                "timestamp": timestamp,
                "sourceInformation": sourceInformation,
                "ellipsoidalAltitude": ellipsoidalAltitude,
                "floor": floor as Any
            ]

            return Mirror(
                self,
                children: children.compactMap {
                    guard let value = $1 else {
                        return nil
                    }
                    return ($0, value)
                },
                displayStyle: .class
            )
        }
    }

    @available(iOS 15, macOS 12, tvOS 15, watchOS 8, *) extension CLLocationSourceInformation: CustomDumpReflectable {
        /// Dumps `isProducedByAccessory` and `isSimulatedBySoftware`.
        public var customDumpMirror: Mirror {
            Mirror(
                self,
                children: [
                    "isProducedByAccessory": isProducedByAccessory,
                    "isSimulatedBySoftware": isSimulatedBySoftware
                ],
                displayStyle: .class
            )
        }
    }

    extension CLFloor: CustomDumpReflectable {
        /// Dumps the floor's `level`.
        public var customDumpMirror: Mirror {
            Mirror(self, children: ["level": level], displayStyle: .class)
        }
    }

    extension CLAccuracyAuthorization: CustomDumpStringConvertible {
        /// The qualified case name, such as `CLAccuracyAuthorization.fullAccuracy`. A case unknown
        /// to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .fullAccuracy:
                    "CLAccuracyAuthorization.fullAccuracy"
                case .reducedAccuracy:
                    "CLAccuracyAuthorization.reducedAccuracy"
                @unknown default:
                    "CLAccuracyAuthorization.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    extension CLActivityType: CustomDumpStringConvertible {
        /// The qualified case name, such as `CLActivityType.fitness`. A case unknown to the library
        /// is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .airborne:
                    "CLActivityType.airborne"
                case .automotiveNavigation:
                    "CLActivityType.automotiveNavigation"
                case .other:
                    "CLActivityType.other"
                case .fitness:
                    "CLActivityType.fitness"
                case .otherNavigation:
                    "CLActivityType.otherNavigation"
                case .maritime:
                    "CLActivityType.maritime"
                @unknown default:
                    "CLActivityType.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    extension CLAuthorizationStatus: CustomDumpStringConvertible {
        /// The qualified case name, such as `CLAuthorizationStatus.denied`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .authorizedAlways:
                    "CLAuthorizationStatus.authorizedAlways"
                case .authorizedWhenInUse:
                    "CLAuthorizationStatus.authorizedWhenInUse"
                case .denied:
                    "CLAuthorizationStatus.denied"
                case .notDetermined:
                    "CLAuthorizationStatus.notDetermined"
                case .restricted:
                    "CLAuthorizationStatus.restricted"
                @unknown default:
                    "CLAuthorizationStatus.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    extension CLDeviceOrientation: CustomDumpStringConvertible {
        /// The qualified case name, such as `CLDeviceOrientation.portrait`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .faceUp:
                    "CLDeviceOrientation.faceUp"
                case .faceDown:
                    "CLDeviceOrientation.faceDown"
                case .landscapeLeft:
                    "CLDeviceOrientation.landscapeLeft"
                case .landscapeRight:
                    "CLDeviceOrientation.landscapeRight"
                case .portrait:
                    "CLDeviceOrientation.portrait"
                case .portraitUpsideDown:
                    "CLDeviceOrientation.portraitUpsideDown"
                case .unknown:
                    "CLDeviceOrientation.unknown"
                @unknown default:
                    "CLDeviceOrientation.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 7, macOS 10.15, *)
    @available(tvOS, unavailable)
    @available(visionOS, unavailable)
    @available(watchOS, unavailable) extension CLProximity: CustomDumpStringConvertible {
        /// The qualified case name, such as `CLProximity.near`. A case unknown to the library is
        /// shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .far:
                    "CLProximity.far"
                case .immediate:
                    "CLProximity.immediate"
                case .near:
                    "CLProximity.near"
                case .unknown:
                    "CLProximity.unknown"
                @unknown default:
                    "CLProximity.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 7, macOS 10, *)
    @available(tvOS, unavailable)
    @available(visionOS, unavailable)
    @available(watchOS, unavailable) extension CLRegionState: CustomDumpStringConvertible {
        /// The qualified case name, such as `CLRegionState.inside`.
        public var customDumpDescription: String {
            switch self {
                case .inside:
                    "CLRegionState.inside"
                case .outside:
                    "CLRegionState.outside"
                case .unknown:
                    "CLRegionState.unknown"
            }
        }
    }
#endif
