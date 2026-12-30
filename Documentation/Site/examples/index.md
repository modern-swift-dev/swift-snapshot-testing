---
title: "Examples"
description: "Examples for Swift Testing, XCTest, SwiftUI previews, inline snapshots, and custom dumps."
---

Examples

# The same assertion, different tests.

A strategy defines what the test stores and compares. Start with the examples closest to your code.

<a id="images"></a>

## Swift Testing

Use SnapshotTesting in a `@Test`. UI snapshots belong on the main actor.

*SettingsTests.swift*

```swift
import SnapshotTesting
import Testing

@MainActor
struct SettingsTests {
  @Test func settings() {
    assertSnapshot(of: SettingsView(), as: .image)
  }
}
```

Pass a device or traits to the strategy to choose what the view is rendered for. The simulator that
runs the test can be a different one.

*SettingsTests.swift*

```swift
import SnapshotTesting
import Testing
import UIKit

@MainActor
struct SettingsDeviceTests {
  @Test func smallPhone() {
    assertSnapshot(of: SettingsView(), as: .image(layout: .device(config: .iPhoneSe)))
  }

  @Test func darkMode() {
    let dark = UITraitCollection(userInterfaceStyle: .dark)
    assertSnapshot(of: SettingsView(), as: .image(layout: .device(config: .iPhone17Pro), traits: dark))
  }
}
```

## XCTest

The assertion works in existing XCTest suites too. A test target can migrate one test at a time.

*SettingsTests.swift*

```swift
import SnapshotTesting
import XCTest

final class SettingsTests: XCTestCase {
  @MainActor
  func testSettings() {
    assertSnapshot(of: SettingsView(), as: .image)
  }
}
```

<a id="previews"></a>

## SwiftUI previews

Define a preview once, then test that provider through SnapshotPreviews.

*ProfilePreview.swift*

```swift
import SnapshotPreviews
import SwiftUI

struct ProfilePreview: PreviewProvider, SnapshotProvider {
  @SnapshotBuilder
  static var snapshots: [PreviewSnapshot] {
    PreviewSnapshot("Default") { ProfileView() }
  }
}
```

*ProfileTests.swift*

```swift
@testable import MyFeature
import SnapshotTesting
import Testing

@MainActor
struct ProfileTests {
  @Test func profiles() {
    assertSnapshots(of: ProfilePreview.self)
  }
}
```

<a id="formats"></a>

## Text formats

Any `Encodable` value can be compared as JSON or as a property list, and a `URLRequest` as raw text or
as a cURL command. The recursive description of a view lists its hierarchy.

*FormatTests.swift*

```swift
import SnapshotTesting
import Testing
import UIKit

struct Account: Encodable {
  let name: String
}

@MainActor
struct FormatTests {
  @Test func account() {
    let account = Account(name: "Blob")
    assertSnapshot(of: account, as: .json)
    assertSnapshot(of: account, as: .plist)
  }

  @Test func request() throws {
    var request = URLRequest(url: try #require(URL(string: "https://example.com/accounts")))
    request.httpMethod = "POST"
    request.httpBody = Data("name=Blob".utf8)
    assertSnapshot(of: request, as: .raw)
    assertSnapshot(of: request, as: .curl)
  }

  @Test func label() {
    assertSnapshot(of: UILabel(), as: .recursiveDescription)
  }
}
```

## Inline snapshots

For short text output, keep the expected result beside the assertion. The inline module can rewrite it when recording is enabled.

*UserTests.swift*

```swift
import InlineSnapshotTesting
import Testing

struct User: Encodable {
  let name: String
}

@MainActor
struct UserTests {
  @Test func userJSON() {
    let user = User(name: "Blob")
    assertInlineSnapshot(of: user, as: .json) {
      """
      {
        "name" : "Blob"
      }
      """
    }
  }
}
```

## Custom dumps

Use the `.customDump` strategy when a structural representation is more useful than JSON or a screenshot.

*ResponseTests.swift*

```swift
import SnapshotTesting
import SnapshotTestingCustomDump
import Testing

@MainActor
struct ResponseTests {
  @Test func responseBody() {
    assertSnapshot(of: response, as: .customDump)
  }
}
```
