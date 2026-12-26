#if canImport(Speech)
    public import Speech

    @available(iOS 10, macOS 10.15, *)
    @available(tvOS, unavailable) extension SFSpeechRecognizerAuthorizationStatus: CustomDumpStringConvertible {
        /// The qualified case name, such as `SFSpeechRecognizerAuthorizationStatus.authorized`. A
        /// case unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .authorized:
                    "SFSpeechRecognizerAuthorizationStatus.authorized"
                case .denied:
                    "SFSpeechRecognizerAuthorizationStatus.denied"
                case .notDetermined:
                    "SFSpeechRecognizerAuthorizationStatus.notDetermined"
                case .restricted:
                    "SFSpeechRecognizerAuthorizationStatus.restricted"
                @unknown default:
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
                    "SFSpeechRecognitionTaskHint.confirmation"
                case .dictation:
                    "SFSpeechRecognitionTaskHint.dictation"
                case .search:
                    "SFSpeechRecognitionTaskHint.search"
                case .unspecified:
                    "SFSpeechRecognitionTaskHint.unspecified"
                @unknown default:
                    "SFSpeechRecognitionTaskHint.(@unknown default, rawValue: \(self.rawValue))"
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
                    "SFSpeechRecognitionTaskState.canceling"
                case .completed:
                    "SFSpeechRecognitionTaskState.completed"
                case .finishing:
                    "SFSpeechRecognitionTaskState.finishing"
                case .running:
                    "SFSpeechRecognitionTaskState.running"
                case .starting:
                    "SFSpeechRecognitionTaskState.starting"
                @unknown default:
                    "SFSpeechRecognitionTaskState.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }
#endif
