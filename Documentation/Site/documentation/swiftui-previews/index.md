---
title: "Test SwiftUI previews"
description: "Write the states of a view once, show them as Xcode previews, and use the same list in snapshot tests."
group: Guides
order: 7
---

# Test SwiftUI previews

A preview often shows the states that a test should check: empty, loading, a long name. With `SnapshotPreviews`, you write this list once. Xcode shows it as previews, and a test takes an image of each entry.

## Add the product to your app

Add `SnapshotPreviews` to the target that contains the views, and `SnapshotTesting` to the test target only. `SnapshotPreviews` is small and doesn't need XCTest, so it can be part of an app.

```swift title="Package.swift"
targets: [
    .target(
        name: "MyFeature",
        dependencies: [
            .product(name: "SnapshotPreviews", package: "swift-snapshot-testing")
        ]
    ),
    .testTarget(
        name: "MyFeatureTests",
        dependencies: [
            "MyFeature",
            .product(name: "SnapshotTesting", package: "swift-snapshot-testing")
        ]
    )
]
```

## Write the previews

Create a type that conforms to both `PreviewProvider` and `SnapshotProvider`. Write both names, because Xcode only finds previews with the first one. Then list the snapshots:

```swift title="ProfileCard.swift"
import SnapshotPreviews
import SwiftUI

struct ProfileCard: View {
    let name: String

    var body: some View {
        Text(name).padding()
    }
}

struct ProfileCard_Previews: PreviewProvider, SnapshotProvider {
    @SnapshotBuilder
    static var snapshots: [PreviewSnapshot] {
        PreviewSnapshot("Default") {
            ProfileCard(name: "Blob")
        }

        PreviewSnapshot("Long name", layout: .fixed(width: 320, height: 120)) {
            ProfileCard(name: "Blob the Second of the Northern Islands")
        }
    }
}
```

You don't write `previews`. The protocol creates it from the list. The list can contain `if`, `switch`, and `for`.

Each name becomes a part of a file name, so it must be unique in its type.

## Test them

```swift title="ProfileCardTests.swift"
@testable import MyFeature
import SnapshotTesting
import Testing

@MainActor
struct ProfileCardTests {
    @Test func previews() {
        assertSnapshots(of: ProfileCard_Previews.self)
    }
}
```

The references are `previews.Default.png` and `previews.Long-name.png`. The test also fails if the list is empty, or if a preview draws nothing.

## Choose a layout

A snapshot without a `layout` uses the `defaultLayout` of its type, which is `.sizeThatFits`. For whole screens, change it to `.device`:

```swift
struct ProfileScreen_Previews: PreviewProvider, SnapshotProvider {
    static let defaultLayout: PreviewSnapshotLayout = .device

    @SnapshotBuilder
    static var snapshots: [PreviewSnapshot] {
        PreviewSnapshot("Screen") {
            ProfileCard(name: "Blob")
        }
    }
}
```

The test then says which device to use:

```swift
@MainActor
struct ProfileScreenTests {
    @Test func previews() {
        assertSnapshots(of: ProfileScreen_Previews.self, on: .iPhone17Pro)
    }
}
```

`.device` works on iOS and tvOS. On macOS and watchOS, use the other two layouts.

## Test several devices

Pass a list of named configurations to test each preview with each one. The traits of a configuration apply too, so this is also the way to test dark mode:

```swift
import UIKit

@MainActor
struct ProfileDeviceTests {
    @Test func previews() {
        let light = ViewImageConfig.iPhone17Pro
        var dark = light
        dark.traits = light.traits.modifyingTraits { $0.userInterfaceStyle = .dark }

        assertSnapshots(
            of: ProfileScreen_Previews.self,
            configurations: [
                NamedViewImageConfig(name: "light", device: light),
                NamedViewImageConfig(name: "dark", device: dark)
            ]
        )
    }
}
```

The names are in the file names: `previews.light.Screen.png` and `previews.dark.Screen.png`.

## Change every view in a list

If your views need something from their environment, add it to all of them at once with `transformingViews`:

```swift
struct LargeProfileCard_Previews: PreviewProvider, SnapshotProvider {
    static var snapshots: [PreviewSnapshot] {
        ProfileCard_Previews.snapshots.transformingViews { view in
            view.environment(\.dynamicTypeSize, .accessibility3)
        }
    }
}
```

The names and layouts stay the same. `mapView` does this for one snapshot.

For another strategy than `.image`, iterate over `resolvedSnapshots`. It is the same list, with the default layout filled in.
