---
title: "Name and store references"
description: "Give snapshots names, test parameterized and repeated tests, and keep references in one folder."
group: Guides
order: 8
---

# Name and store references

The file name of a reference contains the name of the test and a number, such as `user.1.json`. You need this guide when a test takes several snapshots, has arguments, or is repeated, and when you want the files in another place.

```swift
import SnapshotTesting
import Testing

struct User: Encodable {
    var id = 1
    var name = "Blob"
}
```

## Give a snapshot a name

Unnamed snapshots get the numbers 1, 2, 3 in the order in which the test takes them. If you add one at the start, all others move. A name doesn't move, and it is easier to find:

```swift
@MainActor
struct UserTests {
    @Test func user() {
        assertSnapshot(of: User(), as: .json, named: "new")
        assertSnapshot(of: User(id: 2, name: "Ada"), as: .json, named: "known")
    }
}
```

The files are `user.new.json` and `user.known.json`. Punctuation and spaces in a name become `-`. If two names lead to the same file, the second assertion fails.

## Name the snapshots of a parameterized test

The arguments of a test can run in any order, so a number says nothing about them. Name each snapshot after its argument:

```swift
enum Theme: String, CaseIterable {
    case light, dark
}

@MainActor
struct ThemeTests {
    @Test(arguments: Theme.allCases)
    func theme(theme: Theme) {
        assertSnapshot(of: theme.rawValue, as: .lines, named: theme.rawValue)
    }
}
```

## Number snapshots in repeated tests

Swift Testing tells a library when a test starts only if the test has a trait of that library. Add `.snapshots` to a suite, and its unnamed snapshots start at 1 whenever a test runs:

```swift
@MainActor
@Suite(.snapshots)
struct RepeatedTests {
    @Test func users() {
        for id in 1 ... 3 {
            assertSnapshot(of: User(id: id), as: .json)
        }
    }
}
```

Without the trait, a repeated test, such as with `swift test --maximum-repetitions 3`, looks for numbers that don't exist, and fails. New references of unnamed snapshots in a loop or in a parameterized test aren't recorded either. The message of the failure says so. XCTest needs no trait. [Unnamed snapshots](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/integratingwithtestframeworks/#Unnamed-snapshots) lists every case.

## Leave out the number

If each test takes one snapshot, use the name of the test alone. The file is then `user.json`:

```swift
@MainActor
@Suite(.snapshots(snapshotNaming: .testName))
struct ShortNameTests {
    @Test func user() {
        assertSnapshot(of: User(), as: .json)
    }
}
```

A second unnamed snapshot with the same file extension fails in this mode.

## Keep all references in one folder

By default, every folder with tests has its own `__Snapshots__`. You can collect them in one folder of the test target instead:

```swift
let central = SnapshotTestingConfiguration(
    referenceStorage: .directory("__Snapshots__", relativeTo: .testTarget)
)

withSnapshotTesting(central) {
    assertSnapshot(of: User(), as: .json)
}
```

The snapshots of `Flows/ChatViewTests.swift` are then in `__Snapshots__/Flows/ChatViewTests/`. Move your existing references before you turn this on. In a Swift package, `exclude: ["__Snapshots__"]` then covers all of them.

This looks for a folder with the name of the test module. If your folder has another name, set the full path of the references instead:

```swift
assertSnapshot(
    of: User(),
    as: .json,
    options: SnapshotAssertionOptions().savingSnapshots(in: "/path/to/references")
)
```

This path is used as it is. SnapshotTesting doesn't add the name of the test file.
