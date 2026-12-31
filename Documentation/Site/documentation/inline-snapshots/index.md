---
title: "Keep snapshots in the test file"
description: "Let the test write a text snapshot into its own source code, update it, and build your own helper."
group: Guides
order: 6
---

# Keep snapshots in the test file

An inline snapshot is a text in the test itself. You see the value and the expected result together, without opening another file. Use it for texts of a few lines. It doesn't work for images.

Add the `InlineSnapshotTesting` product to your test target. It also gives you everything in `SnapshotTesting`.

## Record a snapshot

Write the assertion without the expected text:

```swift
import InlineSnapshotTesting
import Testing

struct User: Encodable {
    var id = 1
    var name = "Blob"
}

@MainActor
struct UserTests {
    @Test func user() {
        assertInlineSnapshot(of: User(), as: .json)
    }
}
```

Run the test. It fails once, and SnapshotTesting adds the text to your source file:

<!-- separate example -->
```swift
import InlineSnapshotTesting
import Testing

struct User: Encodable {
    var id = 1
    var name = "Blob"
}

@MainActor
struct UserTests {
    @Test func user() {
        assertInlineSnapshot(of: User(), as: .json) {
            """
            {
              "id" : 1,
              "name" : "Blob"
            }
            """
        }
    }
}
```

Check the text, and run the test again.

> The file is written when the test process ends. Xcode then loses the undo history of that file, so commit your work first. [When snapshots are written](/docs/swift-snapshot-testing/api/inlinesnapshottesting/documentation/inlinesnapshottesting/#When-snapshots-are-written) explains what happens after a crash, in parallel test processes, and when a file changed during the run.

You can use every strategy that produces a string, such as `.curl`, `.recursiveDescription`, or [`.customDump`](/docs/swift-snapshot-testing/documentation/custom-dumps/).

## Update a snapshot

The [record modes](/docs/swift-snapshot-testing/documentation/recording-snapshots/) are the same as for files. After an intended change, record the ones that fail:

```swift
@MainActor
@Suite(.snapshots(record: .failed))
struct UpdatedUserTests {
    @Test func user() {
        assertInlineSnapshot(of: User(id: 2), as: .json) {
            """
            {
              "id" : 1,
              "name" : "Blob"
            }
            """
        }
    }
}
```

SnapshotTesting replaces the old text. Remove the trait afterwards. For one assertion, use `options: .init(record: .failed)`.

An assertion in a loop or in a parameterized test has only one place for its text. It passes if every value is the same, and fails if they differ.

## Write your own assertion

A helper can prepare the value, and still have its snapshot written at the line that calls it. Pass on the location of the caller, and describe where the text is with an `InlineSnapshotSyntaxDescriptor`:

```swift
@MainActor
func assertName(
    of user: User,
    is expected: (() -> String)? = nil,
    fileID: StaticString = #fileID,
    file: StaticString = #filePath,
    function: StaticString = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    assertInlineSnapshot(
        of: user.name.uppercased(),
        as: .lines,
        options: InlineSnapshotAssertionOptions(
            syntaxDescriptor: InlineSnapshotSyntaxDescriptor(
                trailingClosureLabel: "is",
                trailingClosureOffset: 0
            )
        ),
        matches: expected,
        fileID: fileID,
        file: file,
        function: function,
        line: line,
        column: column
    )
}

@MainActor
struct NameTests {
    @Test func name() {
        assertName(of: User()) {
            """
            BLOB
            """
        }
    }
}
```

The label is the name of the closure parameter. The offset is its position among the trailing closures of the call, and starts at 0. If your helper takes another closure before it, use 1.

In an asynchronous test, `assertInlineSnapshotAsync` lets other work on the main actor continue while the snapshot is taken.
