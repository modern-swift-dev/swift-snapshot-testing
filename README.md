# SnapshotTesting

SnapshotTesting compares the result of your code with a reference that the first test run records. Use it for views, JSON, URL requests, and any other value that can become an image or a text. A failure shows the pixels or the lines that changed.

**[Read the documentation](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/)** for the guides, the list of strategies, and the API reference.

> This is a fork of [pointfreeco/swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing). See [Move from the Point-Free package](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/documentation/moving-from-point-free/).

## Installation

Add the package, and add `SnapshotTesting` to your **test** target:

```swift title="Package.swift"
dependencies: [
    .package(
        url: "https://github.com/modern-swift-dev/swift-snapshot-testing",
        from: "4.0.1"
    )
],
targets: [
    .target(name: "MyFeature"),
    .testTarget(
        name: "MyFeatureTests",
        dependencies: [
            "MyFeature",
            .product(name: "SnapshotTesting", package: "swift-snapshot-testing")
        ],
        exclude: ["__Snapshots__"]
    )
]
```

For an app in an Xcode project, see [Getting started](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/documentation/getting-started/#in-an-xcode-project).

| Product | Use it for |
| --- | --- |
| `SnapshotTesting` | Assertions, and strategies for views, text, and data |
| `SnapshotPreviews` | [SwiftUI previews that are also tests](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/documentation/swiftui-previews/) |
| `InlineSnapshotTesting` | [Text snapshots in the test file](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/documentation/inline-snapshots/) |
| `SnapshotTestingCustomDump` | [Snapshots of any Swift value](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/documentation/custom-dumps/) |
| `ModernCustomDump` | Readable dumps and differences, without snapshots |

## Usage

```swift
import SnapshotTesting
import SwiftUI
import Testing

@MainActor
struct ProfileCardTests {
    @Test func profileCard() {
        assertSnapshot(of: ProfileCard(), as: .image)
    }
}
```

The first run saves the image beside the test, in `__Snapshots__/ProfileCardTests/profileCard.1.png`, and fails. Check the image, commit it, and run the test again. From now on, the test fails when the view looks different.

To replace the references after an intended change, [record them again](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/documentation/recording-snapshots/):

```sh
SNAPSHOT_TESTING_RECORD=failed swift test
```

## Requirements

Swift 6.4, and iOS 17, macOS 13, tvOS 17, watchOS 10, or newer. Text and data snapshots also work on Linux, the only platform that CI tests. Android is not tested.

Compare images on the simulator that recorded them. [Limits of image snapshots](https://modern-swift-dev.github.io/docs/swift-snapshot-testing/documentation/limits/) lists the views that Apple's frameworks draw differently in a snapshot.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

This library is available under the MIT license. See [LICENSE](LICENSE). `ModernCustomDump` was imported from [pointfreeco/swift-custom-dump](https://github.com/pointfreeco/swift-custom-dump) at commit [`924df7d`](https://github.com/pointfreeco/swift-custom-dump/commit/924df7d28207eb4f3528e0ef403d24ef3657671c).
