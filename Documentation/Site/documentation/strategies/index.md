---
title: "Strategies by type"
description: "Every built-in snapshot strategy, the values it accepts, its platforms, and its file extension."
group: Reference
order: 1
---

# Strategies by type

The type of a value decides which strategies you can pass to `as:`. [`Snapshotting`](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/snapshotting/) in the API reference describes their arguments.

## Images

Images are saved as `png`.

| Value | Strategy | Platforms |
| --- | --- | --- |
| SwiftUI `View` | `.image`, `.image(layout:traits:)` | iOS, tvOS |
| SwiftUI `View` | `.image`, `.image(layout:)` | macOS, watchOS |
| `UIView` | `.image`, `.image(size:traits:)` | iOS, tvOS |
| `UIViewController` | `.image`, `.image(on:size:traits:)` | iOS, tvOS |
| `NSView`, `NSViewController` | `.image`, `.image(size:)` | macOS |
| `UIImage` | `.image` | iOS, tvOS, watchOS |
| `NSImage` | `.image` | macOS |
| `CALayer` | `.image` | iOS, tvOS, macOS |
| `CGPath` | `.image`, `.image(drawingMode:)` | iOS, tvOS, macOS |
| `UIBezierPath` | `.image` | iOS, tvOS |
| `NSBezierPath` | `.image` | macOS |
| `SCNScene`, `SKScene` | `.image(size:)` | iOS, tvOS, macOS |

All of them accept `options:` with the [precision](/docs/swift-snapshot-testing/documentation/stable-images/#allow-small-differences). On macOS and watchOS, `ImageRenderer` draws SwiftUI views, which has [limits](/docs/swift-snapshot-testing/documentation/limits/#swiftui-views-on-macos-and-watchos). On macOS, their images always have a scale of 2.

## Text

| Value | Strategy | Writes | Extension |
| --- | --- | --- | --- |
| Any value | `.customDump` | A text like Swift code. Needs the product [`SnapshotTestingCustomDump`](/docs/swift-snapshot-testing/documentation/custom-dumps/). | `txt` |
| Any value | `.description` | What `print` writes | `txt` |
| `Encodable` | `.json`, `.json(encoder)` | JSON | `json` |
| `Encodable` | `.plist`, `.plist(encoder)` | A property list | `plist` |
| Dictionaries and arrays for `JSONSerialization` | `.json` | JSON | `json` |
| `String` | `.lines` | The text itself | `txt` |
| `URLRequest` | `.raw`, `.raw(pretty:)` | Method, address, headers, and body | `txt` |
| `URLRequest` | `.curl` | A cURL command | `txt` |
| Function of a `CaseIterable` type | `.func(into:)` | A table of all inputs and results | `csv` |
| `UIView`, `UIViewController` | `.recursiveDescription` | The view hierarchy | `txt` |
| `NSView`, `NSViewController` | `.recursiveDescription` | The view hierarchy | `txt` |
| `UIViewController` | `.hierarchy` | The view controllers | `txt` |
| `CGPath`, `UIBezierPath`, `NSBezierPath` | `.elementsDescription` | The lines and curves of the path | `txt` |

The strategies for views and paths need Apple's frameworks. All others also work on Linux.

## Data

| Value | Strategy | Extension |
| --- | --- | --- |
| `Data` | `.data` | None |

## Strategies from other strategies

| Strategy | Effect |
| --- | --- |
| `.wait(for:on:)` | [Waits](/docs/swift-snapshot-testing/documentation/loading-content/#wait-for-other-content) for a number of seconds first |
| `strategy.pullback { … }` | Accepts [another type](/docs/swift-snapshot-testing/documentation/custom-strategies/) |
| `strategy.asyncPullback { … }` | The same, for a value that is ready later |
