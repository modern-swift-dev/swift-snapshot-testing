#if os(iOS) || os(tvOS)
    import SnapshotTesting
    import Testing
    import UIKit

    struct PresetTests {
        /// Compiles only when the orientations can be arguments of a parameterized test and compared.
        @Test func `orientation types are Sendable and Hashable`() {
            func require(_: (some Sendable & Hashable).Type) {}

            require(ViewImageConfig.Orientation.self)
            require(ViewImageConfig.TabletOrientation.self)
            require(ViewImageConfig.TabletOrientation.PortraitSplits.self)
            require(ViewImageConfig.TabletOrientation.LandscapeSplits.self)
        }

        #if os(iOS)
            @Test(arguments: [
                ViewImageConfig.iPadMini.traits,
                ViewImageConfig.iPadPro11(.portrait(splitView: .oneThird)).traits,
                ViewImageConfig.iPadPro13M5.traits
            ])
            func `iPad presets fix the text size and the layout direction`(traits: UITraitCollection) {
                #expect(traits.preferredContentSizeCategory == .large)
                #expect(traits.layoutDirection == .leftToRight)
            }

            /// They are passed as `traits:` over other presets, whose text size they must keep.
            @Test(arguments: [UITraitCollection.iPadPro11, UITraitCollection.iPadPro11_Compact_SplitView])
            func `iPad trait collections leave the text size and the layout direction alone`(traits: UITraitCollection) {
                #expect(traits.preferredContentSizeCategory == .unspecified)
                #expect(traits.layoutDirection == .unspecified)
            }

            /// The iPhone 12 mini has the screen of the iPhone 13 mini.
            @Test func `iPhone 12 mini matches the screen of the device`() {
                let portrait = ViewImageConfig.iPhone12Mini
                let landscape = ViewImageConfig.iPhone12Mini(.landscape)

                #expect(portrait.size == CGSize(width: 375, height: 812))
                #expect(portrait.safeArea == UIEdgeInsets(top: 50, left: 0, bottom: 34, right: 0))
                #expect(landscape.size == CGSize(width: 812, height: 375))
                #expect(landscape.safeArea == UIEdgeInsets(top: 0, left: 50, bottom: 21, right: 50))
            }

            @Test func `iPad mini (A20 Pro) matches the screen of the device`() {
                let landscape = ViewImageConfig.iPadMiniA20Pro
                let portrait = ViewImageConfig.iPadMiniA20Pro(.portrait)

                #expect(landscape.size == CGSize(width: 1158, height: 756))
                #expect(portrait.size == CGSize(width: 756, height: 1158))
                for config in [landscape, portrait] {
                    #expect(config.safeArea == UIEdgeInsets(top: 32, left: 0, bottom: 20, right: 0))
                    #expect(config.traits.horizontalSizeClass == .regular)
                    #expect(config.traits.verticalSizeClass == .regular)
                    #expect(config.traits.userInterfaceIdiom == .pad)
                }
            }
        #endif
    }
#endif
