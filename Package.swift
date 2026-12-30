// swift-tools-version: 6.4

import PackageDescription

let customDumpSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("ImmutableWeakCaptures"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault")
]

let package = Package(
    name: "swift-snapshot-testing",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
        .tvOS(.v17),
        .watchOS(.v10)
    ],
    products: [
        .library(
            name: "SnapshotPreviews",
            targets: ["SnapshotPreviews"]
        ),
        .library(
            name: "SnapshotTesting",
            targets: ["SnapshotTesting"]
        ),
        .library(
            name: "InlineSnapshotTesting",
            targets: ["InlineSnapshotTesting"]
        ),
        .library(
            name: "ModernCustomDump",
            targets: ["ModernCustomDump"]
        ),
        .library(
            name: "SnapshotTestingCustomDump",
            targets: ["SnapshotTestingCustomDump"]
        )
    ],
    traits: [
        "FoundationNetworking",
        .default(enabledTraits: ["FoundationNetworking"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", exact: "1.5.0"),
        .package(url: "https://github.com/pointfreeco/swift-issue-reporting", from: "2.1.0"),
        .package(url: "https://github.com/swiftlang/swift-syntax", "509.0.0" ..< "605.0.0")
    ],
    targets: [
        .target(
            name: "SnapshotPreviews"
        ),
        .target(
            name: "SnapshotTesting",
            dependencies: ["SnapshotPreviews"]
        ),
        .testTarget(
            name: "SnapshotTestingTests",
            dependencies: [
                "SnapshotTesting",
                "SnapshotTestingCustomDump"
            ],
            exclude: [
                "__Fixtures__",
                "__Snapshots__"
            ]
        ),
        .target(
            name: "ModernCustomDump",
            dependencies: [
                .product(name: "IssueReporting", package: "swift-issue-reporting")
            ],
            swiftSettings: customDumpSwiftSettings
        ),
        .testTarget(
            name: "ModernCustomDumpTests",
            dependencies: [
                "ModernCustomDump",
                .product(name: "IssueReportingTestSupport", package: "swift-issue-reporting")
            ],
            swiftSettings: customDumpSwiftSettings
        ),
        .target(
            name: "SnapshotTestingCustomDump",
            dependencies: [
                "ModernCustomDump",
                "SnapshotTesting"
            ]
        ),
        .target(
            name: "InlineSnapshotTesting",
            dependencies: [
                "SnapshotTesting",
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "InlineSnapshotTestingTests",
            dependencies: [
                "InlineSnapshotTesting",
                "SnapshotTestingCustomDump",
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
