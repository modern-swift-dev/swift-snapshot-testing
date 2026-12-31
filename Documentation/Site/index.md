---
title: "SnapshotTesting"
description: "Compare views, JSON, requests, and other values with a reference that the first test run records."
---

<a id="catch-changes-your-assertions-cannot-see"></a>

Some results are hard to describe in an assertion. A screen has thousands of pixels, and a JSON body has many fields. If a test checks a few of them, a change in the others stays hidden. If it checks all of them, the test is long, and every change means editing it by hand.

SnapshotTesting turns the whole result into an image or a text and saves it in a file, the reference. The first run records the reference, and you review it once. Every later run compares the new result with it, and shows you the difference when they don't match.

<a id="start-with-the-test-you-already-wanted-to-write"></a>

```swift title="ProfileCardTests.swift"
@testable import MyFeature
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

Here someone changed the layout of the card by accident. The test fails, and attaches these images to its result:

<a id="see-the-change-keep-the-proof"></a>

| Reference | New snapshot | Difference |
| --- | --- | --- |
| ![A profile card. The name Blob and the text Online now start at the same left edge.](documentation/reading-failures/reference.png) | ![The same card, but the name Blob is now centered above the text Online now.](documentation/reading-failures/failure.png) | ![A black image. Only the old and the new position of the name Blob are light.](documentation/reading-failures/difference.png) |

An image is one kind of snapshot. Text works in the same way: [JSON, URL requests, view hierarchies](/docs/swift-snapshot-testing/documentation/text-snapshots/), or a [readable dump of any value](/docs/swift-snapshot-testing/documentation/custom-dumps/).

## When not to use it

- **The expected value is short.** `#expect(total == 42)` says what is right. A snapshot only says that nothing changed.
- **The result is different in every run**, because it contains the current date or a random identifier. Pass fixed values to the code first.
- **Nobody reviews the references.** A wrong reference makes a wrong result pass.
- **Your team can't agree on one simulator.** An image depends on the system that drew it. Use a text snapshot there, or [allow small differences](/docs/swift-snapshot-testing/documentation/stable-images/#allow-small-differences).

## Compared with plain assertions

`#expect` in Swift Testing and `XCTAssertEqual` in XCTest compare two values that your test already has.

| | `#expect` and `XCTAssertEqual` | SnapshotTesting |
| --- | --- | --- |
| Expected value | You write it in the test | The first run records it, and you review it |
| A view | You check its properties one by one | You compare what it looks like |
| A failure | Shows the two values | Shows the lines or the pixels that changed |
| An intended change | You edit every expected value | You [record again](/docs/swift-snapshot-testing/documentation/recording-snapshots/) and review the changed files |
| Another system version | Has no effect | Can change images |
| Setup | None | A package, and reference files in your repository |

<a id="built-on-point-frees-original-snapshottesting"></a>

## Compared with the Point-Free package

SnapshotTesting is a fork of [the original by Point-Free](https://github.com/pointfreeco/swift-snapshot-testing). The assertions and strategies have the same names.

| | Point-Free | This package |
| --- | --- | --- |
| Images of SwiftUI views | iOS and tvOS | Also macOS and watchOS |
| Animations in images | Up to the test | [Off, or frozen at a time](/docs/swift-snapshot-testing/documentation/stable-images/#stop-animations) |
| Language, time zone, and calendar of SwiftUI views | Those of the simulator | [Fixed](/docs/swift-snapshot-testing/documentation/stable-images/#fix-the-language-and-the-time-zone), unless you choose others |
| SwiftUI previews | You repeat their views in tests | [Tests use the same list](/docs/swift-snapshot-testing/documentation/swiftui-previews/) |
| Swift 5 language mode and older systems | Supported by the package | Your targets can use Swift 5, but the package needs newer tools and systems |

[Move from the Point-Free package](/docs/swift-snapshot-testing/documentation/moving-from-point-free/) explains the change.

<a id="latest-stable-release"></a>
<a id="swift-64-apple-platforms-and-linux"></a>

## Next steps

- [Get started](/docs/swift-snapshot-testing/documentation/getting-started/): add the package, and record a first reference.
- [How a snapshot test works](/docs/swift-snapshot-testing/documentation/how-snapshots-work/): strategies, references, and what to commit.
- [Test views and view controllers](/docs/swift-snapshot-testing/documentation/testing-views/): choose a size, a device, and traits.
- [Record and update references](/docs/swift-snapshot-testing/documentation/recording-snapshots/): the task you will do most.
