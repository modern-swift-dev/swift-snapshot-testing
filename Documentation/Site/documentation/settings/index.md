---
title: "Settings and environment variables"
description: "Every setting of an assertion, a scope, and a test run, with its default value."
group: Reference
order: 2
---

# Settings and environment variables

## Where to set them

| Applies to | Use |
| --- | --- |
| One assertion | `options:` with `SnapshotAssertionOptions` |
| A few assertions | `withSnapshotTesting(…) { … }` |
| A Swift Testing test or suite | The trait `.snapshots(…)` |
| An `XCTestCase` | `withSnapshotTesting` in [`invokeTest`](/docs/swift-snapshot-testing/documentation/recording-snapshots/#record-a-whole-suite) |
| A whole run | An environment variable |

The first one in this table that has a value wins. A scope inside another one keeps the settings that it doesn't change.

To use the same settings in several places, keep them in a `SnapshotTestingConfiguration`. The trait and `withSnapshotTesting` both accept one:

```swift
import SnapshotTesting
import Testing

extension SnapshotTestingConfiguration {
    static let shared = SnapshotTestingConfiguration()
        .recording(.missing)
        .usingDiffTool(.ksdiff)
        .namingSnapshots(.testName)
}

@MainActor
@Suite(.snapshots(.shared))
struct FeatureTests {
    @Test func greeting() {
        assertSnapshot(of: "Hello", as: .lines)
    }
}
```

## Settings of a scope

These are the arguments of `withSnapshotTesting` and `.snapshots`.

| Setting | Values | Default |
| --- | --- | --- |
| `record` | [`.missing`, `.failed`, `.all`, `.never`](/docs/swift-snapshot-testing/documentation/recording-snapshots/#choose-a-record-mode) | `.missing` |
| `diffTool` | `.default`, `.ksdiff`, or [your own](/docs/swift-snapshot-testing/documentation/reading-failures/#open-the-files-in-a-diff-tool) | `.default`, which prints both paths |
| `snapshotNaming` | `.numbered`, [`.testName`](/docs/swift-snapshot-testing/documentation/naming-references/#leave-out-the-number) | `.numbered` |
| `referenceStorage` | [`.directory(_:relativeTo: .testTarget)`](/docs/swift-snapshot-testing/documentation/naming-references/#keep-all-references-in-one-folder) | A `__Snapshots__` folder beside each test file |
| `locale` | Any `Locale` | `en_US_POSIX` |
| `timeZone` | Any `TimeZone` | UTC |
| `calendar` | Any `Calendar` | Gregorian, with the locale and time zone above |
| `animations` | [`.disabled`, `.enabled`, `.frozen(at:)`](/docs/swift-snapshot-testing/documentation/stable-images/#stop-animations) | `.disabled` |
| `settling` | `.immediately`, [`.untilStable(for:timeout:)`](/docs/swift-snapshot-testing/documentation/stable-images/#wait-until-the-content-stops-changing) | `.immediately` |

`locale`, `timeZone`, and `calendar` apply to images of SwiftUI views. `settling` applies to images of UIKit and SwiftUI views on iOS and tvOS. `animations` applies to these images too, and to images of SwiftUI views on every platform.

## Options of one assertion

These are the properties of `SnapshotAssertionOptions`.

| Option | Meaning | Default |
| --- | --- | --- |
| `record`, `diffTool` | As above | From the scope |
| `snapshotDirectory` | The folder of the references, used as it is | From the scope |
| `artifactsDirectory` | The folder for new snapshots that don't match | `SNAPSHOT_ARTIFACTS`, or the temporary folder |
| `timeout` | How many seconds to wait for the snapshot | 5 |

Inline assertions take `InlineSnapshotAssertionOptions`, which has `record`, `timeout`, and `syntaxDescriptor`.

## Environment variables

| Variable | Meaning |
| --- | --- |
| `SNAPSHOT_TESTING_RECORD` | The record mode: `missing`, `failed`, `all`, or `never`, in upper or lower case. Another value makes the assertions fail. |
| `SNAPSHOT_ARTIFACTS` | The folder for new snapshots that don't match. |

## Package trait

The package has one trait, `FoundationNetworking`, which is on by default. It matters only for the `ModernCustomDump` module on Linux. Without it, that module doesn't import `FoundationNetworking`, and has no special format for `NSURLRequest` and `URLRequest.NetworkServiceType`. `SnapshotTesting` always imports `FoundationNetworking` on Linux, for its `URLRequest` strategies.
