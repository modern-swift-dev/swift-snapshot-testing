#if os(iOS) || os(tvOS)
    import SnapshotTesting
    import SwiftUI
    import Testing
    import UIKit

    /// Custom traits must reach the view, whether they come from `traits:`, a preset, or both.
    ///
    /// The views paint what they read: theme 1 is red, theme 2 is green, and the accent adds blue.
    @MainActor struct CustomTraitTests {
        @Test func `traits without a preset reach a view`() async {
            let color = await color(of: ThemedView(), as: .image(size: size, traits: theme(1)))

            #expect(color == red)
        }

        @Test func `traits without a preset reach a view controller`() async {
            let color = await color(of: ThemedViewController(), as: .image(size: size, traits: theme(1)))

            #expect(color == red)
        }

        @Test func `traits without a preset reach a SwiftUI view`() async {
            let fit = await color(of: ThemedSwiftUIView(), as: .image(traits: theme(1)))
            let fixed = await color(of: ThemedSwiftUIView(), as: .image(layout: .fixed(width: 20, height: 20), traits: theme(1)))

            #expect(fit == red)
            #expect(fixed == red)
        }

        @Test func `traits reach a view controller on a preset`() async {
            let color = await color(of: ThemedViewController(), as: .image(on: preset(), traits: theme(1)))

            #expect(color == red)
        }

        @Test func `traits reach a SwiftUI view on a preset`() async {
            let color = await color(of: ThemedSwiftUIView(), as: .image(layout: .device(config: preset()), traits: theme(1)))

            #expect(color == red)
        }

        @Test func `traits of a preset reach the view`() async {
            let controller = await color(of: ThemedViewController(), as: .image(on: preset(theme: 2)))
            let swiftUI = await color(of: ThemedSwiftUIView(), as: .image(layout: .device(config: preset(theme: 2))))

            #expect(controller == green)
            #expect(swiftUI == green)
        }

        @Test func `traits win over the preset`() async {
            let controller = await color(of: ThemedViewController(), as: .image(on: preset(theme: 2), traits: theme(1)))
            let swiftUI = await color(
                of: ThemedSwiftUIView(),
                as: .image(layout: .device(config: preset(theme: 2)), traits: theme(1))
            )

            #expect(controller == red)
            #expect(swiftUI == red)
        }

        @Test func `traits keep the other custom traits of the preset`() async {
            let traits = UITraitCollection { $0[AccentTrait.self] = true }
            let color = await color(of: ThemedViewController(), as: .image(on: preset(theme: 2), traits: traits))

            #expect(color == cyan)
        }

        /// UIKit stores a trait differently depending on its value type. The view turns white when it
        /// reads every value that was set, and stays black otherwise.
        @Test func `traits of every value type reach the view`() async {
            let values: UITraitCollection.TraitMutations = {
                $0[FlagTrait.self] = true
                $0[CountTrait.self] = 7
                $0[OptionalCountTrait.self] = 8
                $0[LengthTrait.self] = 2.5
                $0[OptionalLengthTrait.self] = 3.5
                $0[FractionTrait.self] = 4.5
                $0[OptionalFractionTrait.self] = 5.5
                $0[NumberedTrait.self] = .second
                $0[TitledTrait.self] = .second
                $0[MeasuredTrait.self] = .second
                $0[WeighedTrait.self] = .second
                $0[StructTrait.self] = Pair(first: 1, second: 2)
            }
            var valuesInPreset = preset(theme: 1)
            valuesInPreset.traits = valuesInPreset.traits.modifyingTraits(values)

            // NB: The values are copied onto the preset's traits in the first case, and kept in the second.
            let inTraits = await color(
                of: ValueTypeViewController(),
                as: .image(on: preset(theme: 1), traits: UITraitCollection(mutations: values))
            )
            let inPreset = await color(of: ValueTypeViewController(), as: .image(on: valuesInPreset, traits: theme(2)))

            #expect(inTraits == [255, 255, 255])
            #expect(inPreset == [255, 255, 255])
        }

        @Test func `a SwiftUI view that fits its content is measured with the traits`() async {
            let traits = theme(1).modifyingTraits { $0.preferredContentSizeCategory = .extraSmall }

            let image = await image(of: ThemeSizedSwiftUIView(), as: .image(traits: traits))

            #expect(image.size == CGSize(width: 30, height: 20))
        }

        /// Dark style is red, a regular width adds green, and large text adds blue.
        @Test func `system traits of traits win over the preset, which keeps the others`() async {
            var config = preset()
            config.traits = config.traits.modifyingTraits {
                $0.userInterfaceStyle = .light
                $0.horizontalSizeClass = .regular
                $0.preferredContentSizeCategory = .large
            }
            let traits = UITraitCollection {
                $0.userInterfaceStyle = .dark
                $0.preferredContentSizeCategory = .small
            }

            let color = await color(of: SystemTraitView(), as: .image(layout: .device(config: config), traits: traits))

            #expect(color == [255, 255, 0])
        }

        private let size = CGSize(width: 20, height: 20)
        private let red = [255, 0, 0]
        private let green = [0, 255, 0]
        private let cyan = [0, 255, 255]

        private func theme(_ theme: Int) -> UITraitCollection {
            UITraitCollection { $0[ThemeTrait.self] = theme }
        }

        /// A built-in preset, made small so that rendering it is quick.
        private func preset(theme: Int? = nil) -> ViewImageConfig {
            #if os(iOS)
                var config = ViewImageConfig.iPhone8
            #else
                var config = ViewImageConfig.tv
            #endif
            config.safeArea = .zero
            config.size = size
            if let theme {
                config.traits = config.traits.modifyingTraits { $0[ThemeTrait.self] = theme }
            }
            return config
        }

        private func image<Value>(of value: Value, as strategy: Snapshotting<Value, UIImage>) async -> UIImage {
            await withCheckedContinuation { continuation in
                strategy.snapshot(value).run { continuation.resume(returning: $0) }
            }
        }

        /// The red, green and blue components of the center pixel.
        private func color<Value>(of value: Value, as strategy: Snapshotting<Value, UIImage>) async -> [Int] {
            let image = await image(of: value, as: strategy)
            var pixel = [UInt8](repeating: 0, count: 4)
            guard let cgImage = image.cgImage,
                  let center = cgImage.cropping(to: .init(x: cgImage.width / 2, y: cgImage.height / 2, width: 1, height: 1)),
                  let context = CGContext(
                      data: &pixel,
                      width: 1,
                      height: 1,
                      bitsPerComponent: 8,
                      bytesPerRow: 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else {
                return []
            }
            context.draw(center, in: .init(x: 0, y: 0, width: 1, height: 1))
            return pixel.prefix(3).map(Int.init)
        }
    }

    private struct ThemeTrait: UITraitDefinition {
        static let defaultValue = 0
    }

    private struct AccentTrait: UITraitDefinition {
        static let defaultValue = false
    }

    private enum Numbered: Int {
        case first
        case second
    }

    private enum Titled: String {
        case first
        case second
    }

    private struct Pair: Equatable {
        var first = 0
        var second = 0
    }

    private struct FlagTrait: UITraitDefinition {
        static let defaultValue = false
    }

    private struct CountTrait: UITraitDefinition {
        static let defaultValue = 0
    }

    private struct LengthTrait: UITraitDefinition {
        static let defaultValue: CGFloat = 0
    }

    private struct NumberedTrait: UITraitDefinition {
        static let defaultValue = Numbered.first
    }

    private struct TitledTrait: UITraitDefinition {
        static let defaultValue = Titled.first
    }

    private struct StructTrait: UITraitDefinition {
        static let defaultValue = Pair()
    }

    private enum Measured: CGFloat {
        case first = 1
        case second = 2
    }

    private enum Weighed: Double {
        case first = 1
        case second = 2
    }

    private struct OptionalCountTrait: UITraitDefinition {
        static let defaultValue: Int? = nil
    }

    private struct OptionalLengthTrait: UITraitDefinition {
        static let defaultValue: CGFloat? = nil
    }

    private struct FractionTrait: UITraitDefinition {
        static let defaultValue: Double = 0
    }

    private struct OptionalFractionTrait: UITraitDefinition {
        static let defaultValue: Double? = nil
    }

    private struct MeasuredTrait: UITraitDefinition {
        static let defaultValue = Measured.first
    }

    private struct WeighedTrait: UITraitDefinition {
        static let defaultValue = Weighed.first
    }

    private final class ValueTypeView: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            let matches = [
                traitCollection[FlagTrait.self],
                traitCollection[CountTrait.self] == 7,
                traitCollection[OptionalCountTrait.self] == 8,
                traitCollection[LengthTrait.self] == 2.5,
                traitCollection[OptionalLengthTrait.self] == 3.5,
                traitCollection[FractionTrait.self] == 4.5,
                traitCollection[OptionalFractionTrait.self] == 5.5,
                traitCollection[NumberedTrait.self] == .second,
                traitCollection[TitledTrait.self] == .second,
                traitCollection[MeasuredTrait.self] == .second,
                traitCollection[WeighedTrait.self] == .second,
                traitCollection[StructTrait.self] == Pair(first: 1, second: 2)
            ]
            backgroundColor = matches.allSatisfy(\.self) ? .white : .black
        }
    }

    private final class ValueTypeViewController: UIViewController {
        override func loadView() {
            view = ValueTypeView()
        }
    }

    private final class ThemedView: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            backgroundColor = UIColor(
                red: traitCollection[ThemeTrait.self] == 1 ? 1 : 0,
                green: traitCollection[ThemeTrait.self] == 2 ? 1 : 0,
                blue: traitCollection[AccentTrait.self] ? 1 : 0,
                alpha: 1
            )
        }
    }

    private final class ThemedViewController: UIViewController {
        override func loadView() {
            view = ThemedView()
        }
    }

    private struct ThemeKey: UITraitBridgedEnvironmentKey {
        static let defaultValue = 0

        static func read(from traitCollection: UITraitCollection) -> Int {
            traitCollection[ThemeTrait.self]
        }

        static func write(to mutableTraits: inout any UIMutableTraits, value: Int) {
            mutableTraits[ThemeTrait.self] = value
        }
    }

    private struct ThemedSwiftUIView: SwiftUI.View {
        @Environment(\.self) private var environment

        var body: some SwiftUI.View {
            Color(.sRGB, red: environment[ThemeKey.self] == 1 ? 1 : 0, green: environment[ThemeKey.self] == 2 ? 1 : 0, blue: 0)
                .frame(minWidth: 20, minHeight: 20)
        }
    }

    private struct ThemeSizedSwiftUIView: SwiftUI.View {
        @Environment(\.self) private var environment
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        var body: some SwiftUI.View {
            Color.red.frame(width: environment[ThemeKey.self] == 1 ? 30 : 10, height: dynamicTypeSize == .xSmall ? 20 : 10)
        }
    }

    private struct SystemTraitView: SwiftUI.View {
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        var body: some SwiftUI.View {
            Color(
                .sRGB,
                red: colorScheme == .dark ? 1 : 0,
                green: horizontalSizeClass == .regular ? 1 : 0,
                blue: dynamicTypeSize == .large ? 1 : 0
            )
        }
    }
#endif
