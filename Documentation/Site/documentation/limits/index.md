---
title: "Limits of image snapshots"
description: "Views that Apple's frameworks draw differently in a snapshot, and what to use instead."
group: Reference
order: 3
---

# Limits of image snapshots

These limits come from Apple's frameworks. A snapshot can pass or fail because of them although your code is right.

## SwiftUI views on macOS and watchOS

There, SwiftUI's `ImageRenderer` draws the view. It leaves a `ScrollView` empty, and draws a yellow placeholder for views that another framework draws, such as `List`, `TextField`, `TabView`, and wrapped AppKit views. Different content then gives the same image, so the test can't fail.

Take a snapshot of the content of these views instead, for example of one row. On watchOS 27, a `NavigationStack` even crashes the tests.

On macOS, you can also use an `NSHostingView`, which AppKit draws:

<!-- sample: macOS -->
```swift
import AppKit
import SnapshotTesting
import SwiftUI
import Testing

struct SettingsForm: View {
    @State private var name = "Blob"

    var body: some View {
        TextField("Name", text: $name).padding()
    }
}

@MainActor
struct SettingsFormTests {
    @Test func form() {
        let view = NSHostingView(rootView: SettingsForm())
        view.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        view.appearance = NSAppearance(named: .aqua)

        assertSnapshot(of: view, as: .image)
    }
}
```

A `List` also needs a window. Make the hosting view the `contentView` of an `NSWindow`, and set the content size of the window before the assertion. You don't have to show the window.

## Dark mode

- **`.preferredColorScheme` has no effect** in a snapshot. Use `.environment(\.colorScheme, .dark)`. On iOS and tvOS, you can also use [`traits:`](/docs/swift-snapshot-testing/documentation/testing-views/#test-dark-mode-and-large-text).
- **AppKit views follow the Mac.** Without an `appearance`, a reference matches only in the Light or Dark Mode in which it was recorded. SwiftUI views on macOS and watchOS are drawn in light mode.

## View controllers on macOS

The appearance methods of an `NSViewController`, such as `viewWillAppear()`, aren't called. If the content depends on one, call it in the test before the assertion.

## Metal views

A visible `MTKView` can't be read, so the test fails with a message. On iOS and tvOS, a test with a host app can use [`drawHierarchyInKeyWindow`](/docs/swift-snapshot-testing/documentation/testing-views/#draw-with-the-window-of-an-app). On macOS, render the content into a texture, and take a snapshot of an image of it.

## watchOS

Images of `UIImage` values and SwiftUI views work. The [perceptual precision](/docs/swift-snapshot-testing/documentation/stable-images/#allow-small-differences) isn't available.

## Android

The package contains code for Android, but nobody tests it.
