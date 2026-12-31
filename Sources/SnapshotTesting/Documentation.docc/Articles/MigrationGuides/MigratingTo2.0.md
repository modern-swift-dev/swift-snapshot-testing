# Migrating to 2.0

Move from Point-Free's SnapshotTesting, or from version 1 of this package, to Swift 6.

## Overview

Version 2.0 moves the library to Swift 6. It requires iOS 17, macOS 13, tvOS 17, or watchOS 10. Your own
targets can keep the Swift 5 language mode. The toolchain must support the release that you install:
version 3.1 and later need Swift 6.4, which ships with Xcode 27.3.

Version 2.1 removes APIs that were deprecated before. This guide covers both versions.

## Changing the package

This package has the same name and modules as
[`pointfreeco/swift-snapshot-testing`](https://github.com/pointfreeco/swift-snapshot-testing), so a project
can only use one of them. Replace the URL of the dependency:

<!-- sample: manifest -->
```swift
dependencies: [
  .package(url: "https://github.com/modern-swift-dev/swift-snapshot-testing", from: "4.0.0")
]
```

## Moving tests to the main actor

Assertions, and most strategies, are isolated to the main actor. Annotate the tests that call them:

@Row {
  @Column {
    <!-- sample: not compiled, assertions need the main actor since 2.0 -->
    ```swift
    // Before

    @Test func profile() {
      assertSnapshot(of: vc, as: .image)
    }
    ```
  }
  @Column {
    ```swift
    // After

    @MainActor
    @Test func profile() {
      assertSnapshot(of: vc, as: .image)
    }
    ```
  }
}

You can also annotate a whole suite, or a test method of an `XCTestCase`.

## Updating custom strategies

The closures of ``Snapshotting``, ``Diffing``, and ``Async`` are now `@MainActor` and `@Sendable`. They can
use views and view controllers directly, but can only capture `Sendable` values. A strategy that uses a
main-actor strategy, such as `.image`, must be isolated too:

```swift
extension Snapshotting where Value: UIViewController, Format == UIImage {
  @MainActor static var viewImage: Snapshotting {
    Snapshotting<UIView, UIImage>.image.pullback { $0.view }
  }
}
```

## Replacing deprecated arguments

Arguments for one assertion are now collected into ``SnapshotAssertionOptions``, and the precision of
images into ``ImageSnapshotOptions``. The old arguments still work, with a deprecation warning:

@Row {
  @Column {
    ```swift
    // Before

    assertSnapshot(
      of: vc,
      as: .image(precision: 0.99),
      record: .all,
      timeout: 10
    )
    ```
  }
  @Column {
    ```swift
    // After

    assertSnapshot(
      of: vc,
      as: .image(options: ImageSnapshotOptions(precision: 0.99)),
      options: SnapshotAssertionOptions(record: .all, timeout: 10)
    )
    ```
  }
}

## Replacing removed API

Version 2.1 removes these:

| Removed | Use instead |
| --- | --- |
| The `dump` strategy | `customDump` from the `SnapshotTestingCustomDump` module |
| `AnySnapshotStringConvertible` | A conformance to `CustomDumpStringConvertible` from the `ModernCustomDump` module |
| `_assertInlineSnapshot`, `_verifyInlineSnapshot` | `assertInlineSnapshot` from the `InlineSnapshotTesting` module |
| `XCTAssertNoDifference`, `XCTAssertDifference` | `expectNoDifference`, `expectDifference` from the `ModernCustomDump` module |

The `ModernCustomDump` module was named `CustomDump` before 3.0. See <doc:MigratingTo3.0>.

References of the `dump` strategy have another format than those of `customDump`, so record them again.

## Checking references

Several changes can alter images: colors are converted to one color space before they are compared, SwiftUI
views get their traits before their layout, and `.sizeThatFits` uses the ideal size of a view. SwiftUI snapshots also use the locale
`en_US_POSIX`, UTC, and the Gregorian calendar unless you choose others with
``withSnapshotTesting(record:diffTool:snapshotNaming:referenceStorage:locale:timeZone:calendar:animations:settling:operation:)``.

References of the `curl` strategy can differ if a request contains `$`, a backtick, or a backslash, which are
now escaped, or if its body is not UTF-8 text, which is now included as Base64.

Run your tests, check each snapshot that differs, and record the correct ones again with
`withSnapshotTesting(record: .failed)`.
