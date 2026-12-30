#if canImport(CoreImage)
    public import CoreImage

    @available(watchOS, unavailable) extension CIQRCodeDescriptor.ErrorCorrectionLevel: CustomDumpStringConvertible {
        /// The qualified case name, such as `CIQRCodeDescriptor.ErrorCorrectionLevel.levelL`. A
        /// case unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .levelL:
                    "CIQRCodeDescriptor.ErrorCorrectionLevel.levelL"
                case .levelM:
                    "CIQRCodeDescriptor.ErrorCorrectionLevel.levelM"
                case .levelQ:
                    "CIQRCodeDescriptor.ErrorCorrectionLevel.levelQ"
                case .levelH:
                    "CIQRCodeDescriptor.ErrorCorrectionLevel.levelH"
                @unknown default:
                    "CIQRCodeDescriptor.ErrorCorrectionLevel.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    extension CIDataMatrixCodeDescriptor.ECCVersion: CustomDumpStringConvertible {
        /// The qualified case name, such as `CIDataMatrixCodeDescriptor.ECCVersion.v200`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {

                case .v000:
                    "CIDataMatrixCodeDescriptor.ECCVersion.v000"
                case .v050:
                    "CIDataMatrixCodeDescriptor.ECCVersion.v050"
                case .v080:
                    "CIDataMatrixCodeDescriptor.ECCVersion.v080"
                case .v100:
                    "CIDataMatrixCodeDescriptor.ECCVersion.v100"
                case .v140:
                    "CIDataMatrixCodeDescriptor.ECCVersion.v140"
                case .v200:
                    "CIDataMatrixCodeDescriptor.ECCVersion.v200"
                @unknown default:
                    "CIDataMatrixCodeDescriptor.ECCVersion.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    extension CIRenderDestinationAlphaMode: CustomDumpStringConvertible {
        /// The qualified case name, such as `CIRenderDestinationAlphaMode.premultiplied`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .none:
                    "CIRenderDestinationAlphaMode.none"
                case .premultiplied:
                    "CIRenderDestinationAlphaMode.premultiplied"
                case .unpremultiplied:
                    "CIRenderDestinationAlphaMode.unpremultiplied"
                @unknown default:
                    "CIRenderDestinationAlphaMode.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

#endif
