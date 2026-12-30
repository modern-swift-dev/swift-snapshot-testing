#if canImport(SwiftUI)
    import Foundation
    public import SnapshotPreviews
    import SwiftUI

    #if os(iOS) || os(tvOS)
        import UIKit

        /// A device configuration with a stable name for provider snapshot matrices.
        public struct NamedViewImageConfig: Sendable {
            /// The configuration name used in the snapshot reference file name.
            public let name: String

            /// The device configuration used to render device-layout snapshots.
            public let device: ViewImageConfig

            /// Creates a named device configuration.
            public init(name: String, device: ViewImageConfig) {
                self.name = name
                self.device = device
            }
        }

        /// Asserts that every snapshot supplied by a preview provider matches its image reference.
        ///
        /// Snapshots using the ``PreviewSnapshotLayout/device`` layout require the overload that accepts a
        /// `ViewImageConfig`. Fails if the provider has no snapshots or a preview renders nothing.
        @MainActor public func assertSnapshots(
            of provider: (some SnapshotProvider).Type,
            imageOptions: ImageSnapshotOptions = .init(),
            drawHierarchyInKeyWindow: Bool = false,
            traits: UITraitCollection = .init(),
            settlingDelay: TimeInterval = 0,
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil,
            assertionOptions: SnapshotAssertionOptions = .init(),
            fileID: StaticString = #fileID,
            file filePath: StaticString = #filePath,
            testName: String = #function,
            line: UInt = #line,
            column: UInt = #column
        ) {
            assertSnapshots(
                of: provider,
                on: nil,
                imageOptions: imageOptions,
                drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                traits: traits,
                settlingDelay: settlingDelay,
                isOpaque: isOpaque,
                prepare: prepare,
                assertionOptions: assertionOptions,
                fileID: fileID,
                file: filePath,
                testName: testName,
                line: line,
                column: column
            )
        }

        /// Asserts that every snapshot supplied by a preview provider matches its image reference.
        ///
        /// The device configuration is used by snapshots whose layout is
        /// ``PreviewSnapshotLayout/device``. Fixed and size-to-fit snapshots keep their declared layouts.
        /// Fails if the provider has no snapshots or a preview renders nothing.
        @MainActor public func assertSnapshots(
            of provider: (some SnapshotProvider).Type,
            on deviceConfig: ViewImageConfig,
            imageOptions: ImageSnapshotOptions = .init(),
            drawHierarchyInKeyWindow: Bool = false,
            traits: UITraitCollection = .init(),
            settlingDelay: TimeInterval = 0,
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil,
            assertionOptions: SnapshotAssertionOptions = .init(),
            fileID: StaticString = #fileID,
            file filePath: StaticString = #filePath,
            testName: String = #function,
            line: UInt = #line,
            column: UInt = #column
        ) {
            assertSnapshots(
                of: provider,
                on: Optional(deviceConfig),
                imageOptions: imageOptions,
                drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                traits: traits,
                settlingDelay: settlingDelay,
                isOpaque: isOpaque,
                prepare: prepare,
                assertionOptions: assertionOptions,
                fileID: fileID,
                file: filePath,
                testName: testName,
                line: line,
                column: column
            )
        }

        // swiftlint:disable:next function_parameter_count
        @MainActor private func assertSnapshots(
            of provider: (some SnapshotProvider).Type,
            on deviceConfig: ViewImageConfig?,
            imageOptions: ImageSnapshotOptions,
            drawHierarchyInKeyWindow: Bool,
            traits: UITraitCollection,
            settlingDelay: TimeInterval,
            isOpaque: Bool,
            prepare: (@MainActor @Sendable () -> Void)?,
            assertionOptions: SnapshotAssertionOptions,
            fileID: StaticString,
            file filePath: StaticString,
            testName: String,
            line: UInt,
            column: UInt
        ) {
            let snapshots = checkedSnapshots(of: provider, fileID: fileID, filePath: filePath, line: line, column: column)
            for (snapshot, name) in namedSnapshots(snapshots, of: provider) {
                guard let layout = snapshot.layout.snapshotTestingLayout(on: deviceConfig) else {
                    recordMissingDeviceConfiguration(
                        snapshot: snapshot,
                        fileID: fileID,
                        filePath: filePath,
                        line: line,
                        column: column
                    )
                    continue
                }
                assertSnapshot(
                    of: snapshot.view(),
                    as: .image(
                        options: imageOptions,
                        drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                        layout: layout,
                        traits: traits,
                        settlingDelay: settlingDelay,
                        isOpaque: isOpaque,
                        prepare: prepare
                    ).requiringContent(preview: snapshot.name, of: provider, layout: layout),
                    naming: .preview(name),
                    options: assertionOptions,
                    caller: SnapshotCaller(
                        fileID: fileID, filePath: filePath, testName: testName, line: line, column: column
                    )
                )
            }
        }

        /// Asserts every provider snapshot for every named device configuration.
        ///
        /// Snapshots are asserted in configuration-major order. Each reference file name contains the test,
        /// configuration, and snapshot names as separately sanitized segments.
        /// Fails if the provider has no snapshots or a preview renders nothing.
        @MainActor public func assertSnapshots(
            of provider: (some SnapshotProvider).Type,
            configurations: [NamedViewImageConfig],
            imageOptions: ImageSnapshotOptions = .init(),
            drawHierarchyInKeyWindow: Bool = false,
            settlingDelay: TimeInterval = 0,
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil,
            assertionOptions: SnapshotAssertionOptions = .init(),
            fileID: StaticString = #fileID,
            file filePath: StaticString = #filePath,
            testName: String = #function,
            line: UInt = #line,
            column: UInt = #column
        ) {
            let snapshots = checkedSnapshots(of: provider, fileID: fileID, filePath: filePath, line: line, column: column)
            guard validateSnapshotMatrix(
                configurations: configurations,
                snapshots: snapshots,
                testName: testName,
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            ) else {
                return
            }

            for configuration in configurations {
                for (snapshot, name) in namedSnapshots(snapshots, of: provider, on: configuration.name) {
                    guard let layout = snapshot.layout.snapshotTestingLayout(on: configuration.device) else {
                        recordMissingDeviceConfiguration(
                            snapshot: snapshot,
                            fileID: fileID,
                            filePath: filePath,
                            line: line,
                            column: column
                        )
                        continue
                    }
                    let traits = switch snapshot.layout {
                        case .device:
                            UITraitCollection()
                        case .fixed,
                             .sizeThatFits:
                            configuration.device.traits
                    }
                    assertSnapshot(
                        of: snapshot.view(),
                        as: .image(
                            options: imageOptions,
                            drawHierarchyInKeyWindow: drawHierarchyInKeyWindow,
                            layout: layout,
                            traits: traits,
                            settlingDelay: settlingDelay,
                            isOpaque: isOpaque,
                            prepare: prepare
                        ).requiringContent(preview: snapshot.name, of: provider, layout: layout),
                        naming: .preview(name),
                        options: assertionOptions,
                        caller: SnapshotCaller(
                            fileID: fileID, filePath: filePath, testName: testName, line: line, column: column
                        )
                    )
                }
            }
        }

        @MainActor extension PreviewSnapshotLayout {
            func snapshotTestingLayout(on deviceConfig: ViewImageConfig?) -> SwiftUISnapshotLayout? {
                switch self {
                    case .device:
                        deviceConfig.map(SwiftUISnapshotLayout.device(config:))
                    case let .fixed(width, height):
                        .fixed(width: width, height: height)
                    case .sizeThatFits:
                        .sizeThatFits
                }
            }
        }

        @MainActor private func validateSnapshotMatrix(
            configurations: [NamedViewImageConfig],
            snapshots: [PreviewSnapshot],
            testName: String,
            fileID: StaticString,
            filePath: StaticString,
            line: UInt,
            column: UInt
        ) -> Bool {
            // NB: `checkedSnapshots(of:)` has already recorded the failure.
            guard !snapshots.isEmpty else {
                return false
            }
            guard !configurations.isEmpty else {
                recordIssue(
                    "Snapshot configuration matrix must not be empty.",
                    fileID: fileID,
                    filePath: filePath,
                    line: line,
                    column: column
                )
                return false
            }

            let testSegment = sanitizePathComponent(testName)
            guard !testSegment.isEmpty else {
                recordIssue(
                    "Snapshot test name must contain at least one path-safe character.",
                    fileID: fileID,
                    filePath: filePath,
                    line: line,
                    column: column
                )
                return false
            }

            var configurationNames = Set<String>()
            for configuration in configurations {
                let configurationSegment = sanitizePathComponent(configuration.name)
                guard !configurationSegment.isEmpty else {
                    recordIssue(
                        "Snapshot configuration name '\(configuration.name)' must contain at least one path-safe character.",
                        fileID: fileID,
                        filePath: filePath,
                        line: line,
                        column: column
                    )
                    return false
                }
                guard configurationNames.insert(configurationSegment).inserted else {
                    recordIssue(
                        "Snapshot configuration matrix generated duplicate configuration name '\(configurationSegment)'.",
                        fileID: fileID,
                        filePath: filePath,
                        line: line,
                        column: column
                    )
                    return false
                }
                for snapshot in snapshots {
                    let snapshotSegment = sanitizePathComponent(snapshot.name)
                    guard !snapshotSegment.isEmpty else {
                        recordIssue(
                            "Snapshot name '\(snapshot.name)' must contain at least one path-safe character.",
                            fileID: fileID,
                            filePath: filePath,
                            line: line,
                            column: column
                        )
                        return false
                    }
                }
            }
            return true
        }
    #elseif os(macOS)
        import AppKit

        /// Asserts that every fixed or size-to-fit snapshot supplied by a preview provider matches its
        /// image reference. Fails if the provider has no snapshots or a preview renders nothing.
        @MainActor public func assertSnapshots(
            of provider: (some SnapshotProvider).Type,
            imageOptions: ImageSnapshotOptions = .init(),
            isOpaque: Bool = false,
            prepare: (@MainActor @Sendable () -> Void)? = nil,
            assertionOptions: SnapshotAssertionOptions = .init(),
            fileID: StaticString = #fileID,
            file filePath: StaticString = #filePath,
            testName: String = #function,
            line: UInt = #line,
            column: UInt = #column
        ) {
            let snapshots = checkedSnapshots(of: provider, fileID: fileID, filePath: filePath, line: line, column: column)
            for (snapshot, name) in namedSnapshots(snapshots, of: provider) {
                guard let layout = snapshot.layout.snapshotTestingLayout else {
                    recordUnsupportedDeviceLayout(
                        snapshot: snapshot,
                        fileID: fileID,
                        filePath: filePath,
                        line: line,
                        column: column
                    )
                    continue
                }
                assertSnapshot(
                    of: snapshot.view(),
                    as: .image(
                        options: imageOptions,
                        layout: layout,
                        isOpaque: isOpaque,
                        prepare: prepare
                    ).requiringContent(preview: snapshot.name, of: provider, layout: layout),
                    naming: .preview(name),
                    options: assertionOptions,
                    caller: SnapshotCaller(
                        fileID: fileID, filePath: filePath, testName: testName, line: line, column: column
                    )
                )
            }
        }

        @MainActor extension PreviewSnapshotLayout {
            var snapshotTestingLayout: SwiftUISnapshotLayout? {
                switch self {
                    case .device:
                        nil
                    case let .fixed(width, height):
                        .fixed(width: width, height: height)
                    case .sizeThatFits:
                        .sizeThatFits
                }
            }
        }
    #elseif os(watchOS)
        import UIKit

        /// Asserts that every fixed or size-to-fit snapshot supplied by a preview provider matches its
        /// image reference. Fails if the provider has no snapshots or a preview renders nothing.
        @MainActor public func assertSnapshots(
            of provider: (some SnapshotProvider).Type,
            imageOptions: ImageSnapshotOptions = .init(),
            isOpaque: Bool = false,
            assertionOptions: SnapshotAssertionOptions = .init(),
            fileID: StaticString = #fileID,
            file filePath: StaticString = #filePath,
            testName: String = #function,
            line: UInt = #line,
            column: UInt = #column
        ) {
            let snapshots = checkedSnapshots(of: provider, fileID: fileID, filePath: filePath, line: line, column: column)
            for (snapshot, name) in namedSnapshots(snapshots, of: provider) {
                guard let layout = snapshot.layout.snapshotTestingLayout else {
                    recordUnsupportedDeviceLayout(
                        snapshot: snapshot,
                        fileID: fileID,
                        filePath: filePath,
                        line: line,
                        column: column
                    )
                    continue
                }
                assertSnapshot(
                    of: snapshot.view(),
                    as: .image(options: imageOptions, layout: layout, isOpaque: isOpaque)
                        .requiringContent(preview: snapshot.name, of: provider, layout: layout),
                    naming: .preview(name),
                    options: assertionOptions,
                    caller: SnapshotCaller(
                        fileID: fileID, filePath: filePath, testName: testName, line: line, column: column
                    )
                )
            }
        }

        @MainActor extension PreviewSnapshotLayout {
            var snapshotTestingLayout: SwiftUISnapshotLayout? {
                switch self {
                    case .device:
                        nil
                    case let .fixed(width, height):
                        .fixed(width: width, height: height)
                    case .sizeThatFits:
                        .sizeThatFits
                }
            }
        }
    #endif

    /// Gives the snapshots of a provider names that tell them apart from every other preview.
    @MainActor private func namedSnapshots(
        _ snapshots: [PreviewSnapshot],
        of provider: (some SnapshotProvider).Type,
        on configuration: String? = nil
    ) -> [(PreviewSnapshot, PreviewSnapshotName)] {
        var counts: [String: Int] = [:]
        return snapshots.map { snapshot in
            defer { counts[snapshot.name, default: 0] += 1 }
            return (
                snapshot,
                PreviewSnapshotName(
                    provider: String(describing: provider),
                    providerID: ObjectIdentifier(provider),
                    configuration: configuration,
                    name: snapshot.name,
                    duplicates: counts[snapshot.name, default: 0]
                )
            )
        }
    }

    #if os(iOS) || os(tvOS)
        private func recordMissingDeviceConfiguration(
            snapshot: PreviewSnapshot,
            fileID: StaticString,
            filePath: StaticString,
            line: UInt,
            column: UInt
        ) {
            recordIssue(
                "Snapshot '\(snapshot.name)' uses the device layout. Pass a ViewImageConfig using the 'on:' overload.",
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
        }
    #elseif os(macOS) || os(watchOS)
        private func recordUnsupportedDeviceLayout(
            snapshot: PreviewSnapshot,
            fileID: StaticString,
            filePath: StaticString,
            line: UInt,
            column: UInt
        ) {
            recordIssue(
                "Snapshot '\(snapshot.name)' uses the device layout, which image snapshots do not support on this platform.",
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
        }
    #endif

    /// The snapshots of `provider`, after recording a failure when it has none.
    @MainActor private func checkedSnapshots(
        of provider: (some SnapshotProvider).Type,
        fileID: StaticString,
        filePath: StaticString,
        line: UInt,
        column: UInt
    ) -> [PreviewSnapshot] {
        let snapshots = provider.resolvedSnapshots
        if snapshots.isEmpty {
            recordIssue(
                "Preview provider '\(provider)' has no snapshots.",
                fileID: fileID,
                filePath: filePath,
                line: line,
                column: column
            )
        }
        return snapshots
    }

    /// Remembers whether a preview was ever laid out with a size.
    @MainActor private final class ContentProbe {
        private(set) var hasSize = false

        /// The background of a preview, which leaves its rendering unchanged.
        func observe(_ geometry: GeometryProxy) -> Color {
            if geometry.size.width > 0, geometry.size.height > 0 {
                hasSize = true
            }
            return .clear
        }
    }

    @MainActor private extension Snapshotting where Value == AnyView {
        /// Fails, instead of returning an image, when the preview renders nothing.
        ///
        /// That is when none of it is laid out with a size and it draws nothing either. The preview is
        /// observed while it is rendered, so content that depends on the traits or that appears after the
        /// view does is taken into account.
        func requiringContent(
            preview name: String,
            of provider: (some SnapshotProvider).Type,
            layout: SwiftUISnapshotLayout
        ) -> Self {
            let error = SnapshotError("Preview '\(name)' of provider '\(provider)' renders nothing.")
            let snapshot = snapshot
            let toData = diffing.toData
            var strategy = self
            strategy.snapshot = { view in
                let probe = ContentProbe()
                // NB: Without the group, iOS gives the background of a lone `EmptyView` the whole canvas.
                let observed = Group { view.background(GeometryReader { probe.observe($0) }) }
                let rendering = snapshot(AnyView(observed))
                return Async(start: { context, completion in
                    rendering.start(context) { result in
                        guard !probe.hasSize else {
                            completion(result)
                            return
                        }
                        guard case let .success(image) = result else {
                            #if os(iOS) || os(tvOS)
                                // NB: Errors, such as a missing host app, can happen before any layout.
                                completion(result)
                            #else
                                // NB: `ImageRenderer` fails without saying why when there is nothing to render.
                                completion(.failure(error))
                            #endif
                            return
                        }
                        // NB: A view that fits its content has no room to draw outside of it.
                        if case .sizeThatFits = layout {
                            completion(.failure(error))
                            return
                        }
                        // NB: In a larger canvas, a view without a size can still draw around itself. The
                        //     image then differs from the one of an empty stack.
                        snapshot(AnyView(VStack {})).start(context) { blank in
                            completion(blank.flatMap { toData(image) == toData($0) ? .failure(error) : .success(image) })
                        }
                    }
                })
            }
            return strategy
        }
    }
#else
    import SnapshotPreviews
#endif
