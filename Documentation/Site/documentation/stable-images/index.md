---
title: "Keep image snapshots stable"
description: "Use one simulator, stop animations, fix the language and time zone, and allow small differences."
group: Guides
order: 4
---

# Keep image snapshots stable

An image test can fail although nobody changed the view: on another Mac, after a system update, or once in twenty runs. This guide lists the causes, the most common first.

```swift
import SnapshotTesting
import SwiftUI
import Testing

struct ProfileView: View {
    var body: some View {
        Text(Date(timeIntervalSince1970: 0), style: .date)
    }
}
```

## Use the same simulator

Systems draw text, colors, and controls a little differently. Compare images on the simulator model and the system version that recorded them. On macOS, use the same macOS version. The device that you pass to `.image` doesn't change this. It only sets the size, the safe area, and the traits.

SnapshotTesting doesn't check the simulator, because a project can have references for several. If yours has only one, check it before the assertion:

```swift
@MainActor
func isReferenceSimulator(model: String, majorVersion: Int) -> Bool {
    let process = ProcessInfo.processInfo
    let actualModel = process.environment["SIMULATOR_MODEL_IDENTIFIER"]
    let actualVersion = process.operatingSystemVersion.majorVersion

    guard actualModel == model, actualVersion == majorVersion else {
        Issue.record("Expected \(model) on iOS \(majorVersion), not \(actualModel ?? "a device") on iOS \(actualVersion).")
        return false
    }
    return true
}

@MainActor
struct ProfileTests {
    @Test func profile() {
        guard isReferenceSimulator(model: "iPhone18,1", majorVersion: 27) else { return }
        assertSnapshot(of: ProfileView(), as: .image)
    }
}
```

After an update of Xcode or the system, run the tests before you change any code, and [record the images that differ](/docs/swift-snapshot-testing/documentation/recording-snapshots/#update-every-snapshot-that-changed).

## Stop animations

You don't have to do anything for most animations. They are off while an image is taken, so it shows the final state.

To test a moment in the middle, or an animation that never ends, freeze it at a time in seconds:

```swift
import UIKit

let indicator = UIActivityIndicatorView(style: .large)
indicator.startAnimating()

withSnapshotTesting(animations: .frozen(at: 0.25)) {
    assertSnapshot(of: indicator, as: .image)
}
```

This works for Core Animation, which includes the animations of UIKit. SwiftUI animations can't be frozen, and stay off. With `.enabled`, animations run, and the image shows whichever frame is on the screen.

## Wait until the content stops changing

Content can still move after it appears, for example when an image has loaded. On iOS and tvOS, take the image when nothing has changed for a while:

```swift
@MainActor
@Suite(.snapshots(settling: .untilStable(for: 0.25, timeout: 2)))
struct FeedTests {
    @Test func feed() {
        assertSnapshot(of: ProfileView(), as: .image)
    }
}
```

This is better than a delay, which is too short on a slow Mac and too long on a fast one. If the content still changes after the timeout, the last image is used. Keep this timeout shorter than the one of the assertion, which is 5 seconds unless you change it. For a fixed delay, pass `settlingDelay:` to `.image`.

## Fix the language and the time zone

SwiftUI views use the locale `en_US_POSIX`, UTC, and the Gregorian calendar in a snapshot, whatever the settings of the Mac are. Choose others to test them:

```swift
let canada = SnapshotTestingConfiguration()
    .usingLocale(Locale(identifier: "fr_CA"))
    .usingTimeZone(TimeZone(identifier: "America/Toronto"))

withSnapshotTesting(canada) {
    assertSnapshot(of: ProfileView(), as: .image, named: "fr-CA")
}
```

The default calendar uses this locale and time zone. If you pass your own with `usingCalendar`, set its `locale` and `timeZone` too.

This changes the environment of SwiftUI views only. In UIKit, and in a `DateFormatter` of your own, set the locale and the time zone yourself.

## Allow small differences

By default, every pixel must be equal. `ImageSnapshotOptions` has two values to relax this:

```swift
let options = ImageSnapshotOptions()
    .requiringPixelPrecision(0.99)
    .requiringPerceptualPrecision(0.98)

assertSnapshot(of: ProfileView(), as: .image(options: options))
```

| Option | Meaning | Good for |
| --- | --- | --- |
| Perceptual precision | How close the color of a pixel must be. With `0.98`, a color can differ by an amount that people barely notice. | Other processors, and small changes in text rendering |
| Pixel precision | Which part of the image must match. With `0.99`, about one percent of the image can have any color. | Small areas that you can't control |

Start with the perceptual precision alone. A low pixel precision hides real changes: a missing icon can be less than one percent of a screen. [`ImageSnapshotOptions`](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/imagesnapshotoptions/) defines both values exactly. Perceptual precision isn't available on watchOS.

A test that passes within its precision doesn't change its reference, even with the record mode `.failed`.
