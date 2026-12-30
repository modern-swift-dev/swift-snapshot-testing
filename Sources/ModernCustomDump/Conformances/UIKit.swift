#if canImport(UIKit) && !os(watchOS)
    public import UIKit

    // Availability guards preserve upstream platform compatibility.
    // swiftlint:disable deployment_target

    @available(iOS 3.2, macCatalyst 13, tvOS 9, *)
    @available(watchOS, unavailable) extension UIGestureRecognizer.State: CustomDumpStringConvertible {
        /// The qualified case name, such as `UIGestureRecognizer.State.began`. A case unknown to
        /// the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .began:
                    "UIGestureRecognizer.State.began"
                case .cancelled:
                    "UIGestureRecognizer.State.cancelled"
                case .changed:
                    "UIGestureRecognizer.State.changed"
                case .ended:
                    "UIGestureRecognizer.State.ended"
                case .failed:
                    "UIGestureRecognizer.State.failed"
                case .possible:
                    "UIGestureRecognizer.State.possible"
                @unknown default:
                    "UIGestureRecognizer.State.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 11, macCatalyst 13, tvOS 11, *)
    @available(watchOS, unavailable) extension UIScrollView.ContentInsetAdjustmentBehavior: CustomDumpStringConvertible {
        /// The qualified case name, such as `UIScrollView.ContentInsetAdjustmentBehavior.never`. A
        /// case unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .always:
                    "UIScrollView.ContentInsetAdjustmentBehavior.always"
                case .automatic:
                    "UIScrollView.ContentInsetAdjustmentBehavior.automatic"
                case .never:
                    "UIScrollView.ContentInsetAdjustmentBehavior.never"
                case .scrollableAxes:
                    "UIScrollView.ContentInsetAdjustmentBehavior.scrollableAxes"
                @unknown default:
                    "UIScrollView.ContentInsetAdjustmentBehavior.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 12, macCatalyst 13, tvOS 10, *)
    @available(watchOS, unavailable) extension UIUserInterfaceStyle: CustomDumpStringConvertible {
        /// The qualified case name, such as `UIUserInterfaceStyle.dark`. A case unknown to the
        /// library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .dark:
                    "UIUserInterfaceStyle.dark"
                case .light:
                    "UIUserInterfaceStyle.light"
                case .unspecified:
                    "UIUserInterfaceStyle.unspecified"
                @unknown default:
                    "UIUserInterfaceStyle.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 2, macCatalyst 13, tvOS 9, *)
    @available(watchOS, unavailable) extension UIControl.State: CustomDumpReflectable {
        /// Dumps the set as the names of the states it contains. Bits without a name are combined
        /// into one `UIControl.State(rawValue:)` element. `normal` has no bits, so it is listed in
        /// every set.
        public var customDumpMirror: Mirror {
            struct Option: CustomDumpStringConvertible {
                var rawValue: UIControl.State

                var customDumpDescription: String {
                    switch self.rawValue {
                        case .application:
                            "UIControl.State.application"
                        case .disabled:
                            "UIControl.State.disabled"
                        case .focused:
                            "UIControl.State.focused"
                        case .highlighted:
                            "UIControl.State.highlighted"
                        case .normal:
                            "UIControl.State.normal"
                        case .reserved:
                            "UIControl.State.reserved"
                        case .selected:
                            "UIControl.State.selected"
                        default:
                            "UIControl.State(rawValue: \(self.rawValue.rawValue))"
                    }
                }
            }

            var options = self
            var children: [Option] = []
            let allCases: [UIControl.State] = [
                .application,
                .disabled,
                .focused,
                .highlighted,
                .normal,
                .reserved,
                .selected
            ]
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

    @available(iOS 8.0, macCatalyst 13.1, *)
    @available(watchOS, unavailable) extension UISplitViewController.DisplayMode: CustomDumpStringConvertible {
        /// The qualified case name, such as `UISplitViewController.DisplayMode.automatic`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .automatic:
                    "UISplitViewController.DisplayMode.automatic"
                case .secondaryOnly:
                    "UISplitViewController.DisplayMode.secondaryOnly"
                case .oneBesideSecondary:
                    "UISplitViewController.DisplayMode.oneBesideSecondary"
                case .oneOverSecondary:
                    "UISplitViewController.DisplayMode.oneOverSecondary"
                case .twoBesideSecondary:
                    "UISplitViewController.DisplayMode.twoBesideSecondary"
                case .twoOverSecondary:
                    "UISplitViewController.DisplayMode.twoOverSecondary"
                case .twoDisplaceSecondary:
                    "UISplitViewController.DisplayMode.twoDisplaceSecondary"
                @unknown default:
                    "UISplitViewController.DisplayMode.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 14.5, macCatalyst 14.5, tvOS 14.5, *)
    @available(watchOS, unavailable) extension UISplitViewController.DisplayModeButtonVisibility: CustomDumpStringConvertible {
        /// The qualified case name, such as
        /// `UISplitViewController.DisplayModeButtonVisibility.never`. A case unknown to the library
        /// is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .automatic:
                    "UISplitViewController.DisplayModeButtonVisibility.automatic"
                case .never:
                    "UISplitViewController.DisplayModeButtonVisibility.never"
                case .always:
                    "UISplitViewController.DisplayModeButtonVisibility.always"
                @unknown default:
                    "UISplitViewController.DisplayModeButtonVisibility.(@unknown default, rawValue: \(self.rawValue))"
            }
        }

    }

    @available(iOS 14.0, macCatalyst 14.0, tvOS 14.0, *)
    @available(watchOS, unavailable) extension UISplitViewController.SplitBehavior: CustomDumpStringConvertible {
        /// The qualified case name, such as `UISplitViewController.SplitBehavior.tile`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .automatic:
                    "UISplitViewController.SplitBehavior.automatic"
                case .tile:
                    "UISplitViewController.SplitBehavior.tile"
                case .overlay:
                    "UISplitViewController.SplitBehavior.overlay"
                case .displace:
                    "UISplitViewController.SplitBehavior.displace"
                @unknown default:
                    "UISplitViewController.SplitBehavior.(@unknown default, rawValue: \(self.rawValue))"
            }
        }

    }

    @available(iOS 14.0, macCatalyst 14.0, tvOS 14.0, *)
    @available(watchOS, unavailable) extension UISplitViewController.Column: CustomDumpStringConvertible {
        /// The qualified case name, such as `UISplitViewController.Column.primary`. A case unknown
        /// to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .primary:
                    "UISplitViewController.Column.primary"
                case .supplementary:
                    "UISplitViewController.Column.supplementary"
                case .secondary:
                    "UISplitViewController.Column.secondary"
                case .compact:
                    "UISplitViewController.Column.compact"
                case .inspector:
                    "UISplitViewController.Column.inspector"
                @unknown default:
                    "UISplitViewController.Column.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 14.0, macCatalyst 14.0, tvOS 14.0, *)
    @available(watchOS, unavailable) extension UISplitViewController.Style: CustomDumpStringConvertible {
        /// The qualified case name, such as `UISplitViewController.Style.doubleColumn`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .unspecified:
                    "UISplitViewController.Style.unspecified"
                case .doubleColumn:
                    "UISplitViewController.Style.doubleColumn"
                case .tripleColumn:
                    "UISplitViewController.Style.tripleColumn"
                @unknown default:
                    "UISplitViewController.Style.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 11.0, macCatalyst 13.1, tvOS 11.0, *)
    @available(watchOS, unavailable) extension UISplitViewController.PrimaryEdge: CustomDumpStringConvertible {
        /// The qualified case name, such as `UISplitViewController.PrimaryEdge.leading`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .leading:
                    "UISplitViewController.PrimaryEdge.leading"
                case .trailing:
                    "UISplitViewController.PrimaryEdge.trailing"
                @unknown default:
                    "UISplitViewController.PrimaryEdge.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 13.0, macCatalyst 13.1, *)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable) extension UISplitViewController.BackgroundStyle: CustomDumpStringConvertible {
        /// The qualified case name, such as `UISplitViewController.BackgroundStyle.sidebar`. A case
        /// unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .none:
                    "UISplitViewController.BackgroundStyle.none"
                case .sidebar:
                    "UISplitViewController.BackgroundStyle.sidebar"
                @unknown default:
                    "UISplitViewController.BackgroundStyle.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

    @available(iOS 26.0, macCatalyst 26.0, tvOS 26.0, visionOS 26.0, *)
    @available(watchOS, unavailable) extension UISplitViewController.LayoutEnvironment: CustomDumpStringConvertible {
        /// The qualified case name, such as `UISplitViewController.LayoutEnvironment.expanded`. A
        /// case unknown to the library is shown with its raw value.
        public var customDumpDescription: String {
            switch self {
                case .none:
                    "UISplitViewController.LayoutEnvironment.none"
                case .expanded:
                    "UISplitViewController.LayoutEnvironment.expanded"
                case .collapsed:
                    "UISplitViewController.LayoutEnvironment.collapsed"
                @unknown default:
                    "UISplitViewController.LayoutEnvironment.(@unknown default, rawValue: \(self.rawValue))"
            }
        }
    }

#endif
