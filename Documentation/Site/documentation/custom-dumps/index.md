---
title: "Compare values as readable text"
description: "Use the customDump strategy for any value, choose what a type shows, and compare two values without a reference."
group: Guides
order: 10
---

# Compare values as readable text

`.customDump` writes any Swift value as a text that looks like Swift code. The value doesn't have to be `Encodable`. Use it for state, models, and other values with many fields.

Add the `SnapshotTestingCustomDump` product to your test target.

```swift
import SnapshotTesting
import SnapshotTestingCustomDump
import Testing

struct User: Equatable {
    var id = 1
    var name = "Blob"
    var tags = ["admin"]
}

@MainActor
struct UserTests {
    @Test func user() {
        assertSnapshot(of: User(), as: .customDump)
    }
}
```

The reference is:

```text
User(
  id: 1,
  name: "Blob",
  tags: [
    [0]: "admin"
  ]
)
```

Sets and dictionaries are sorted, and objects are written without their address, so the text is the same in every run. It also works as an [inline snapshot](/docs/swift-snapshot-testing/documentation/inline-snapshots/).

## Choose what a type shows

To leave out a secret, or a value that changes in every run, conform the type to a protocol of the `ModernCustomDump` module. Add that product to the target too. [Customization](/docs/swift-snapshot-testing/api/moderncustomdump/documentation/moderncustomdump/#Customization) shows the three protocols, with an example of each one.

## Compare two values without a reference

If the test already has the expected value, you don't need a snapshot. `expectNoDifference` works like `#expect(a == b)`, but its failure shows only the lines that differ:

```swift
import ModernCustomDump

struct RenameTests {
    @Test func rename() {
        var user = User()
        user.name = "Ada"

        expectNoDifference(user, User(name: "Ada"))
    }
}
```

`expectDifference` checks what an operation changes, and fails if anything else changes too:

```swift
struct TagTests {
    @Test func addTag() {
        var user = User()

        expectDifference(user) {
            user.tags.append("owner")
        } changes: {
            $0.tags = ["admin", "owner"]
        }
    }
}
```

It needs a struct or an enum. A copy of a class instance is the same object, so there would be nothing to compare. [ModernCustomDump](/docs/swift-snapshot-testing/api/moderncustomdump/documentation/moderncustomdump/) also describes `customDump`, which prints a value, and `diff`, which returns the difference as a string.

## Use it next to swift-custom-dump

`ModernCustomDump` started as a copy of [swift-custom-dump](https://github.com/pointfreeco/swift-custom-dump) by Point-Free. Its module has another name, so a project can use both. They don't share their protocols: `.customDump` snapshots ignore a conformance to a protocol of `swift-custom-dump`.
