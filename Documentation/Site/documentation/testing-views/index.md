---
title: "Test views and view controllers"
description: "Take images of SwiftUI, UIKit, and AppKit views in the size, on the device, and with the traits that you choose."
group: Guides
order: 3
---

# Test views and view controllers

The `.image` strategy draws a view and compares the pixels. Without arguments, it uses the size that the view has or wants. This guide shows how to choose another size, a device, dark mode, or a text size. The simulator that runs the test can be another device than the one that you choose here.

```swift
import SnapshotTesting
import SwiftUI
import Testing

struct CheckedLabel: View {
    var body: some View {
        HStack {
            Image(systemName: "checkmark.circle.fill")
            Text("Checked").fixedSize()
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 5).fill(.blue))
        .padding(10)
        .background(.yellow)
    }
}
```

## Choose the size of a SwiftUI view

The `layout` argument has three values:

```swift
@MainActor
struct CheckedLabelTests {
    @Test func sizes() {
        assertSnapshot(of: CheckedLabel(), as: .image(layout: .sizeThatFits), named: "fits")
        assertSnapshot(of: CheckedLabel(), as: .image(layout: .fixed(width: 200, height: 100)), named: "fixed")
        assertSnapshot(of: CheckedLabel(), as: .image(layout: .device(config: .iPhoneSe)), named: "device")
    }
}
```

| `.sizeThatFits` | `.fixed(width: 200, height: 100)` | `.device(config: .iPhoneSe)` |
| --- | --- | --- |
| ![Only the label: a black check mark and the word Checked on a blue shape with a yellow border](size-that-fits.png) | ![The same label in the center of a wide white image](fixed.png) | ![The same label in the center of a white image with the shape of a phone](device.png) |

- `.sizeThatFits` is the default. It uses the ideal size of the view, so a view that grows without a limit needs one of the others.
- `.fixed` and `.device` center the view in the image.
- `.device` exists on iOS and tvOS.

## Choose a device and an orientation

For view controllers, pass the device with `on:`. `ViewImageConfig` has presets for iPhone, iPad, and Apple TV. Each one sets the size, the safe area, and the traits of the screen:

```swift
import UIKit

@MainActor
struct DeviceTests {
    @Test func devices() {
        let controller = UIHostingController(rootView: CheckedLabel())

        assertSnapshot(of: controller, as: .image(on: .iPhone17Pro), named: "phone")
        assertSnapshot(of: controller, as: .image(on: .iPhone17Pro(.landscape)), named: "phone-landscape")
        assertSnapshot(
            of: controller,
            as: .image(on: .iPadPro11M5(.landscape(splitView: .oneThird))),
            named: "tablet-split"
        )
    }
}
```

iPhone presets are in portrait by default, and iPad presets in landscape. Except for `.tv4K`, a preset doesn't set the scale of the screen. The image then has the scale of the simulator. [`ViewImageConfig`](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/viewimageconfig/) explains what the presets contain, and you can create your own with a size, a safe area, and traits.

## Test dark mode and large text

Pass a `UITraitCollection` with `traits:`. It wins over the traits of the device:

```swift
@MainActor
struct TraitTests {
    @Test func traits() {
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        let largeText = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)

        assertSnapshot(of: CheckedLabel(), as: .image(traits: dark), named: "dark")
        assertSnapshot(
            of: CheckedLabel(),
            as: .image(layout: .device(config: .iPhoneSe), traits: largeText),
            named: "large-text"
        )
    }
}
```

These two references of the package's own tests show one view controller with two text sizes:

| `.medium` | `.accessibilityExtraExtraExtraLarge` |
| --- | --- |
| ![A phone screen with four small words at its edges: What's, the, point, and a question mark](text-medium.png) | ![The same screen with the four words about three times as large](text-accessibility.png) |

The iPhone and iPad presets use a fixed text size, so the text size of the simulator doesn't change the image. They don't set light or dark mode. SwiftUI's `.preferredColorScheme` [has no effect](/docs/swift-snapshot-testing/documentation/limits/#dark-mode) in a snapshot.

To test every combination of several devices and traits, describe the views as [previews](/docs/swift-snapshot-testing/documentation/swiftui-previews/#test-several-devices).

## Test a UIKit view

A `UIView` is drawn with the size that it has. Pass `size:` to choose another one:

```swift
@MainActor
struct ButtonTests {
    @Test func button() {
        let button = UIButton(configuration: .filled())
        button.setTitle("Buy", for: .normal)

        assertSnapshot(of: button, as: .image(size: CGSize(width: 120, height: 44)))
    }
}
```

If the constraints of a view don't allow this size, the test fails with a message.

## Test an AppKit view

On macOS, the same strategies exist for `NSView` and `NSViewController`. Set the appearance, or the image depends on the Light or Dark Mode of the Mac:

<!-- sample: macOS -->
```swift
import AppKit
import SnapshotTesting
import Testing

@MainActor
struct MacButtonTests {
    @Test func button() {
        let button = NSButton(title: "Buy", target: nil, action: nil)
        button.appearance = NSAppearance(named: .aqua)

        assertSnapshot(of: button, as: .image(size: CGSize(width: 120, height: 44)))
    }
}
```

## Draw with the window of an app

A test target of an app runs inside that app. There, `drawHierarchyInKeyWindow` draws the view in a real window, which includes `UIAppearance` and `UIVisualEffect`:

```swift
@MainActor
struct WindowTests {
    @Test func tabBar() {
        assertSnapshot(of: UITabBarController(), as: .image(drawHierarchyInKeyWindow: true))
    }
}
```

Use it if a visual effect is missing, if unselected items of a tab bar have a wrong color, or if every row of a list has rounded corners. The test target of a package or a framework has no host app, and can't use it.

## Change a view before the image is drawn

The `prepare` closure runs after the layout and before the image is drawn. Use it for something that needs a finished layout, such as a scroll position:

```swift
@MainActor
struct ScrollTests {
    @Test func secondPage() {
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        scrollView.contentSize = CGSize(width: 400, height: 100)

        assertSnapshot(
            of: scrollView,
            as: .image(prepare: { scrollView.contentOffset.x = 200 })
        )
    }
}
```

## Draw transparent parts on white

An image keeps the transparency of its view. With `isOpaque: true`, the view is drawn on white, and the file has no alpha channel:

```swift
assertSnapshot(of: CheckedLabel(), as: .image(isOpaque: true), named: "opaque")
```

## Compare the structure instead

`.recursiveDescription` writes every view of the hierarchy with its frame, and `.hierarchy` writes the view controllers. These texts don't change with the way that a system draws a color or a letter:

```swift
@MainActor
struct HierarchyTests {
    @Test func navigation() {
        let controller = UINavigationController(rootViewController: UIViewController())

        assertSnapshot(of: controller, as: .hierarchy)
        assertSnapshot(of: controller, as: .recursiveDescription(on: .iPhone17Pro))
    }
}
```

## Related pages

- [Limits of image snapshots](/docs/swift-snapshot-testing/documentation/limits/): views that Apple's frameworks draw differently or not at all.
- [Keep image snapshots stable](/docs/swift-snapshot-testing/documentation/stable-images/)
- [Test web views and content that loads](/docs/swift-snapshot-testing/documentation/loading-content/)
