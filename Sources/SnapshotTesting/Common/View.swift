#if os(iOS) || os(macOS) || os(tvOS)
    #if os(macOS)
        import Cocoa
    #endif
    import SceneKit
    import SpriteKit
    #if os(iOS) || os(tvOS)
        import UIKit
    #endif
    #if os(iOS) || os(macOS)
        import WebKit
    #endif

    #if os(iOS) || os(tvOS)
        /// The screen that a snapshot strategy simulates: its size, safe area and traits.
        ///
        /// Presets describe iOS 27 and tvOS 27, except for the size and safe area of these, which are
        /// frozen: `iPhoneSe` to `iPhone16e`, `iPadMini`, `iPad9_7`, `iPad10_2`, `iPadPro10_5` and
        /// `iPadPro12_9`. Frozen sizes and safe areas are those the presets were added with, which can
        /// differ slightly from current systems, so that they don't change references.
        ///
        /// iPhone presets default to portrait and iPad presets to landscape. `iPhoneSe` is the 2016
        /// iPhone SE, at 320x568 points.
        ///
        /// iPhone presets use the medium text size, although devices default to large. iPad presets use
        /// large. Both lay out from left to right. To change either, pass `traits:` to the strategy.
        ///
        /// Only `tv4K` sets a display scale. With the other presets, the image has the scale of the
        /// simulator, so record and compare on simulators with the same scale, or set one with `traits:`.
        public struct ViewImageConfig: Sendable {
            public enum Orientation: Sendable, Hashable {
                case landscape
                case portrait
            }

            public enum TabletOrientation: Sendable, Hashable {
                public enum PortraitSplits: Sendable, Hashable {
                    case oneThird
                    case twoThirds
                    case full
                }

                public enum LandscapeSplits: Sendable, Hashable {
                    case oneThird
                    case oneHalf
                    case twoThirds
                    case full
                }

                case landscape(splitView: LandscapeSplits)
                case portrait(splitView: PortraitSplits)
            }

            public var safeArea: UIEdgeInsets
            public var size: CGSize?
            /// The traits of the simulated device. A trait that a strategy's `traits:` sets wins over the
            /// one here. `traits:` cannot set one back to its default value, because UIKit does not tell
            /// that apart from a trait that is not set.
            public var traits: UITraitCollection

            public init(
                safeArea: UIEdgeInsets = .zero,
                size: CGSize? = nil,
                traits: UITraitCollection = .init()
            ) {
                self.safeArea = safeArea
                self.size = size
                self.traits = traits
            }

            #if os(iOS)
                public static let iPhoneSe = ViewImageConfig.iPhoneSe(.portrait)

                public static func iPhoneSe(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 320, height: 568),
                        portraitSafeArea: .init(top: 20, left: 0, bottom: 0, right: 0),
                        landscapeSafeArea: .zero,
                        landscapeHorizontalSizeClass: .compact,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhone8 = ViewImageConfig.iPhone8(.portrait)

                public static func iPhone8(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 375, height: 667),
                        portraitSafeArea: .init(top: 20, left: 0, bottom: 0, right: 0),
                        landscapeSafeArea: .zero,
                        landscapeHorizontalSizeClass: .compact,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhone8Plus = ViewImageConfig.iPhone8Plus(.portrait)

                public static func iPhone8Plus(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 414, height: 736),
                        portraitSafeArea: .init(top: 20, left: 0, bottom: 0, right: 0),
                        landscapeSafeArea: .zero,
                        landscapeHorizontalSizeClass: .regular,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhoneX = ViewImageConfig.iPhoneX(.portrait)

                public static func iPhoneX(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 375, height: 812),
                        portraitSafeArea: .init(top: 44, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 44, bottom: 24, right: 44),
                        landscapeHorizontalSizeClass: .compact,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhoneXsMax = ViewImageConfig.iPhoneXsMax(.portrait)

                public static func iPhoneXsMax(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 414, height: 896),
                        portraitSafeArea: .init(top: 44, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 44, bottom: 24, right: 44),
                        landscapeHorizontalSizeClass: .regular,
                        forceTouchCapability: .available
                    )
                }

                @available(iOS 11.0, *) public static let iPhoneXr = ViewImageConfig.iPhoneXr(.portrait)

                @available(iOS 11.0, *) public static func iPhoneXr(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 414, height: 896),
                        portraitSafeArea: .init(top: 44, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 44, bottom: 24, right: 44),
                        landscapeHorizontalSizeClass: .regular
                    )
                }

                public static let iPhone12 = ViewImageConfig.iPhone12(.portrait)

                public static func iPhone12(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 390, height: 844),
                        portraitSafeArea: .init(top: 47, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 47, bottom: 21, right: 47),
                        landscapeHorizontalSizeClass: .compact,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhone12Pro = ViewImageConfig.iPhone12Pro(.portrait)

                public static func iPhone12Pro(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone12(orientation)
                }

                public static let iPhone12ProMax = ViewImageConfig.iPhone12ProMax(.portrait)

                public static func iPhone12ProMax(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 428, height: 926),
                        portraitSafeArea: .init(top: 47, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 47, bottom: 21, right: 47),
                        landscapeHorizontalSizeClass: .regular,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhone13 = ViewImageConfig.iPhone13(.portrait)

                public static func iPhone13(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 390, height: 844),
                        portraitSafeArea: .init(top: 47, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 47, bottom: 21, right: 47),
                        landscapeHorizontalSizeClass: .compact,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhone12Mini = iPhone13Mini

                public static func iPhone12Mini(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone13Mini(orientation)
                }

                public static let iPhone13Mini = ViewImageConfig.iPhone13Mini(.portrait)

                public static func iPhone13Mini(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 375, height: 812),
                        portraitSafeArea: .init(top: 50, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 50, bottom: 21, right: 50),
                        landscapeHorizontalSizeClass: .compact,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhone13Pro = ViewImageConfig.iPhone13Pro(.portrait)

                public static func iPhone13Pro(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone13(orientation)
                }

                public static let iPhone13ProMax = ViewImageConfig.iPhone13ProMax(.portrait)

                public static func iPhone13ProMax(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 428, height: 926),
                        portraitSafeArea: .init(top: 47, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 47, bottom: 21, right: 47),
                        landscapeHorizontalSizeClass: .regular,
                        forceTouchCapability: .available
                    )
                }

                public static let iPhone14 = ViewImageConfig.iPhone14(.portrait)

                public static func iPhone14(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 390, height: 844),
                        portraitSafeArea: .init(top: 47, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 47, bottom: 21, right: 47),
                        landscapeHorizontalSizeClass: .compact
                    )
                }

                public static let iPhone14Plus = ViewImageConfig.iPhone14Plus(.portrait)

                public static func iPhone14Plus(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 428, height: 926),
                        portraitSafeArea: .init(top: 47, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 47, bottom: 21, right: 47),
                        landscapeHorizontalSizeClass: .regular
                    )
                }

                public static let iPhone14Pro = ViewImageConfig.iPhone14Pro(.portrait)

                public static func iPhone14Pro(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 393, height: 852),
                        portraitSafeArea: .init(top: 59, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 59, bottom: 21, right: 59),
                        landscapeHorizontalSizeClass: .compact
                    )
                }

                public static let iPhone14ProMax = ViewImageConfig.iPhone14ProMax(.portrait)

                public static func iPhone14ProMax(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 430, height: 932),
                        portraitSafeArea: .init(top: 59, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 59, bottom: 21, right: 59),
                        landscapeHorizontalSizeClass: .regular
                    )
                }

                public static let iPhone15 = ViewImageConfig.iPhone15(.portrait)

                public static func iPhone15(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone14Pro(orientation)
                }

                public static let iPhone15Plus = ViewImageConfig.iPhone15Plus(.portrait)

                public static func iPhone15Plus(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone14ProMax(orientation)
                }

                public static let iPhone15Pro = ViewImageConfig.iPhone15Pro(.portrait)

                public static func iPhone15Pro(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone14Pro(orientation)
                }

                public static let iPhone15ProMax = ViewImageConfig.iPhone15ProMax(.portrait)

                public static func iPhone15ProMax(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone14ProMax(orientation)
                }

                public static let iPhone16 = ViewImageConfig.iPhone16(.portrait)

                public static func iPhone16(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone15(orientation)
                }

                public static let iPhone16Plus = ViewImageConfig.iPhone16Plus(.portrait)

                public static func iPhone16Plus(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone15Plus(orientation)
                }

                public static let iPhone16Pro = ViewImageConfig.iPhone16Pro(.portrait)

                public static func iPhone16Pro(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 402, height: 874),
                        portraitSafeArea: .init(top: 62, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 62, bottom: 21, right: 62),
                        landscapeHorizontalSizeClass: .compact
                    )
                }

                public static let iPhone16ProMax = ViewImageConfig.iPhone16ProMax(.portrait)

                public static func iPhone16ProMax(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 440, height: 956),
                        portraitSafeArea: .init(top: 62, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 62, bottom: 21, right: 62),
                        landscapeHorizontalSizeClass: .regular
                    )
                }

                public static let iPhone16e = ViewImageConfig.iPhone16e(.portrait)

                public static func iPhone16e(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone14(orientation)
                }

                public static let iPhone17 = ViewImageConfig.iPhone17(.portrait)

                public static func iPhone17(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 402, height: 874),
                        portraitSafeArea: .init(top: 62, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 62, bottom: 20, right: 62),
                        landscapeHorizontalSizeClass: .compact
                    )
                }

                public static let iPhone17Pro = ViewImageConfig.iPhone17Pro(.portrait)

                public static func iPhone17Pro(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone17(orientation)
                }

                public static let iPhone17ProMax = ViewImageConfig.iPhone17ProMax(.portrait)

                public static func iPhone17ProMax(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 440, height: 956),
                        portraitSafeArea: .init(top: 62, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 62, bottom: 20, right: 62),
                        landscapeHorizontalSizeClass: .regular
                    )
                }

                public static let iPhoneAir = ViewImageConfig.iPhoneAir(.portrait)

                public static func iPhoneAir(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 420, height: 912),
                        portraitSafeArea: .init(top: 68, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 68, bottom: 20, right: 68),
                        landscapeHorizontalSizeClass: .regular
                    )
                }

                public static let iPhone17e = ViewImageConfig.iPhone17e(.portrait)

                public static func iPhone17e(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 390, height: 844),
                        portraitSafeArea: .init(top: 47, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 47, bottom: 20, right: 47),
                        landscapeHorizontalSizeClass: .compact
                    )
                }

                public static let iPhone18Pro = ViewImageConfig.iPhone18Pro(.portrait)

                public static func iPhone18Pro(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 402, height: 874),
                        portraitSafeArea: .init(top: 62, left: 0, bottom: 34, right: 0),
                        landscapeSafeArea: .init(top: 0, left: 62, bottom: 20, right: 62),
                        landscapeHorizontalSizeClass: .compact
                    )
                }

                public static let iPhone18ProMax = iPhone17ProMax

                public static func iPhone18ProMax(_ orientation: Orientation) -> ViewImageConfig {
                    .iPhone17ProMax(orientation)
                }

                public static let iPhoneDuo = ViewImageConfig.iPhoneDuo(.portrait)

                /// The iPhone Duo's safe area is asymmetric, with an 84 pt inset on one side. The landscape
                /// configuration matches the `landscapeRight` interface orientation.
                public static func iPhoneDuo(_ orientation: Orientation) -> ViewImageConfig {
                    modernIPhone(
                        orientation,
                        portraitSize: .init(width: 466, height: 678),
                        portraitSafeArea: .init(top: 0, left: 0, bottom: 34, right: 84),
                        landscapeSafeArea: .init(top: 0, left: 84, bottom: 34, right: 0),
                        landscapeHorizontalSizeClass: .compact
                    )
                }

                private static func modernIPhone(
                    _ orientation: Orientation,
                    portraitSize: CGSize,
                    portraitSafeArea: UIEdgeInsets,
                    landscapeSafeArea: UIEdgeInsets,
                    landscapeHorizontalSizeClass: UIUserInterfaceSizeClass,
                    forceTouchCapability: UIForceTouchCapability = .unavailable
                ) -> ViewImageConfig {
                    let safeArea: UIEdgeInsets
                    let size: CGSize
                    let horizontalSizeClass: UIUserInterfaceSizeClass
                    let verticalSizeClass: UIUserInterfaceSizeClass
                    switch orientation {
                        case .landscape:
                            safeArea = landscapeSafeArea
                            size = .init(width: portraitSize.height, height: portraitSize.width)
                            horizontalSizeClass = landscapeHorizontalSizeClass
                            verticalSizeClass = .compact
                        case .portrait:
                            safeArea = portraitSafeArea
                            size = portraitSize
                            horizontalSizeClass = .compact
                            verticalSizeClass = .regular
                    }
                    return .init(
                        safeArea: safeArea,
                        size: size,
                        traits: .merging([
                            .init(forceTouchCapability: forceTouchCapability),
                            .init(horizontalSizeClass: horizontalSizeClass),
                            .init(layoutDirection: .leftToRight),
                            .init(preferredContentSizeCategory: .medium),
                            .init(userInterfaceIdiom: .phone),
                            .init(verticalSizeClass: verticalSizeClass)
                        ])
                    )
                }

                public static let iPadMini = ViewImageConfig.iPadMini(.landscape)

                public static func iPadMini(_ orientation: Orientation) -> ViewImageConfig {
                    switch orientation {
                        case .landscape:
                            ViewImageConfig.iPadMini(.landscape(splitView: .full))
                        case .portrait:
                            ViewImageConfig.iPadMini(.portrait(splitView: .full))
                    }
                }

                public static func iPadMini(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 768, height: 1024),
                        portraitOneThirdWidth: 320,
                        hasRegularHalfWidth: false,
                        landscapeOneThirdWidth: 320,
                        safeArea: .init(top: 20, left: 0, bottom: 0, right: 0)
                    )
                }

                public static let iPad9_7 = iPadMini

                public static func iPad9_7(_ orientation: Orientation) -> ViewImageConfig {
                    iPadMini(orientation)
                }

                public static func iPad9_7(_ orientation: TabletOrientation) -> ViewImageConfig {
                    iPadMini(orientation)
                }

                public static let iPad10_2 = ViewImageConfig.iPad10_2(.landscape)

                public static func iPad10_2(_ orientation: Orientation) -> ViewImageConfig {
                    switch orientation {
                        case .landscape:
                            ViewImageConfig.iPad10_2(.landscape(splitView: .full))
                        case .portrait:
                            ViewImageConfig.iPad10_2(.portrait(splitView: .full))
                    }
                }

                public static func iPad10_2(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 810, height: 1080),
                        portraitOneThirdWidth: 320,
                        hasRegularHalfWidth: false,
                        landscapeOneThirdWidth: 320,
                        safeArea: .init(top: 20, left: 0, bottom: 0, right: 0)
                    )
                }

                public static let iPadPro10_5 = ViewImageConfig.iPadPro10_5(.landscape)

                public static func iPadPro10_5(_ orientation: Orientation) -> ViewImageConfig {
                    switch orientation {
                        case .landscape:
                            ViewImageConfig.iPadPro10_5(.landscape(splitView: .full))
                        case .portrait:
                            ViewImageConfig.iPadPro10_5(.portrait(splitView: .full))
                    }
                }

                public static func iPadPro10_5(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 834, height: 1112),
                        portraitOneThirdWidth: 320,
                        hasRegularHalfWidth: false,
                        landscapeOneThirdWidth: 320,
                        safeArea: .init(top: 20, left: 0, bottom: 0, right: 0)
                    )
                }

                public static let iPadPro11 = ViewImageConfig.iPadPro11(.landscape)

                public static func iPadPro11(_ orientation: Orientation) -> ViewImageConfig {
                    switch orientation {
                        case .landscape:
                            ViewImageConfig.iPadPro11(.landscape(splitView: .full))
                        case .portrait:
                            ViewImageConfig.iPadPro11(.portrait(splitView: .full))
                    }
                }

                public static func iPadPro11(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 834, height: 1194),
                        portraitOneThirdWidth: 320,
                        hasRegularHalfWidth: false
                    )
                }

                public static let iPadPro12_9 = ViewImageConfig.iPadPro12_9(.landscape)

                public static func iPadPro12_9(_ orientation: Orientation) -> ViewImageConfig {
                    switch orientation {
                        case .landscape:
                            ViewImageConfig.iPadPro12_9(.landscape(splitView: .full))
                        case .portrait:
                            ViewImageConfig.iPadPro12_9(.portrait(splitView: .full))
                    }
                }

                public static func iPadPro12_9(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 1024, height: 1366),
                        portraitOneThirdWidth: 375,
                        hasRegularHalfWidth: true,
                        safeArea: .init(top: 20, left: 0, bottom: 0, right: 0)
                    )
                }

                public static let iPadMini6thGen = ViewImageConfig.iPadMini6thGen(.landscape)

                public static func iPadMini6thGen(_ orientation: Orientation) -> ViewImageConfig {
                    iPadMini6thGen(tabletOrientation(orientation))
                }

                public static func iPadMini6thGen(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 744, height: 1133),
                        portraitOneThirdWidth: 320,
                        hasRegularHalfWidth: false
                    )
                }

                public static let iPadMiniA17Pro = iPadMini6thGen

                public static func iPadMiniA17Pro(_ orientation: Orientation) -> ViewImageConfig {
                    iPadMini6thGen(orientation)
                }

                public static func iPadMiniA17Pro(_ orientation: TabletOrientation) -> ViewImageConfig {
                    iPadMini6thGen(orientation)
                }

                public static let iPadMiniA20Pro = ViewImageConfig.iPadMiniA20Pro(.landscape)

                /// Has no split view configurations.
                public static func iPadMiniA20Pro(_ orientation: Orientation) -> ViewImageConfig {
                    let size: CGSize = switch orientation {
                        case .landscape:
                            .init(width: 1158, height: 756)
                        case .portrait:
                            .init(width: 756, height: 1158)
                    }
                    return iPad(size: size, horizontalSizeClass: .regular)
                }

                public static let iPadA16 = ViewImageConfig.iPadA16(.landscape)

                public static func iPadA16(_ orientation: Orientation) -> ViewImageConfig {
                    iPadA16(tabletOrientation(orientation))
                }

                public static func iPadA16(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 820, height: 1180),
                        portraitOneThirdWidth: 320,
                        hasRegularHalfWidth: false
                    )
                }

                public static let iPadAir11 = iPadA16

                public static func iPadAir11(_ orientation: Orientation) -> ViewImageConfig {
                    iPadA16(orientation)
                }

                public static func iPadAir11(_ orientation: TabletOrientation) -> ViewImageConfig {
                    iPadA16(orientation)
                }

                public static let iPadAir13 = ViewImageConfig.iPadAir13(.landscape)

                public static func iPadAir13(_ orientation: Orientation) -> ViewImageConfig {
                    iPadAir13(tabletOrientation(orientation))
                }

                public static func iPadAir13(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 1024, height: 1366),
                        portraitOneThirdWidth: 375,
                        hasRegularHalfWidth: true
                    )
                }

                public static let iPadPro11M4 = ViewImageConfig.iPadPro11M4(.landscape)

                public static func iPadPro11M4(_ orientation: Orientation) -> ViewImageConfig {
                    iPadPro11M4(tabletOrientation(orientation))
                }

                public static func iPadPro11M4(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 834, height: 1210),
                        portraitOneThirdWidth: 320,
                        hasRegularHalfWidth: true
                    )
                }

                public static let iPadPro11M5 = iPadPro11M4

                public static func iPadPro11M5(_ orientation: Orientation) -> ViewImageConfig {
                    iPadPro11M4(orientation)
                }

                public static func iPadPro11M5(_ orientation: TabletOrientation) -> ViewImageConfig {
                    iPadPro11M4(orientation)
                }

                public static let iPadPro13M4 = ViewImageConfig.iPadPro13M4(.landscape)

                public static func iPadPro13M4(_ orientation: Orientation) -> ViewImageConfig {
                    iPadPro13M4(tabletOrientation(orientation))
                }

                public static func iPadPro13M4(_ orientation: TabletOrientation) -> ViewImageConfig {
                    modernIPad(
                        orientation,
                        portraitSize: .init(width: 1032, height: 1376),
                        portraitOneThirdWidth: 375,
                        hasRegularHalfWidth: true
                    )
                }

                public static let iPadPro13M5 = iPadPro13M4

                public static func iPadPro13M5(_ orientation: Orientation) -> ViewImageConfig {
                    iPadPro13M4(orientation)
                }

                public static func iPadPro13M5(_ orientation: TabletOrientation) -> ViewImageConfig {
                    iPadPro13M4(orientation)
                }

                private static func tabletOrientation(_ orientation: Orientation) -> TabletOrientation {
                    switch orientation {
                        case .landscape:
                            .landscape(splitView: .full)
                        case .portrait:
                            .portrait(splitView: .full)
                    }
                }

                private static func modernIPad(
                    _ orientation: TabletOrientation,
                    portraitSize: CGSize,
                    portraitOneThirdWidth: CGFloat,
                    hasRegularHalfWidth: Bool,
                    landscapeOneThirdWidth: CGFloat = 375,
                    safeArea: UIEdgeInsets = modernIPadSafeArea
                ) -> ViewImageConfig {
                    let size: CGSize
                    let horizontalSizeClass: UIUserInterfaceSizeClass
                    switch orientation {
                        case let .landscape(splitView):
                            switch splitView {
                                case .oneThird:
                                    size = .init(width: landscapeOneThirdWidth, height: portraitSize.width)
                                    horizontalSizeClass = .compact
                                case .oneHalf:
                                    size = .init(
                                        width: (portraitSize.height - 10) / 2,
                                        height: portraitSize.width
                                    )
                                    horizontalSizeClass = hasRegularHalfWidth ? .regular : .compact
                                case .twoThirds:
                                    size = .init(
                                        width: portraitSize.height - 10 - landscapeOneThirdWidth,
                                        height: portraitSize.width
                                    )
                                    horizontalSizeClass = .regular
                                case .full:
                                    size = .init(width: portraitSize.height, height: portraitSize.width)
                                    horizontalSizeClass = .regular
                            }
                        case let .portrait(splitView):
                            switch splitView {
                                case .oneThird:
                                    size = .init(width: portraitOneThirdWidth, height: portraitSize.height)
                                    horizontalSizeClass = .compact
                                case .twoThirds:
                                    size = .init(
                                        width: portraitSize.width - 10 - portraitOneThirdWidth,
                                        height: portraitSize.height
                                    )
                                    horizontalSizeClass = .compact
                                case .full:
                                    size = portraitSize
                                    horizontalSizeClass = .regular
                            }
                    }
                    return iPad(size: size, horizontalSizeClass: horizontalSizeClass, safeArea: safeArea)
                }

                private static let modernIPadSafeArea = UIEdgeInsets(top: 32, left: 0, bottom: 20, right: 0)

                private static func iPad(
                    size: CGSize,
                    horizontalSizeClass: UIUserInterfaceSizeClass,
                    safeArea: UIEdgeInsets = modernIPadSafeArea
                ) -> ViewImageConfig {
                    .init(
                        safeArea: safeArea,
                        size: size,
                        traits: .merging([
                            .init(horizontalSizeClass: horizontalSizeClass),
                            .init(layoutDirection: .leftToRight),
                            .init(preferredContentSizeCategory: .large),
                            .init(verticalSizeClass: .regular),
                            .init(userInterfaceIdiom: .pad)
                        ])
                    )
                }
            #elseif os(tvOS)
                public static let tv = ViewImageConfig(
                    safeArea: .init(top: 60, left: 80, bottom: 60, right: 80),
                    size: .init(width: 1920, height: 1080),
                    traits: .init()
                )
                public static let tv4K = ViewImageConfig(
                    safeArea: .init(top: 60, left: 80, bottom: 60, right: 80),
                    size: .init(width: 1920, height: 1080),
                    traits: .init(displayScale: 2)
                )
            #endif
        }

        public extension UITraitCollection {
            #if os(iOS)
                static func iPhoneSe(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation)
                }

                static func iPhone8(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation)
                }

                static func iPhone8Plus(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation, landscapeHorizontalSizeClass: .regular)
                }

                static func iPhoneX(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation)
                }

                static func iPhoneXr(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(
                        orientation,
                        forceTouchCapability: .unavailable,
                        landscapeHorizontalSizeClass: .regular
                    )
                }

                static func iPhoneXsMax(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation, landscapeHorizontalSizeClass: .regular)
                }

                static func iPhone12(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation)
                }

                static func iPhone12ProMax(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation, landscapeHorizontalSizeClass: .regular)
                }

                static func iPhone13(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation)
                }

                static func iPhone13ProMax(_ orientation: ViewImageConfig.Orientation) -> UITraitCollection {
                    legacyIPhone(orientation, landscapeHorizontalSizeClass: .regular)
                }

                private static func legacyIPhone(
                    _ orientation: ViewImageConfig.Orientation,
                    forceTouchCapability: UIForceTouchCapability = .available,
                    landscapeHorizontalSizeClass: UIUserInterfaceSizeClass = .compact
                ) -> UITraitCollection {
                    let horizontalSizeClass: UIUserInterfaceSizeClass
                    let verticalSizeClass: UIUserInterfaceSizeClass
                    switch orientation {
                        case .landscape:
                            horizontalSizeClass = landscapeHorizontalSizeClass
                            verticalSizeClass = .compact
                        case .portrait:
                            horizontalSizeClass = .compact
                            verticalSizeClass = .regular
                    }
                    return .merging([
                        .init(forceTouchCapability: forceTouchCapability),
                        .init(horizontalSizeClass: horizontalSizeClass),
                        .init(layoutDirection: .leftToRight),
                        .init(preferredContentSizeCategory: .medium),
                        .init(userInterfaceIdiom: .phone),
                        .init(verticalSizeClass: verticalSizeClass)
                    ])
                }

                static let iPadMini = iPad
                static let iPadMini_Compact_SplitView = iPadCompactSplitView
                static let iPad9_7 = iPad
                static let iPad9_7_Compact_SplitView = iPadCompactSplitView
                static let iPad10_2 = iPad
                static let iPad10_2_Compact_SplitView = iPadCompactSplitView
                static let iPadPro10_5 = iPad
                static let iPadPro10_5_Compact_SplitView = iPadCompactSplitView
                static let iPadPro11 = iPad
                static let iPadPro11_Compact_SplitView = iPadCompactSplitView
                static let iPadPro12_9 = iPad
                static let iPadPro12_9_Compact_SplitView = iPadCompactSplitView

                private static let iPad = UITraitCollection.merging(
                    [
                        //      .init(displayScale: 2),
                        .init(horizontalSizeClass: .regular),
                        .init(verticalSizeClass: .regular),
                        .init(userInterfaceIdiom: .pad)
                    ]
                )

                private static let iPadCompactSplitView = UITraitCollection.merging(
                    [
                        .init(horizontalSizeClass: .compact),
                        .init(verticalSizeClass: .regular),
                        .init(userInterfaceIdiom: .pad)
                    ]
                )
            #elseif os(tvOS)
                // No tvOS trait collection overrides.
            #endif
        }
    #endif

    @MainActor func addImagesForRenderedViews(_ view: View) -> [Async<View>] {
        #if os(iOS)
            // Preserve hierarchy while special views render in a temporary window.
            let frame = view.frame
            let superview = view.superview
            let index = superview?.subviews.firstIndex(of: view)
        #endif
        return view.snapshot
            .map { async in
                [
                    Async(start: { context, completion in
                        async.start(context) { result in
                            guard !context.isCancelled else {
                                return
                            }
                            #if os(iOS)
                                if let superview, let index, view.superview !== superview {
                                    superview.insertSubview(view, at: index)
                                    view.frame = frame
                                }
                            #endif
                            completion(result.map { image in
                                let imageView = ImageView()
                                imageView.image = image
                                imageView.frame = view.frame
                                #if os(macOS)
                                    view.superview?.addSubview(imageView, positioned: .above, relativeTo: view)
                                #elseif os(iOS) || os(tvOS)
                                    view.superview?.insertSubview(imageView, aboveSubview: view)
                                #endif
                                return imageView
                            })
                        }
                    })
                ]
            }
            ?? view.subviews.flatMap(addImagesForRenderedViews)
    }

    @MainActor extension View {
        var snapshot: Async<Image>? {
            @MainActor func inWindow<T>(_ perform: @escaping @MainActor () -> T) -> T {
                #if os(macOS)
                    return withScaledWindow(self, perform: perform)
                #else
                    #if os(iOS)
                        let window = WindowWithoutSafeArea()
                        window.addSubview(self)
                    #endif
                    return perform()
                #endif
            }
            if let scnView = self as? SCNView {
                return Async(value: inWindow { scnView.snapshot() })
            } else if let skView = self as? SKView {
                let cgImage = inWindow { skView.scene.flatMap { skView.texture(from: $0) }?.cgImage() }
                return Async(catching: {
                    guard let cgImage else {
                        throw SnapshotError("Could not render an SKView. Make sure that it presents a scene.")
                    }
                    #if os(macOS)
                        return Image(cgImage: cgImage, size: skView.bounds.size)
                    #elseif os(iOS) || os(tvOS)
                        return Image(cgImage: cgImage)
                    #endif
                })
            }
            #if os(iOS) || os(macOS)
                if let wkWebView = self as? WKWebView {
                    return Async<Image>(start: { context, completion in
                        let work: @MainActor @Sendable () -> Void = {
                            guard !context.isCancelled else {
                                return
                            }
                            inWindow {
                                guard wkWebView.frame.width != 0, wkWebView.frame.height != 0 else {
                                    completion(.success(Image()))
                                    return
                                }
                                let configuration = WKSnapshotConfiguration()
                                #if os(iOS)
                                    // NB: A page that has just loaded isn't laid out yet, and may still scale to fit the view.
                                    configuration.afterScreenUpdates = true
                                #else
                                    configuration.afterScreenUpdates = false
                                #endif
                                wkWebView.takeSnapshot(with: configuration) { image, error in
                                    guard let image else {
                                        completion(.failure(error ?? SnapshotError("WKWebView snapshot did not return an image.")))
                                        return
                                    }
                                    completion(.success(image))
                                }
                            }
                        }

                        if wkWebView.isLoading {
                            _ = WebViewLoadObserver(webView: wkWebView, work: work)
                        } else {
                            work()
                        }
                    })
                }
            #endif
            return nil
        }

        #if os(iOS) || os(tvOS)
            func asImage() -> Image {
                let renderer = UIGraphicsImageRenderer(bounds: bounds)
                return renderer.image { rendererContext in
                    layer.render(in: rendererContext.cgContext)
                }
            }
        #endif
    }

    #if os(iOS)
        /// A window that doesn't inset the content of scrolling views, such as web views, by the device's safe area.
        private final class WindowWithoutSafeArea: UIWindow {
            override var safeAreaInsets: UIEdgeInsets {
                .zero
            }
        }
    #endif

    #if os(iOS) || os(macOS)
        @MainActor private final class WebViewLoadObserver {
            private var observation: NSKeyValueObservation?

            init(webView: WKWebView, work: @escaping @MainActor @Sendable () -> Void) {
                observation = webView.observe(\.isLoading, options: [.initial, .new]) { [self] _, change in
                    guard change.newValue == false else {
                        return
                    }
                    if #available(iOS 26.0, macOS 26.0, *) {
                        Task.immediate { @MainActor [self] in
                            finish(work: work)
                        }
                    } else {
                        Task { @MainActor [self] in
                            finish(work: work)
                        }
                    }
                }
            }

            private func finish(work: @MainActor @Sendable () -> Void) {
                guard let observation else {
                    return
                }
                self.observation = nil
                observation.invalidate()
                work()
            }
        }
    #endif

    #if os(iOS) || os(tvOS)
        @MainActor extension UIApplication {
            static var sharedIfAvailable: UIApplication? {
                let sharedSelector = NSSelectorFromString("sharedApplication")
                guard UIApplication.responds(to: sharedSelector), let shared = UIApplication.perform(sharedSelector) else {
                    return nil
                }
                guard let application = shared.takeUnretainedValue() as? UIApplication else {
                    fatalError("sharedApplication did not return UIApplication.")
                }
                return application
            }
        }

        @MainActor func prepareView(
            config: ViewImageConfig,
            drawHierarchyInKeyWindow: Bool,
            traits: UITraitCollection,
            view: UIView,
            viewController: UIViewController
        ) throws -> @MainActor () -> Void {
            let keyWindow = drawHierarchyInKeyWindow ? getKeyWindow() : nil
            guard !drawHierarchyInKeyWindow || keyWindow != nil else {
                throw SnapshotError("'drawHierarchyInKeyWindow' requires tests to be run in a host application.")
            }
            let size = config.size ?? viewController.view.frame.size
            view.frame.size = size
            if view != viewController.view {
                viewController.view.bounds = view.bounds
                viewController.view.addSubview(view)
            }
            let traits = UITraitCollection.merging([config.traits, traits])
            let window: UIWindow
            let dispose: @MainActor () -> Void
            if let keyWindow {
                window = keyWindow
                let restoreWindow = keyWindowState.change {
                    let originalFrame = keyWindow.frame
                    let originalRootViewController = keyWindow.rootViewController
                    return {
                        keyWindow.rootViewController = originalRootViewController
                        keyWindow.frame = originalFrame
                    }
                }
                window.frame.size = size
                let removeViewController = addViewController(
                    traits: traits,
                    viewController: viewController,
                    to: window,
                    safeArea: config.safeArea
                )
                dispose = {
                    removeViewController()
                    restoreWindow()
                }
            } else {
                window = Window(
                    config: .init(safeArea: config.safeArea, size: config.size ?? size, traits: traits),
                    viewController: viewController
                )
                dispose = addViewController(
                    traits: traits,
                    viewController: viewController,
                    to: window,
                    safeArea: window.safeAreaInsets
                )
            }

            if size.width == 0 || size.height == 0 {
                // Try to call sizeToFit() if the view still has invalid size
                view.sizeToFit()
                view.setNeedsLayout()
                view.layoutIfNeeded()
            }

            return dispose
        }

        @MainActor func snapshotView(
            config: ViewImageConfig,
            drawHierarchyInKeyWindow: Bool,
            traits: UITraitCollection,
            view: UIView,
            viewController: UIViewController,
            settlingDelay: TimeInterval = 0,
            prepare: (@MainActor @Sendable () -> Void)? = nil
        )
            -> Async<UIImage> {
            let settling = SnapshotTestingConfiguration.resolvedSettling
            let initialFrame = view.frame
            let animations = AnimationSuspension(SnapshotTestingConfiguration.resolvedAnimations, in: view.layer)
            let dispose: @MainActor () -> Void
            do {
                dispose = try prepareView(
                    config: config,
                    drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                    traits: traits,
                    view: view,
                    viewController: viewController
                )
            } catch {
                animations.restore()
                return Async(catching: { throw error })
            }
            // NB: Avoid key-window safe area influence.
            if drawHierarchyInKeyWindow, config.safeArea == .zero {
                let directionalLayoutMargins = view.directionalLayoutMargins
                view.frame.origin = .init(x: offscreen, y: offscreen)
                view.directionalLayoutMargins = directionalLayoutMargins
            }

            // NB: A snapshot can still be cancelled after it is taken, while a later step is pending.
            var isRestored = false
            let restore: @MainActor @Sendable () -> Void = {
                guard !isRestored else {
                    return
                }
                isRestored = true
                dispose()
                animations.restore()
            }

            return Async(start: { context, completion in
                let finish: @MainActor @Sendable (Result<UIImage, any Error>) -> Void = { result in
                    restore()
                    completion(result)
                }
                context.onCancel {
                    restore()
                    view.frame = initialFrame
                }
                let takeSnapshot: @MainActor @Sendable () -> Void = {
                    guard !context.isCancelled else {
                        return
                    }
                    prepare?()
                    if let snapshot = view.snapshot {
                        snapshot.start(context) { result in
                            guard !context.isCancelled else {
                                return
                            }
                            finish(result)
                        }
                    } else {
                        addImagesForRenderedViews(view).sequence().start(context) { result in
                            let views: [View]
                            switch result {
                                case let .success(renderedViews):
                                    views = renderedViews
                                case let .failure(error):
                                    finish(.failure(error))
                                    view.frame = initialFrame
                                    return
                            }
                            let render: @MainActor @Sendable () -> UIImage = {
                                animations.prepareForRendering()
                                return renderer(bounds: view.bounds, for: traits).image { ctx in
                                    if drawHierarchyInKeyWindow {
                                        view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
                                    } else if animations.rendersPresentation {
                                        // NB: Commit pending changes so the presentation layer reflects them.
                                        CATransaction.flush()
                                        (view.layer.presentation() ?? view.layer).render(in: ctx.cgContext)
                                    } else {
                                        view.layer.render(in: ctx.cgContext)
                                    }
                                }
                            }
                            context.onCancel { views.forEach { $0.removeFromSuperview() } }
                            renderSettled(settling, in: context, render: render) { image in
                                finish(.success(image))
                                views.forEach { $0.removeFromSuperview() }
                                view.frame = initialFrame
                            }
                        }
                    }
                }

                if settlingDelay > 0 {
                    waitInSteps(for: settlingDelay, on: .main) { _ in takeSnapshot() }
                } else {
                    takeSnapshot()
                }
            })
        }

        /// Renders an image once, or until it stops changing when `settling` asks for it.
        @MainActor private func renderSettled(
            _ settling: SnapshotTestingConfiguration.Settling,
            in context: SnapshotContext,
            render: @escaping @MainActor @Sendable () -> UIImage,
            completion: @escaping @MainActor @Sendable (UIImage) -> Void
        ) {
            let image = render()
            guard case let .untilStable(quietPeriod, timeout) = settling else {
                completion(image)
                return
            }
            renderUntilStable(
                after: image,
                time: WaitedTime(),
                unchangedSince: 0,
                quietPeriod: quietPeriod,
                timeout: timeout,
                context: context,
                render: render,
                completion: completion
            )
        }

        @MainActor private func renderUntilStable(
            after previous: UIImage,
            time: WaitedTime,
            unchangedSince: TimeInterval,
            quietPeriod: TimeInterval,
            timeout: TimeInterval,
            context: SnapshotContext,
            render: @escaping @MainActor @Sendable () -> UIImage,
            completion: @escaping @MainActor @Sendable (UIImage) -> Void
        ) {
            var time = time
            guard let step = time.nextStep(of: timeout) else {
                completion(previous)
                return
            }
            waitForStep(step, on: .main) { [time] in
                guard !context.isCancelled else {
                    return
                }
                let image = render()
                let unchangedSince = image.hasSamePixels(as: previous) ? unchangedSince : time.seconds
                if time.seconds - unchangedSince >= quietPeriod {
                    completion(image)
                } else {
                    renderUntilStable(
                        after: image,
                        time: time,
                        unchangedSince: unchangedSince,
                        quietPeriod: quietPeriod,
                        timeout: timeout,
                        context: context,
                        render: render,
                        completion: completion
                    )
                }
            }
        }

        private extension UIImage {
            func hasSamePixels(as other: UIImage) -> Bool {
                guard let data = cgImage?.dataProvider?.data,
                      let otherData = other.cgImage?.dataProvider?.data else {
                    return false
                }
                return (data as Data) == (otherData as Data)
            }
        }

        /// Global state that snapshots change while they are taken.
        ///
        /// A synchronous snapshot can start and end while an asynchronous one is suspended, in any
        /// order. The state is therefore saved by the first snapshot to change it, and restored when no
        /// snapshot uses it anymore.
        @MainActor private final class SharedState {
            private var changes = 0
            private var restore: (@MainActor () -> Void)?

            /// - Parameter save: Reads the current state, and returns a closure that restores it.
            /// - Returns: A closure to call once the snapshot no longer needs its change.
            func change(saving save: () -> @MainActor () -> Void) -> @MainActor () -> Void {
                if changes == 0 {
                    restore = save()
                }
                changes += 1
                return {
                    self.changes -= 1
                    if self.changes == 0 {
                        self.restore?()
                        self.restore = nil
                    }
                }
            }
        }

        @MainActor private let animationsEnabledState = SharedState()
        @MainActor private let keyWindowState = SharedState()

        /// Applies ``SnapshotTestingConfiguration/Animations-swift.enum`` to a view's layer tree while
        /// it is snapshotted.
        @MainActor private final class AnimationSuspension {
            private let animations: SnapshotTestingConfiguration.Animations
            private let layer: CALayer
            private let speed: Float
            private let timeOffset: CFTimeInterval
            private let restoreAnimationsEnabled: @MainActor () -> Void

            /// Suspends animations before the view is hosted, so animations that start when it appears
            /// are affected.
            init(_ animations: SnapshotTestingConfiguration.Animations, in layer: CALayer) {
                self.animations = animations
                self.layer = layer
                self.restoreAnimationsEnabled = animationsEnabledState.change {
                    let areAnimationsEnabled = UIView.areAnimationsEnabled
                    return { UIView.setAnimationsEnabled(areAnimationsEnabled) }
                }
                self.speed = layer.speed
                self.timeOffset = layer.timeOffset
                switch animations {
                    case .disabled:
                        UIView.setAnimationsEnabled(false)
                    case .enabled:
                        break
                    case .frozen:
                        // NB: Animations added to a stopped layer begin at its current time offset.
                        layer.speed = 0
                }
            }

            /// Whether rendering must draw the presentation layer, which reflects frozen animations,
            /// instead of the model layer.
            var rendersPresentation: Bool {
                if case .frozen = animations {
                    return true
                }
                return false
            }

            func prepareForRendering() {
                switch animations {
                    case .disabled:
                        removeAllAnimations(from: layer)
                    case .enabled:
                        break
                    case let .frozen(at: time):
                        // NB: Commit pending animations first, because they begin when committed.
                        CATransaction.flush()
                        layer.timeOffset = timeOffset + time
                }
            }

            func restore() {
                restoreAnimationsEnabled()
                layer.speed = speed
                layer.timeOffset = timeOffset
            }

            private func removeAllAnimations(from layer: CALayer) {
                layer.removeAllAnimations()
                layer.sublayers?.forEach(removeAllAnimations(from:))
            }
        }

        private let offscreen: CGFloat = 10000

        @MainActor func renderer(bounds: CGRect, for traits: UITraitCollection) -> UIGraphicsImageRenderer {
            let format = UIGraphicsImageRendererFormat(
                for: .merging([traits, .init(displayGamut: .SRGB)])
            )
            format.preferredRange = .standard
            return UIGraphicsImageRenderer(bounds: bounds, format: format)
        }

        @MainActor func addChild(_ child: UIViewController, to parent: UIViewController, traits: UITraitCollection) {
            parent.addChild(child)
            parent.setOverrideTraitCollection(traits, forChild: child)
            child.didMove(toParent: parent)
        }

        /// Hosts `viewController` as the child of a temporary root view controller of `window`.
        ///
        /// - Parameter safeArea: The safe area to give the hosted view controller instead of the
        ///   window's own safe area, or `nil` to keep the window's.
        @MainActor func addViewController(
            traits: UITraitCollection,
            viewController: UIViewController,
            to window: UIWindow,
            safeArea: UIEdgeInsets? = nil
        ) -> @MainActor () -> Void {
            let originalRootViewController = window.rootViewController
            let rootViewController = RootViewController()
            rootViewController.view.backgroundColor = .clear
            rootViewController.view.frame = window.bounds
            rootViewController.view.translatesAutoresizingMaskIntoConstraints =
                viewController.view.translatesAutoresizingMaskIntoConstraints
            rootViewController.preferredContentSize = rootViewController.view.frame.size
            viewController.view.frame = window.bounds
            rootViewController.view.addSubview(viewController.view)
            if viewController.view.translatesAutoresizingMaskIntoConstraints {
                viewController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            } else {
                NSLayoutConstraint.activate([
                    viewController.view.topAnchor.constraint(equalTo: rootViewController.view.topAnchor),
                    viewController.view.bottomAnchor.constraint(equalTo: rootViewController.view.bottomAnchor),
                    viewController.view.leadingAnchor.constraint(equalTo: rootViewController.view.leadingAnchor),
                    viewController.view.trailingAnchor.constraint(equalTo: rootViewController.view.trailingAnchor)
                ])
            }
            addChild(viewController, to: rootViewController, traits: traits)

            window.rootViewController = rootViewController
            if let safeArea {
                // NB: In a host app, views get the device's safe area, even in a window that overrides
                //     `safeAreaInsets`. Offset what the view gets to the requested safe area.
                let hostSafeArea = rootViewController.view.safeAreaInsets
                rootViewController.additionalSafeAreaInsets = UIEdgeInsets(
                    top: safeArea.top - hostSafeArea.top,
                    left: safeArea.left - hostSafeArea.left,
                    bottom: safeArea.bottom - hostSafeArea.bottom,
                    right: safeArea.right - hostSafeArea.right
                )
            }

            // NB: Lay out between the appearance callbacks, like UIKit does, so that child view
            //     controllers created during layout (e.g. a SwiftUI `NavigationStack`) also appear.
            viewController.beginAppearanceTransition(true, animated: false)

            rootViewController.view.setNeedsLayout()
            rootViewController.view.layoutIfNeeded()

            viewController.view.setNeedsLayout()
            viewController.view.layoutIfNeeded()

            viewController.endAppearanceTransition()

            return {
                viewController.beginAppearanceTransition(false, animated: false)
                viewController.willMove(toParent: nil)
                viewController.view.removeFromSuperview()
                viewController.removeFromParent()
                viewController.didMove(toParent: nil)
                viewController.endAppearanceTransition()
                // NB: An overlapping snapshot may have replaced the root view controller since.
                if window.rootViewController === rootViewController {
                    window.rootViewController = originalRootViewController
                }
            }
        }

        @MainActor private func getKeyWindow() -> UIWindow? {
            UIApplication.sharedIfAvailable?.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .filter { $0.activationState == .foregroundActive }
                .flatMap(\.windows)
                .first { $0.isKeyWindow }
        }

        @MainActor private final class Window: UIWindow {
            var config: ViewImageConfig

            init(config: ViewImageConfig, viewController: UIViewController) {
                let size = config.size ?? viewController.view.bounds.size
                self.config = config
                if let windowScene = getKeyWindow()?.windowScene {
                    super.init(windowScene: windowScene)
                    self.frame = .init(origin: .zero, size: size)
                } else {
                    super.init(frame: .init(origin: .zero, size: size))
                }

                // NB: Safe area renders inaccurately for UI{Navigation,TabBar}Controller.
                // Fixes welcome!
                if viewController is UINavigationController {
                    self.frame.size.height -= self.config.safeArea.top
                    self.config.safeArea.top = 0
                } else if let viewController = viewController as? UITabBarController {
                    self.frame.size.height -= self.config.safeArea.bottom
                    self.config.safeArea.bottom = 0
                    if viewController.selectedViewController is UINavigationController {
                        self.frame.size.height -= self.config.safeArea.top
                        self.config.safeArea.top = 0
                    }
                }
                // NB: UIKit rotates a window with the size of the rotated screen, unless it is somewhere else.
                if frame.size == CGSize(width: screen.bounds.height, height: screen.bounds.width) {
                    frame.origin.x = 1
                }
                self.isHidden = false
            }

            required init?(coder aDecoder: NSCoder) {
                fatalError("init(coder:) has not been implemented")
            }

            @available(iOS 11.0, *) override var safeAreaInsets: UIEdgeInsets {
                #if os(iOS)
                    let removeTopInset =
                        self.config.safeArea == .init(top: 20, left: 0, bottom: 0, right: 0)
                            && self.rootViewController?.prefersStatusBarHidden ?? false
                    if removeTopInset {
                        return .zero
                    }
                #endif
                return self.config.safeArea
            }
        }

        @MainActor private final class RootViewController: UIViewController {
            override var shouldAutomaticallyForwardAppearanceMethods: Bool {
                false
            }
        }
    #endif

    #if os(macOS)
        import Cocoa

        @MainActor private final class ScaledWindow: NSWindow {
            override var backingScaleFactor: CGFloat {
                2
            }
        }

        @MainActor func withScaledWindow<T>(
            _ view: NSView,
            perform: @escaping @MainActor () -> T
        ) -> T {
            let superview = view.superview
            defer { superview?.addSubview(view) }
            let window = ScaledWindow()
            window.contentView = NSView()
            window.contentView?.addSubview(view)
            window.makeKey()
            return perform()
        }
    #endif
#endif

@MainActor
extension Array {
    /// Runs every operation, and completes with all values or with the first failure.
    func sequence<A>() -> Async<[A]> where Element == Async<A> {
        guard !self.isEmpty else {
            return Async(value: [])
        }
        return Async<[A]>(start: { context, completion in
            var results = [Result<A, any Error>?](repeating: nil, count: self.count)
            for (idx, async) in zip(self.indices, self) {
                async.start(context) {
                    results[idx] = $0
                    let finished = results.compactMap(\.self)
                    if finished.count == self.count {
                        completion(Result { try finished.map { try $0.get() } })
                    }
                }
            }
        })
    }
}
