import Foundation

/// Customizes `assertSnapshot` for the duration of an operation.
///
/// Use this operation to customize how the `assertSnapshot` function behaves in a test. It is most
/// convenient to use in the context of XCTest where you can wrap `invokeTest` of an `XCTestCase`
/// subclass so that the configuration applies to every test method.
///
/// > Note: To customize tests when using Swift's native Testing library, use the
/// > ``Testing/Trait/snapshots(record:diffTool:snapshotNaming:referenceStorage:locale:timeZone:calendar:animations:settling:)``
/// > trait.
///
/// For example, to specify to put an entire test class in record mode you do the following:
///
/// ```swift
/// class FeatureTests: XCTestCase {
///   override func invokeTest() {
///     withSnapshotTesting(record: .all) {
///       super.invokeTest()
///     }
///   }
/// }
/// ```
///
/// - Parameters:
///   - record: The record mode to use while asserting snapshots.
///   - diffTool: The diff tool to use while asserting snapshots.
///   - snapshotNaming: The naming strategy for unnamed snapshots.
///   - referenceStorage: The strategy for locating snapshot references.
///   - locale: The locale for SwiftUI snapshots. Defaults to `en_US_POSIX`.
///   - timeZone: The time zone for SwiftUI snapshots. Defaults to UTC.
///   - calendar: The calendar for SwiftUI snapshots. Defaults to Gregorian.
///   - animations: How image snapshots handle animations. Defaults to
///     ``SnapshotTestingConfiguration/Animations-swift.enum/disabled``.
///   - settling: When image snapshots render. Defaults to
///     ``SnapshotTestingConfiguration/Settling-swift.enum/immediately``.
///   - operation: The operation to perform.
public func withSnapshotTesting<R>(
    record: SnapshotTestingConfiguration.Record? = nil,
    diffTool: SnapshotTestingConfiguration.DiffTool? = nil,
    snapshotNaming: SnapshotTestingConfiguration.SnapshotNaming? = nil,
    referenceStorage: SnapshotTestingConfiguration.ReferenceStorage? = nil,
    locale: Locale? = nil,
    timeZone: TimeZone? = nil,
    calendar: Calendar? = nil,
    animations: SnapshotTestingConfiguration.Animations? = nil,
    settling: SnapshotTestingConfiguration.Settling? = nil,
    operation: () throws -> R
) rethrows -> R {
    try withSnapshotTesting(
        SnapshotTestingConfiguration(
            record: record,
            diffTool: diffTool,
            snapshotNaming: snapshotNaming,
            referenceStorage: referenceStorage,
            locale: locale,
            timeZone: timeZone,
            calendar: calendar,
            animations: animations,
            settling: settling
        ),
        operation: operation
    )
}

/// Customizes `assertSnapshot` for the duration of an asynchronous operation.
///
/// See the synchronous overload for more information.
public func withSnapshotTesting<R>(
    record: SnapshotTestingConfiguration.Record? = nil,
    diffTool: SnapshotTestingConfiguration.DiffTool? = nil,
    snapshotNaming: SnapshotTestingConfiguration.SnapshotNaming? = nil,
    referenceStorage: SnapshotTestingConfiguration.ReferenceStorage? = nil,
    locale: Locale? = nil,
    timeZone: TimeZone? = nil,
    calendar: Calendar? = nil,
    animations: SnapshotTestingConfiguration.Animations? = nil,
    settling: SnapshotTestingConfiguration.Settling? = nil,
    isolation: isolated any Actor? = #isolation,
    operation: () async throws -> R
) async rethrows -> R {
    try await withSnapshotTesting(
        SnapshotTestingConfiguration(
            record: record,
            diffTool: diffTool,
            snapshotNaming: snapshotNaming,
            referenceStorage: referenceStorage,
            locale: locale,
            timeZone: timeZone,
            calendar: calendar,
            animations: animations,
            settling: settling
        ),
        isolation: isolation,
        operation: operation
    )
}

/// Customizes snapshot testing for the duration of an operation.
public func withSnapshotTesting<R>(
    _ configuration: SnapshotTestingConfiguration,
    operation: () throws -> R
) rethrows -> R {
    try SnapshotTestingConfiguration.$current.withValue(configuration.resolved) {
        try operation()
    }
}

/// Customizes snapshot testing for the duration of an asynchronous operation.
public func withSnapshotTesting<R>(
    _ configuration: SnapshotTestingConfiguration,
    isolation: isolated any Actor? = #isolation,
    operation: () async throws -> R
) async rethrows -> R {
    try await SnapshotTestingConfiguration.$current.withValue(configuration.resolved) {
        try await operation()
    }
}

/// The configuration for a snapshot test.
public struct SnapshotTestingConfiguration: Sendable {
    @_spi(Internals)
    @TaskLocal public static var current: Self?

