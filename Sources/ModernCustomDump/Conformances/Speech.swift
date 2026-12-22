#if canImport(Speech)
    public import Speech

    @available(iOS 10, macOS 10.15, *)
    @available(tvOS, unavailable) extension SFSpeechRecognizerAuthorizationStatus: CustomDumpStringConvertible {
        /// The qualified case name, such as `SFSpeechRecognizerAuthorizationStatus.authorized`. A
        /// case unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .authorized:
                    return "SFSpeechRecognizerAuthorizationStatus.authorized"
                case .denied:
                    return "SFSpeechRecognizerAuthorizationStatus.denied"
                case .notDetermined:
                    return "SFSpeechRecognizerAuthorizationStatus.notDetermined"
                case .restricted:
                    return "SFSpeechRecognizerAuthorizationStatus.restricted"
                @unknown default:
                    return
                        "SFSpeechRecognizerAuthorizationStatus.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 10, macOS 10.15, *)
    @available(tvOS, unavailable) extension SFSpeechRecognitionTaskHint: CustomDumpStringConvertible {
        /// The qualified case name, such as `SFSpeechRecognitionTaskHint.dictation`. A case unknown
        /// to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .confirmation:
                    return "SFSpeechRecognitionTaskHint.confirmation"
                case .dictation:
                    return "SFSpeechRecognitionTaskHint.dictation"
                case .search:
                    return "SFSpeechRecognitionTaskHint.search"
                case .unspecified:
                    return "SFSpeechRecognitionTaskHint.unspecified"
                @unknown default:
                    return "SFSpeechRecognitionTaskHint.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 10, macOS 10.15, *)
    @available(tvOS, unavailable) extension SFSpeechRecognitionTaskState: CustomDumpStringConvertible {
        /// The qualified case name, such as `SFSpeechRecognitionTaskState.running`. A case unknown
        /// to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .canceling:
                    return "SFSpeechRecognitionTaskState.canceling"
                case .completed:
                    return "SFSpeechRecognitionTaskState.completed"
                case .finishing:
                    return "SFSpeechRecognitionTaskState.finishing"
                case .running:
                    return "SFSpeechRecognitionTaskState.running"
                case .starting:
                    return "SFSpeechRecognitionTaskState.starting"
                @unknown default:
                    return "SFSpeechRecognitionTaskState.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }
#endif
