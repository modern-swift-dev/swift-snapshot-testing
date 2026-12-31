---
title: "Record and update references"
description: "Replace references after an intended change, choose a record mode, and stop recording on CI."
group: Guides
order: 1
---

# Record and update references

A missing reference is recorded without any setup. You need this guide when a reference exists and the new result is the right one, or when a test must not record at all.

```swift
import SnapshotTesting
import Testing

struct User: Encodable {
    var id = 1
    var name = "Blob"
}

let user = User()
```

## Choose a record mode

| Mode | Records | Use it |
| --- | --- | --- |
| `.missing` | Snapshots without a reference. This is the default. | For normal work |
| `.failed` | Snapshots without a reference, and those that don't match | After a change that affects many references |
| `.all` | Every snapshot, without comparing | To replace references that still match within their [precision](/docs/swift-snapshot-testing/documentation/stable-images/#allow-small-differences) |
| `.never` | Nothing. A missing reference is a failure. | On CI |

An assertion that records also fails, so you can't leave a recording mode on by mistake.

## Update every snapshot that changed

Run the tests once with the environment variable `SNAPSHOT_TESTING_RECORD`. You don't have to edit a test:

```sh
SNAPSHOT_TESTING_RECORD=failed swift test
```

`xcodebuild` passes a variable to the tests if its name starts with `TEST_RUNNER_`:

```sh
TEST_RUNNER_SNAPSHOT_TESTING_RECORD=failed xcodebuild test -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 17'
```

In Xcode, add the variable to the **Test** action of your scheme, and remove it afterwards.

Then run the tests again without the variable. Look at each changed file before you commit it.

## Record one snapshot

Set the mode in the options of the assertion:

```swift
assertSnapshot(
    of: user,
    as: .json,
    options: SnapshotAssertionOptions().recording(.all)
)
```

For several assertions, use `withSnapshotTesting`:

```swift
withSnapshotTesting(record: .all) {
    assertSnapshot(of: user, as: .json)
    assertSnapshot(of: user, as: .plist)
}
```

## Record a whole suite

In Swift Testing, add the `.snapshots` trait to a suite or a test:

```swift
@MainActor
@Suite(.snapshots(record: .failed))
struct UserTests {
    @Test func user() {
        assertSnapshot(of: User(), as: .json)
    }
}
```

In XCTest, override `invokeTest`:

```swift
import XCTest

final class UserXCTests: XCTestCase {
    override func invokeTest() {
        withSnapshotTesting(record: .failed) {
            super.invokeTest()
        }
    }
}
```

An option of the assertion wins over `withSnapshotTesting` and the trait, and these win over the environment variable.

## Don't record on CI

A CI job that retries failed tests can record a missing reference in its first try, and pass in the second. Turn recording off there:

```sh
SNAPSHOT_TESTING_RECORD=never swift test
```

A value that isn't `all`, `failed`, `missing`, or `never` makes the assertions fail, so a typing error can't record anything.

## Find references that no test uses

After you rename or delete a test, its reference stays in the folder. `accessedSnapshotPaths` contains the reference files that this process has compared with. Print it at the end of a full run, and compare it with the files in `__Snapshots__`. `resetAccessedSnapshotPaths()` empties it.

`swift test` runs Swift Testing and XCTest in different processes, and each has its own list. Combine them before you delete a file. References that were recorded in this run aren't in the list.

```swift
for url in accessedSnapshotPaths {
    print(url.path)
}
```