    /// The diff tool use to print helpful test failure messages.
    ///
    /// See ``DiffTool-swift.struct`` for more information.
    public var diffTool: DiffTool?

    /// The recording strategy to use while running snapshot tests.
    ///
    /// See ``Record-swift.struct`` for more information.
    public var record: Record?

    /// The naming strategy for unnamed snapshots.
    public var snapshotNaming: SnapshotNaming?

    /// The strategy for locating snapshot references.
    public var referenceStorage: ReferenceStorage?

    /// The locale for SwiftUI snapshots. Defaults to `en_US_POSIX` when unspecified.
    public var locale: Locale?

    /// The time zone for SwiftUI snapshots. Defaults to UTC when unspecified.
    public var timeZone: TimeZone?

    /// The calendar for SwiftUI snapshots. Defaults to Gregorian when unspecified.
    public var calendar: Calendar?

    /// How image snapshots handle animations. Defaults to ``Animations-swift.enum/disabled`` when
    /// unspecified.
    ///
    /// See ``Animations-swift.enum`` for more information.
    public var animations: Animations?

    /// When image snapshots render. Defaults to ``Settling-swift.enum/immediately`` when
    /// unspecified.
    ///
    /// See ``Settling-swift.enum`` for more information.
    public var settling: Settling?

    /// Creates a configuration. A `nil` argument leaves the setting unspecified, so it is inherited
    /// from an enclosing configuration or takes its default.
    ///
    /// - Parameters:
    ///   - record: The record mode.
    ///   - diffTool: The diff tool that formats failure messages.
    ///   - snapshotNaming: The naming strategy for unnamed snapshots.
    ///   - referenceStorage: The strategy for locating references.
    ///   - locale: The locale for SwiftUI snapshots.
    ///   - timeZone: The time zone for SwiftUI snapshots.
    ///   - calendar: The calendar for SwiftUI snapshots.
    ///   - animations: How image snapshots handle animations.
    ///   - settling: When image snapshots render.
    public init(
        record: Record? = nil,
        diffTool: DiffTool? = nil,
        snapshotNaming: SnapshotNaming? = nil,
        referenceStorage: ReferenceStorage? = nil,
        locale: Locale? = nil,
        timeZone: TimeZone? = nil,
        calendar: Calendar? = nil,
        animations: Animations? = nil,
        settling: Settling? = nil
    ) {
        self.animations = animations
        self.calendar = calendar
        self.diffTool = diffTool
        self.locale = locale
        self.record = record
        self.referenceStorage = referenceStorage
        self.settling = settling
        self.snapshotNaming = snapshotNaming
        self.timeZone = timeZone
    }

    /// Returns a copy configured with the given recording strategy.
    public func recording(_ record: Record?) -> Self {
        var copy = self
        copy.record = record
        return copy
    }

    /// Returns a copy configured with the given diff tool.
    public func usingDiffTool(_ diffTool: DiffTool?) -> Self {
        var copy = self
        copy.diffTool = diffTool
        return copy
    }

    /// Returns a copy configured with the given snapshot naming strategy.
    public func namingSnapshots(_ snapshotNaming: SnapshotNaming?) -> Self {
        var copy = self
        copy.snapshotNaming = snapshotNaming
        return copy
    }

    /// Returns a copy configured with the given reference storage strategy.
    public func usingReferenceStorage(_ referenceStorage: ReferenceStorage?) -> Self {
        var copy = self
        copy.referenceStorage = referenceStorage
        return copy
    }

    /// Returns a copy configured with the given locale.
    public func usingLocale(_ locale: Locale?) -> Self {
        var copy = self
        copy.locale = locale
        return copy
    }

    /// Returns a copy configured with the given time zone.
    public func usingTimeZone(_ timeZone: TimeZone?) -> Self {
        var copy = self
        copy.timeZone = timeZone
        return copy
    }

    /// Returns a copy configured with the given calendar.
    public func usingCalendar(_ calendar: Calendar?) -> Self {
        var copy = self
        copy.calendar = calendar
        return copy
    }

    /// Returns a copy configured with the given animation handling.
    public func usingAnimations(_ animations: Animations?) -> Self {
        var copy = self
        copy.animations = animations
        return copy
    }

    /// Returns a copy configured with the given settling strategy.
    public func usingSettling(_ settling: Settling?) -> Self {
        var copy = self
        copy.settling = settling
        return copy
    }

    fileprivate var resolved: Self {
        Self(
            // NB: Leave settings that no scope sets unspecified, so that the deprecated global ones still apply.
            record: record ?? Self.current?.record,
            diffTool: diffTool ?? Self.current?.diffTool,
            snapshotNaming: snapshotNaming ?? Self.current?.snapshotNaming,
            referenceStorage: referenceStorage ?? Self.current?.referenceStorage,
            locale: locale ?? Self.current?.locale,
            timeZone: timeZone ?? Self.current?.timeZone,
            calendar: calendar ?? Self.current?.calendar,
            animations: animations ?? Self.current?.animations,
            settling: settling ?? Self.current?.settling
        )
    }

