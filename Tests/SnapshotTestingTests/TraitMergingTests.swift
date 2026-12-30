#if os(iOS) || os(tvOS)
    import ObjectiveC
    @testable import SnapshotTesting
    import Testing
    import UIKit

    /// System traits must merge as they did with `UITraitCollection(traitsFrom:)`.
    struct TraitMergingTests {
        @Test func `every system trait merges like the deprecated call`() {
            let deprecatedCall: any TraitMerger.Type = DeprecatedMerger.self
            for trait in systemTraits {
                let collections = [UITraitCollection()] + trait.values.map { UITraitCollection(mutations: $0) }
                for (earlierIndex, earlier) in collections.enumerated() {
                    for (laterIndex, later) in collections.enumerated() {
                        let merged = UITraitCollection.merging([earlier, later])
                        let expected = deprecatedCall.merge([earlier, later])

                        #expect(
                            merged == expected,
                            "\(trait.name), value \(earlierIndex) then value \(laterIndex): \(merged) is not \(expected)"
                        )
                    }
                }
            }
        }

        /// Fails when UIKit has a trait that is neither merged above nor known to be out of reach of apps.
        @Test func `every system trait is covered`() throws {
            let image = try #require(class_getImageName(UITraitCollection.self))
            var count: UInt32 = 0
            let classNames = try #require(objc_copyClassNamesForImage(image, &count))
            defer { free(UnsafeMutableRawPointer(mutating: classNames)) }

            let traitClasses = (0 ..< Int(count))
                .map { String(cString: classNames[$0]) }
                .filter { $0.hasPrefix("UITrait") && adoptsTraitDefinition($0) }
            let covered = Set(systemTraits.map { "UITrait" + $0.name })

            #expect(!traitClasses.isEmpty)
            #expect(Set(traitClasses).subtracting(covered).subtracting(unavailableTraitClasses).sorted() == [])
        }

        private func adoptsTraitDefinition(_ className: String) -> Bool {
            guard let traitClass = objc_getClass(className) as? AnyClass else {
                return false
            }
            var count: UInt32 = 0
            guard let protocols = class_copyProtocolList(traitClass, &count) else {
                return false
            }
            return (0 ..< Int(count)).contains {
                String(cString: protocol_getName(protocols[$0])).hasSuffix("TraitDefinition")
            }
        }

        /// Traits that UIKit declares on every platform, but does not offer to apps on this one.
        private var unavailableTraitClasses: Set<String> {
            #if os(tvOS)
                privateTraitClasses.union([
                    "UITraitHDRHeadroomUsageLimit",
                    "UITraitTabAccessoryEnvironment",
                    "UITraitUserInterfaceLevel"
                ])
            #else
                privateTraitClasses
            #endif
        }

        /// Traits that UIKit declares, but does not offer to apps.
        private let privateTraitClasses: Set = [
            "UITraitAlwaysOnUpdateFidelity",
            "UITraitArtworkSubtype",
            "UITraitBacklightLuminance",
            "UITraitColorVariant",
            "UITraitDisplayCornerRadius",
            "UITraitFocusSystemState",
            "UITraitInteractionModel",
            "UITraitKeyboardAppearance",
            "UITraitPresentationSemanticContext",
            "UITraitPrimaryInteractionModel",
            "UITraitSelectionIsKey",
            "UITraitSemanticContext",
            "UITraitSplitViewControllerContext",
            "UITraitTouchLevel",
            "UITraitTypesettingLanguageAwareLineHeightRatio",
            "UITraitUserInterfaceRenderingMode",
            "UITraitVibrancy"
        ]

        /// Every public system trait, with two values other than its default.
        private var systemTraits: [SystemTrait] {
            var traits = [
                SystemTrait("UserInterfaceIdiom", { $0.userInterfaceIdiom = .pad }, { $0.userInterfaceIdiom = .phone }),
                SystemTrait("UserInterfaceStyle", { $0.userInterfaceStyle = .dark }, { $0.userInterfaceStyle = .light }),
                SystemTrait("LayoutDirection", { $0.layoutDirection = .rightToLeft }, { $0.layoutDirection = .leftToRight }),
                SystemTrait("DisplayScale", { $0.displayScale = 1.5 }, { $0.displayScale = 2.5 }),
                SystemTrait("HorizontalSizeClass", { $0.horizontalSizeClass = .regular }, { $0.horizontalSizeClass = .compact }),
                SystemTrait("VerticalSizeClass", { $0.verticalSizeClass = .regular }, { $0.verticalSizeClass = .compact }),
                SystemTrait("ForceTouchCapability", { $0.forceTouchCapability = .available }, { $0.forceTouchCapability = .unavailable }),
                SystemTrait(
                    "PreferredContentSizeCategory",
                    { $0.preferredContentSizeCategory = .accessibilityLarge },
                    { $0.preferredContentSizeCategory = .small }
                ),
                SystemTrait("DisplayGamut", { $0.displayGamut = .P3 }, { $0.displayGamut = .SRGB }),
                SystemTrait("AccessibilityContrast", { $0.accessibilityContrast = .high }, { $0.accessibilityContrast = .normal }),
                SystemTrait("LegibilityWeight", { $0.legibilityWeight = .bold }, { $0.legibilityWeight = .regular }),
                SystemTrait("ActiveAppearance", { $0.activeAppearance = .active }, { $0.activeAppearance = .inactive }),
                SystemTrait(
                    "ToolbarItemPresentationSize",
                    { $0.toolbarItemPresentationSize = .large },
                    { $0.toolbarItemPresentationSize = .small }
                ),
                SystemTrait("ImageDynamicRange", { $0.imageDynamicRange = .high }, { $0.imageDynamicRange = .standard }),
                SystemTrait("SceneCaptureState", { $0.sceneCaptureState = .active }, { $0.sceneCaptureState = .inactive }),
                SystemTrait(
                    "TypesettingLanguage",
                    { $0.typesettingLanguage = .init(identifier: "th") },
                    { $0.typesettingLanguage = .init(identifier: "ja") }
                )
            ]
            if #available(iOS 18.0, tvOS 18.0, *) {
                traits.append(SystemTrait("ListEnvironment", { $0.listEnvironment = .plain }, { $0.listEnvironment = .grouped }))
            }
            if #available(iOS 26.0, tvOS 26.0, *) {
                traits += [
                    SystemTrait(
                        "ResolvesNaturalAlignmentWithBaseWritingDirection",
                        { $0.resolvesNaturalAlignmentWithBaseWritingDirection = true },
                        { $0.resolvesNaturalAlignmentWithBaseWritingDirection = false }
                    ),
                    SystemTrait(
                        "SplitViewControllerLayoutEnvironment",
                        { $0.splitViewControllerLayoutEnvironment = .expanded },
                        { $0.splitViewControllerLayoutEnvironment = .collapsed }
                    )
                ]
                #if os(iOS)
                    traits += [
                        SystemTrait("HDRHeadroomUsageLimit", { $0.headroomUsageLimit = .active }, { $0.headroomUsageLimit = .inactive }),
                        SystemTrait(
                            "TabAccessoryEnvironment",
                            { $0.tabAccessoryEnvironment = .inline },
                            { $0.tabAccessoryEnvironment = .regular }
                        )
                    ]
                #endif
            }
            #if os(iOS)
                traits.append(SystemTrait("UserInterfaceLevel", { $0.userInterfaceLevel = .elevated }, { $0.userInterfaceLevel = .base }))
            #endif
            if #available(iOS 27.0, tvOS 27.0, *) {
                traits.append(SystemTrait(
                    "SystemPrefersReducedResourceUsage",
                    { $0.systemPrefersReducedResourceUsage = true },
                    { $0.systemPrefersReducedResourceUsage = false }
                ))
            }
            if #available(iOS 27.2, tvOS 27.2, *) {
                traits.append(SystemTrait(
                    "NavigationTitleAlignment",
                    { $0.navigationTitleAlignment = .leading },
                    { $0.navigationTitleAlignment = .center }
                ))
            }
            return traits
        }
    }

    private struct SystemTrait {
        /// The name of the trait's class, without its `UITrait` prefix.
        let name: String
        let values: [UITraitCollection.TraitMutations]

        init(
            _ name: String,
            _ first: @escaping UITraitCollection.TraitMutations,
            _ second: @escaping UITraitCollection.TraitMutations
        ) {
            self.name = name
            values = [first, second]
        }
    }

    private protocol TraitMerger {
        static func merge(_ traitCollections: [UITraitCollection]) -> UITraitCollection
    }

    /// Calls the deprecated API through a protocol, which builds without a warning.
    private enum DeprecatedMerger: TraitMerger {
        @available(iOS, deprecated: 17.0) @available(tvOS, deprecated: 17.0) static func merge(
            _ traitCollections: [UITraitCollection]
        ) -> UITraitCollection {
            UITraitCollection(traitsFrom: traitCollections)
        }
    }
#endif
