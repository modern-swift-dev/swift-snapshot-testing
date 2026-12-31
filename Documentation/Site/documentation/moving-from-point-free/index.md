---
title: "Move from the Point-Free package"
description: "Replace swift-snapshot-testing by Point-Free with this fork, update your tests, and check your references."
group: Guides
order: 12
---

# Move from the Point-Free package

This package is a fork of [pointfreeco/swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing). Assertions, strategies, and the `__Snapshots__` folder work in the same way, so most tests need only small changes. Many images have to be recorded again.

## Before you start

- **Check the tools and systems.** This package needs a newer Swift version and newer systems than the original. The overview shows them. If your project supports older ones, stay with the original.
- **Check your dependencies.** Both packages have the same name and the same modules, so a project can use only one of them. This is also true for a package that your project depends on.
- **Commit your references**, and make sure that all tests pass. Later, every difference then comes from the move.

## Replace the package

Change the address in `Package.swift`, or remove the old package in Xcode and add this one. The product names are the same.

```swift title="Package.swift"
dependencies: [
    .package(
        url: "https://github.com/modern-swift-dev/swift-snapshot-testing",
        from: "{{version}}"
    )
]
```

## Update the tests

Assertions now run on the main actor. Add `@MainActor` to the tests or suites that use them:

```swift
import SnapshotTesting
import SwiftUI
import Testing

struct ProfileView: View {
    var body: some View {
        Text("Blob")
    }
}

@MainActor
struct ProfileTests {
    @Test func profile() {
        assertSnapshot(of: ProfileView(), as: .image)
    }
}
```

Two groups of arguments moved into options. The old ones still work, with a warning:

```swift
assertSnapshot(
    of: ProfileView(),
    as: .image(options: ImageSnapshotOptions(precision: 0.99)),
    options: SnapshotAssertionOptions(record: .all, timeout: 10)
)
```

These parts have changed more:

| You use | What to do |
| --- | --- |
| Your own strategies | Their closures now run on the main actor, and can only capture `Sendable` values. See [Migrating to 2.0](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/migratingto2.0/). |
| The `.dump` strategy, or other deprecated functions | They were removed. [Migrating to 2.0](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/migratingto2.0/) has a table of replacements. |
| Types that change how they appear in `.customDump` | Conform to the protocols of [ModernCustomDump](/docs/swift-snapshot-testing/documentation/custom-dumps/#use-it-next-to-swift-custom-dump). |
| Unnamed snapshots in parameterized or repeated tests | [Name them, or add the `.snapshots` trait](/docs/swift-snapshot-testing/documentation/naming-references/). |

If you come from a version of the original before 1.17 or 1.19, first follow the [older migration guides](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/migrationguides/).

## Check the references

This package draws and compares some views in another way, so references can differ although your views didn't change. For example, SwiftUI views now have a fixed language and time zone, and animations are off.

1. Run all tests, and look at every failure. A failure can also show a problem that the old comparison missed.
2. Read [Checking references](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/migratingto2.0/#Checking-references) for the changes of 2.0, and the [release notes of 4.0.0](https://github.com/modern-swift-dev/swift-snapshot-testing/releases/tag/4.0.0) for those since 3.2.0.
3. [Record the snapshots that differ](/docs/swift-snapshot-testing/documentation/recording-snapshots/#update-every-snapshot-that-changed) with the mode `failed`.
4. Review the changed files, and commit them apart from the other changes.

## What you can use now

- [Previews as tests](/docs/swift-snapshot-testing/documentation/swiftui-previews/)
- [Images of SwiftUI views on macOS and watchOS](/docs/swift-snapshot-testing/documentation/strategies/)
- [Images that wait until nothing changes, and frozen animations](/docs/swift-snapshot-testing/documentation/stable-images/)
- [One folder for all references](/docs/swift-snapshot-testing/documentation/naming-references/#keep-all-references-in-one-folder)
