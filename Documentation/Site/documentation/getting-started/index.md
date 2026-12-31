---
title: "Getting started"
description: "Add SnapshotTesting to a test target, record a first reference, and compare with it."
group: Start
---

<a id="a-snapshot-test-in-a-few-minutes"></a>

# Getting started

Add the package to your tests, record the image of a SwiftUI view, and compare the next run with it.

<a id="install-the-package"></a>

## Installation

### In a Swift package

Add the package to your dependencies, and `SnapshotTesting` to your test target:

```swift title="Package.swift"
dependencies: [
    .package(
        url: "https://github.com/modern-swift-dev/swift-snapshot-testing",
        from: "{{version}}"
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

The references are saved in `__Snapshots__`. Without `exclude`, Swift Package Manager warns that it doesn't know these files. Until your first test has created the folder, it warns that the folder is missing instead.

### In an Xcode project

1. Select **File > Add Package Dependencies…**.
2. Enter `https://github.com/modern-swift-dev/swift-snapshot-testing`.
3. In the last dialog, choose your **test target** in the **Add to Target** column of SnapshotTesting. Xcode suggests the app target, which is wrong: the library needs XCTest, and an app doesn't have it.

For more test targets, link the library in the build phases of each one.

<a id="write-the-assertion"></a>

## Write a first test

This is the view:

```swift title="ProfileCard.swift"
import SwiftUI

struct ProfileCard: View {
    let name: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.blue)
            VStack(alignment: .leading) {
                Text(name).font(.title.bold())
                Text("Online now").foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .background(Color(white: 0.93))
    }
}
```

The test passes it to `assertSnapshot`, with the strategy `.image`. A strategy says how to turn the value into something that can be compared. Assertions run on the main actor.

```swift title="ProfileCardTests.swift"
@testable import MyFeature
import SnapshotTesting
import Testing

@MainActor
struct ProfileCardTests {
    @Test func profileCard() {
        assertSnapshot(of: ProfileCard(name: "Blob"), as: .image)
    }
}
```

<a id="record-then-compare"></a>

## Record the reference

Run the test. It fails, because there is nothing to compare with yet:

```text
No reference was found on disk. Automatically recorded snapshot: …

open "file:///…/MyFeatureTests/__Snapshots__/ProfileCardTests/profileCard.1.png"

Re-run "profileCard" to assert against the newly-recorded snapshot.
```

Open the file, and check that the view looks right:

![The recorded profile card: a blue person symbol, the name Blob in bold, and the text Online now below it](../reading-failures/reference.png)

Then commit the file with the test. It is now the expected result.

## Compare with it

Run the test again. It takes a new snapshot, compares it with the reference, and passes.

Now remove `alignment: .leading` from the view, and run the test once more. It fails, and shows what changed. [Read a failed snapshot](/docs/swift-snapshot-testing/documentation/reading-failures/) explains this failure.

> Compare images on the simulator that recorded them. Another device or system version can draw the same view a little differently. See [Keep image snapshots stable](/docs/swift-snapshot-testing/documentation/stable-images/).

## Use XCTest

The same function works in a test method of an `XCTestCase`, and in other frameworks that run on XCTest, such as Quick. You don't have to inherit from a special class.

```swift title="ProfileCardTests.swift"
@testable import MyFeature
import SnapshotTesting
import XCTest

final class ProfileCardXCTests: XCTestCase {
    @MainActor
    func testProfileCard() {
        assertSnapshot(of: ProfileCard(name: "Blob"), as: .image)
    }
}
```

[Integrating with test frameworks](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/integratingwithtestframeworks/) describes the differences between the two, and what a UI test target needs.

<a id="next-explore-the-examples"></a>

## Next steps

- [How a snapshot test works](/docs/swift-snapshot-testing/documentation/how-snapshots-work/)
- [Record and update references](/docs/swift-snapshot-testing/documentation/recording-snapshots/)
- [Test views and view controllers](/docs/swift-snapshot-testing/documentation/testing-views/)
- [Test JSON, requests, and other text](/docs/swift-snapshot-testing/documentation/text-snapshots/)
