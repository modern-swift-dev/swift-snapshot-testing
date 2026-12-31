---
title: "Test web views and content that loads"
description: "Take snapshots without blocking the main actor, wait for content, and change the timeout."
group: Guides
order: 9
---

# Test web views and content that loads

Most views can be drawn at once. A web view, or a view that loads an image, needs time. This guide shows how to wait for them.

```swift
import SnapshotTesting
import Testing
import UIKit
import WebKit
```

## Test a web view

Use `assertSnapshotAsync` for a `WKWebView`, or a view that contains one. `assertSnapshot` blocks the main actor while it waits, and WebKit needs the main actor to load the page:

```swift
@MainActor
struct HelpPageTests {
    @Test func helpPage() async {
        let webView = WKWebView()
        webView.loadHTMLString("<h1>Help</h1>", baseURL: nil)

        await assertSnapshotAsync(of: webView, as: .image(size: CGSize(width: 320, height: 480)))
    }
}
```

The strategy waits until the page has loaded. Load a page from a file or a string, because a page from a server can change.

SceneKit and SpriteKit views don't need this. To take an image of a scene without its view, pass the scene and a size: `.image(size:)`.

## Wait for other content

If an image changes until it is complete, let the strategy wait until [the content stops changing](/docs/swift-snapshot-testing/documentation/stable-images/#wait-until-the-content-stops-changing).

For another strategy, or on another platform, wait for a fixed time:

```swift
@MainActor
struct NavigationTests {
    @Test func push() async {
        let navigation = UINavigationController(rootViewController: UIViewController())
        navigation.pushViewController(UIViewController(), animated: true)

        await assertSnapshotAsync(of: navigation, as: .wait(for: 0.5, on: .hierarchy))
    }
}
```

With `assertSnapshotAsync`, tasks and other work on the main actor continue during this time. With `assertSnapshot`, they don't.

A better way, if your code allows it, is to wait for the work itself, and then to take the snapshot.

## Change the timeout

An assertion fails if its snapshot isn't ready after 5 seconds. Only the time in which the main actor is free counts, so other tests that run at the same time don't cause a timeout. Allow more time in the options:

```swift
@MainActor
struct SlowPageTests {
    @Test func slowPage() async {
        let webView = WKWebView()
        webView.loadHTMLString("<h1>Help</h1>", baseURL: nil)

        await assertSnapshotAsync(
            of: webView,
            as: .image(size: CGSize(width: 320, height: 480)),
            options: SnapshotAssertionOptions().waiting(upTo: 20)
        )
    }
}
```

If a web view reaches the timeout in `assertSnapshot`, more time usually doesn't help. Change to `assertSnapshotAsync`.