    static var resolvedLocale: Locale {
        current?.locale ?? Locale(identifier: "en_US_POSIX")
    }

    static var resolvedTimeZone: TimeZone {
        current?.timeZone ?? TimeZone(identifier: "UTC") ?? .gmt
    }

    static var resolvedCalendar: Calendar {
        if let calendar = current?.calendar {
            return calendar
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = resolvedLocale
        calendar.timeZone = resolvedTimeZone
        return calendar
    }

    static var resolvedAnimations: Animations {
        current?.animations ?? .disabled
    }

    static var resolvedSettling: Settling {
        current?.settling ?? .immediately
    }

    /// How image snapshots handle animations.
    ///
    /// Animations are the most common source of flaky image snapshots: a snapshot taken while an
    /// animation runs captures whichever frame is on screen at that moment. Animations are
    /// ``disabled`` by default so that snapshots capture the final state.
    ///
    /// Animation handling applies to UIKit and SwiftUI image snapshots on iOS and tvOS, and to
    /// SwiftUI image snapshots on every platform.
    public enum Animations: Equatable, Sendable {
        /// Captures the final state of animations.
        ///
        /// UIKit animations are disabled while the view is prepared, and Core Animation animations
        /// still running when the snapshot is taken are removed so that layers render their final
        /// values. SwiftUI animations, both explicit (`withAnimation`) and implicit
        /// (`.animation(_:value:)`), are disabled.
        case disabled

        /// Leaves animations running, so snapshots capture whichever frame is on screen.
        case enabled

        /// Captures Core Animation animations, including UIKit animations, as they are the given
        /// number of seconds after they begin.
        ///
        /// Use this to snapshot an animation at specific points, or to render endless animations,
        /// like activity indicators and shimmer effects, the same way every time. SwiftUI animations
        /// cannot be frozen and are disabled instead.
        case frozen(at: TimeInterval)
    }

    /// When image snapshots render.
    public enum Settling: Equatable, Sendable {
        /// Renders once, after any settling delay.
        case immediately

        /// Renders repeatedly after any settling delay until the rendered image stays unchanged
        /// `for` the given number of seconds, then uses the last render.
        ///
        /// Use this instead of guessing a settling delay for content that changes for a short time
        /// after it appears, such as animations or asynchronously loaded content. Choose a quiet
        /// period longer than any pause before the content starts changing. If the image still
        /// changes `timeout` seconds after the first render, the last render is used. Keep the
        /// timeout shorter than the snapshot assertion's timeout.
        ///
        /// Time in which the main actor is busy, for example with rendering or with another test, counts
        /// towards neither the quiet period nor the timeout, because the content can't change then.
        ///
        /// Settling applies to UIKit and SwiftUI image snapshots on iOS and tvOS. The content of web,
        /// SceneKit and SpriteKit views is captured again for each render.
        case untilStable(for: TimeInterval = 0.25, timeout: TimeInterval = 2)
    }

    /// The filename strategy for unnamed snapshots.
    public enum SnapshotNaming: Equatable, Sendable {
        /// Appends an incrementing number to each unnamed snapshot filename.
        ///
        /// Swift Testing tests that are repeated or parameterized need the `.snapshots` trait for this.
        case numbered

        /// Uses only the test name. A test may take at most one unnamed snapshot per file format.
        case testName
    }

    /// A strategy for locating snapshot references.
    public enum ReferenceStorage: Equatable, Sendable {
        /// A location against which a reference directory is resolved.
        public enum RelativeLocation: Equatable, Sendable {
            /// Resolve the directory relative to the test target.
            case testTarget
        }

        /// Stores references in a directory resolved relative to a location.
        case directory(String, relativeTo: RelativeLocation)
    }

    /// The record mode of the snapshot test.
    ///
    /// There are 4 primary strategies for recording: ``Record-swift.struct/all``,
    /// ``Record-swift.struct/missing``, ``Record-swift.struct/never`` and
    /// ``Record-swift.struct/failed``
    public struct Record: Equatable, Sendable {
        private let storage: Storage

        /// Creates a record mode from `all`, `failed`, `missing`, or `never`. Returns `nil` for any other
        /// string.
        ///
        /// The `SNAPSHOT_TESTING_RECORD` environment variable takes the same values, in upper or lower
        /// case. Assertions that use it fail if its value is unknown.
        public init?(rawValue: String) {
            switch rawValue {
                case "all":
                    self.storage = .all
                case "failed":
                    self.storage = .failed
                case "missing":
                    self.storage = .missing
                case "never":
                    self.storage = .never
                default:
                    return nil
            }
        }

        /// Records all snapshots to disk, no matter what.
        public static let all = Self(storage: .all)

        /// Records snapshots for assertions that fail. This can be useful for tests that use precision
        /// thresholds so that passing tests do not re-record snapshots that are subtly different but
        /// still within the threshold.
        public static let failed = Self(storage: .failed)

        /// Records only the snapshots that are missing from disk.
        public static let missing = Self(storage: .missing)

        /// Does not record any snapshots. If a snapshot is missing a test failure will be raised. This
        /// option is appropriate when running tests on CI so that re-tries of tests do not
        /// surprisingly pass after snapshots are unexpectedly generated.
        public static let never = Self(storage: .never)

        private init(storage: Storage) {
            self.storage = storage
        }

        private enum Storage: Equatable, Sendable {
            case all
            case failed
            case missing
            case never
        }
    }

    /// Describes the diff command used to diff two files on disk.
    ///
    /// This type can be created with a closure that takes two arguments: the first argument is
    /// is a file path to the currently recorded snapshot on disk, and the second argument is the
    /// file path to a _failed_ snapshot that was recorded to a temporary location on disk. You can
    /// use these two file paths to construct a command that can be used to compare the two files.
    ///
    /// For example, to use ImageMagick's `compare` tool and pipe the result into Preview.app, you
    /// could create the following `DiffTool`:
    ///
    /// ```swift
    /// extension SnapshotTestingConfiguration.DiffTool {
    ///   static let compare = Self {
    ///     "compare \"\($0)\" \"\($1)\" png: | open -f -a Preview.app"
    ///   }
    /// }
    /// ```
    ///
    /// `DiffTool` also comes with two values: ``DiffTool-swift.struct/ksdiff`` for printing a
    /// command for opening [Kaleidoscope](https://kaleidoscope.app), and
    /// ``DiffTool-swift.struct/default`` for simply printing the two URLs to the test failure
    /// message.
    public struct DiffTool: Sendable, ExpressibleByStringLiteral {
        var tool: @Sendable (_ currentFilePath: String, _ failedFilePath: String) -> String

        /// Creates a diff tool from a closure.
        ///
        /// - Parameter tool: Takes the path of the reference and the path of the failed snapshot,
        ///   and returns the text to put in the failure message, usually a command to copy into a
        ///   terminal.
        public init(
            _ tool: @escaping @Sendable (_ currentFilePath: String, _ failedFilePath: String) -> String
        ) {
            self.tool = tool
        }

        /// Creates a diff tool from a command name. The failure message contains the command, the
        /// reference path, and the failed snapshot path, separated by spaces. The paths are not
        /// quoted.
        public init(stringLiteral value: StringLiteralType) {
            self.tool = { "\(value) \($0) \($1)" }
        }

        /// The [Kaleidoscope](http://kaleidoscope.app) diff tool.
        public static let ksdiff = Self {
            "ksdiff \"\($0)\" \"\($1)\""
        }

        /// The default diff tool.
        public static let `default` = Self {
            """
            @\(minus)
            "file://\($0)"
            @\(plus)
            "file://\($1)"

            To configure output for a custom diff tool, use 'withSnapshotTesting'. For example:

                withSnapshotTesting(diffTool: .ksdiff) {
                  // ...
                }
            """
        }

        /// Returns the failure message text for the two files. Nothing is run.
        public func callAsFunction(currentFilePath: String, failedFilePath: String) -> String {
            self.tool(currentFilePath, failedFilePath)
        }
    }
}

@available(
    iOS,
    deprecated: 9999,
    message: "Use '.all' instead of 'true', and '.missing' instead of 'false'."
)
@available(
    macOS,
    deprecated: 9999,
    message: "Use '.all' instead of 'true', and '.missing' instead of 'false'."
)
@available(
    tvOS,
    deprecated: 9999,
    message: "Use '.all' instead of 'true', and '.missing' instead of 'false'."
)
@available(
    watchOS,
    deprecated: 9999,
    message: "Use '.all' instead of 'true', and '.missing' instead of 'false'."
)
@available(
    visionOS,
    deprecated: 9999,
    message: "Use '.all' instead of 'true', and '.missing' instead of 'false'."
) extension SnapshotTestingConfiguration.Record: ExpressibleByBooleanLiteral {
    /// Creates ``all`` from `true` and ``missing`` from `false`.
    public init(booleanLiteral value: BooleanLiteralType) {
        self = value ? .all : .missing
    }
}

@available(
    *,
    deprecated,
    renamed: "SnapshotTestingConfiguration.DiffTool.default",
    message: "Use '.default' instead of a 'nil' value for 'diffTool'."
) extension SnapshotTestingConfiguration.DiffTool: ExpressibleByNilLiteral {
    /// Creates ``default`` from `nil`.
    public init(nilLiteral: ()) {
        self = .default
    }
}
