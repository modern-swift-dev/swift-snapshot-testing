---
title: "How a snapshot test works"
description: "What a strategy does, where references are, when a test passes, and what to commit."
group: Learn
order: 1
---

# How a snapshot test works

Every assertion has three parts: a value, a strategy that turns it into a snapshot, and a reference to compare with.

```swift
import SnapshotTesting
import Testing

struct User: Encodable {
    var id = 1
    var name = "Blob"
}

@MainActor
struct UserTests {
    @Test func user() {
        assertSnapshot(of: User(), as: .json)
    }
}
```

1. The strategy, here `.json`, turns the user into text.
2. The assertion looks for the reference of this snapshot.
3. If there is one, the strategy compares the two texts. The test passes if they are equal.
4. If there is none, the assertion saves the new snapshot as the reference, and the test fails once.

A test that records always fails. A new reference has not been checked by anyone, so the test must not look successful.

## The strategy

A strategy decides what the snapshot contains, how two snapshots are compared, and the extension of the file. The type of the value decides which strategies you can choose. A `UIViewController` has `.image`, `.recursiveDescription`, and `.hierarchy`. An `Encodable` value has `.json` and `.plist`. [Strategies by type](/docs/swift-snapshot-testing/documentation/strategies/) lists them all, and you can [write your own](/docs/swift-snapshot-testing/documentation/custom-strategies/).

The strategy also decides what the test can miss. An image shows a wrong color, but not which view drew it. A description of the view hierarchy names every view with its position, but doesn't show what the screen looks like. Use more than one strategy if both matter:

```swift
@MainActor
struct UserFormatTests {
    @Test func user() {
        assertSnapshots(of: User(), as: ["json": .json, "list": .plist])
    }
}
```

## The reference

References are files beside the test, in a folder with the name of the test file:

```text
MyFeatureTests/
  UserTests.swift
  __Snapshots__/
    UserTests/
      user.1.json
```

The file name has the name of the test, the name or the number of the snapshot, and the extension. [Name and store references](/docs/swift-snapshot-testing/documentation/naming-references/) shows how to change this. A short text can also be [in the test itself](/docs/swift-snapshot-testing/documentation/inline-snapshots/).

## What to commit

Commit the references. They are the expected results, so a test without its reference checks nothing. When a pull request changes a view, its reference changes too, and the reviewer sees both versions.

If you keep images in Git LFS, make sure that your CI job downloads them. Without that, the file holds a short text instead of the image, and the test fails because it can't read the reference.

## The configuration

Settings such as the record mode apply to a scope: one assertion, a part of a test, a test, or a suite. The closest one wins. [Settings and environment variables](/docs/swift-snapshot-testing/documentation/settings/) lists them with their default values.
