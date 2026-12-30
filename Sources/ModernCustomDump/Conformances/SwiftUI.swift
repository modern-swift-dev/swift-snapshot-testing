#if canImport(SwiftUI)
    public import SwiftUI

    @available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *) extension Animation: CustomDumpStringConvertible {
        /// Short names for the default ease, linear, and spring animations, such as
        /// `Animation.easeIn`. Any other animation is wrapped in `Animation(…)` around a dump of
        /// its internal value, which can differ between OS versions.
        public var customDumpDescription: String {
            switch self {
                case .easeIn:
                    return "Animation.easeIn"
                case .easeInOut:
                    return "Animation.easeInOut"
                case .easeOut:
                    return "Animation.easeOut"
                case .interactiveSpring:
                    return "Animation.interactiveSpring()"
                case .linear:
                    return "Animation.linear"
                case .spring:
                    return "Animation.spring()"
                default:
                    var tracker = ObjectTracker()
                    let base = _customDump(
                        Mirror(reflecting: self).children.first?.value as Any,
                        name: nil,
                        indent: 2,
                        isRoot: false,
                        maxDepth: .max,
                        tracker: &tracker
                    )
                    return """
                    Animation(
                    \(base)
                    )
                    """
            }
        }
    }

    @available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *) extension LocalizedStringKey: CustomDumpRepresentable {
        /// Dumps the string the key resolves to, with its arguments filled in, using the main
        /// bundle's development language, so the language of the machine makes no difference.
        /// `(Image)` and `(Text)` stand for arguments that cannot be shown, such as an image or a
        /// text with a format style.
        public var customDumpValue: Any {
            self.formatted()
        }

        private func formatted() -> String {
            let mirror = Mirror(reflecting: self)
            guard let key = mirror.descendant("key") as? String,
                  let arguments = mirror.descendant("arguments") else {
                return String(describing: self)
            }
            let format = Self.developmentBundle?.localizedString(forKey: key, value: nil, table: nil) ?? key
            // NB: Only the key of an interpolated string is a format, with `%%` for a percent sign.
            guard mirror.descendant("hasFormatting") as? Bool ?? true else {
                return format
            }
            return String(
                format: format,
                arguments: Mirror(reflecting: arguments).children.map { Self.formatArgument($0.value) }
            )
        }

        /// The strings of the main bundle in its development language, if it has a table for them.
        private static var developmentBundle: Bundle? {
            [Bundle.main.developmentLocalization, "Base"]
                .compactMap { $0.flatMap { Bundle.main.path(forResource: $0, ofType: "lproj") } }
                .first
                .flatMap(Bundle.init(path:))
        }

        /// Every argument needs a value, because the format reads them by their position.
        private static func formatArgument(_ argument: Any) -> any CVarArg {
            // `LocalizedStringKey.FormatArgument` differs depending on OS/platform.
            let mirror = Mirror(reflecting: argument)
            var (value, formatter): (Any?, Formatter?)
            if let storage = mirror.descendant("storage") {
                value = Mirror(reflecting: storage).children.first?.value
                if let pair = value as? (Any, Formatter?) {
                    (value, formatter) = pair
                } else if let pair = value.map(Mirror.init(reflecting:)), pair.displayStyle == .tuple {
                    value = pair.children.first?.value
                }
            } else {
                value = mirror.children.first?.value
                formatter = mirror.children.dropFirst().first?.value as? Formatter
            }
            guard let value else {
                return "(Text)"
            }
            return formatter?.string(for: value) ?? (value as? any CVarArg) ?? text(of: value) ?? "(Text)"
        }

        /// The text that a value adds to a string, or `nil` when it cannot be shown.
        private static func text(of value: Any) -> String? {
            switch value {
                case let value as String:
                    return value
                case let value as LocalizedStringKey:
                    return value.formatted()
                case let value as LocalizedStringResource:
                    var value = value
                    value.locale = Locale(identifier: "en_US")
                    return String(localized: value)
                case let value as AttributedString:
                    return String(value.characters)
                case is Image:
                    return "(Image)"
                case let value as Text:
                    guard let storage = Mirror(reflecting: value).descendant("storage"),
                          let content = Mirror(reflecting: storage).children.first?.value else {
                        return nil
                    }
                    if let content = content as? String {
                        return content
                    }
                    let texts = Mirror(reflecting: content).children
                        .filter { $0.label != "table" }
                        .compactMap { text(of: $0.value) }
                    return texts.isEmpty ? nil : texts.joined()
                default:
                    return nil
            }
        }
    }
#endif
