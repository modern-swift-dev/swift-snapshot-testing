#if canImport(StoreKit)
    public import StoreKit

    // Availability guards preserve upstream platform compatibility.
    // swiftlint:disable deployment_target

    @available(iOS 3, macCatalyst 13, macOS 10.7, tvOS 9, watchOS 6.2, *) extension SKPaymentTransactionState: CustomDumpStringConvertible {
        /// The qualified case name, such as `SKPaymentTransactionState.purchased`. A case unknown
        /// to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .purchasing:
                    "SKPaymentTransactionState.purchasing"
                case .purchased:
                    "SKPaymentTransactionState.purchased"
                case .failed:
                    "SKPaymentTransactionState.failed"
                case .restored:
                    "SKPaymentTransactionState.restored"
                case .deferred:
                    "SKPaymentTransactionState.deferred"
                @unknown default:
                    "SKPaymentTransactionState.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 11.2, macCatalyst 13, macOS 10.13.2, tvOS 11.2, watchOS 6.2, *) extension SKProduct.PeriodUnit: CustomDumpStringConvertible {
        /// The qualified case name, such as `SKProduct.PeriodUnit.month`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .day:
                    "SKProduct.PeriodUnit.day"
                case .week:
                    "SKProduct.PeriodUnit.week"
                case .month:
                    "SKProduct.PeriodUnit.month"
                case .year:
                    "SKProduct.PeriodUnit.year"
                @unknown default:
                    "SKProduct.PeriodUnit.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }
#endif
