# ``InlineSnapshotTesting``

Powerfully convenient snapshot testing.

## Overview

[Snapshot Testing][swift-snapshot-testing] writes the snapshots it generates directly to disk
alongside the test files. This makes for compact test cases with single line assertions...

```swift
assertSnapshot(of: value, as: .json)
```

...but can make verification more cumbersome: one must find the corresponding file in order to
verify that it matches their expectation. In this case, if the above assertion is the second one in
a `testMySnapshot()` method in a `MySnapshotTests.swift` file, the snapshot will be found at:

```sh
$ cat __Snapshots__/MySnapshotTests/testMySnapshot.2.json
{
  "id" : 42,
  "name" : "Blob"
}
```

Inline Snapshot Testing offers an alternative approach by writing string snapshots directly into
the test file. This makes it easy to verify a snapshot test at any time, since the value and
snapshot sit next to each other in the assertion. One can `import InlineSnapshotTesting` and rewrite
the above assertion as:

```swift
assertInlineSnapshot(of: value, as: .json)
```

And when the test is run, it will automatically insert the snapshot as a trailing closure to be used
by future test runs, and fail:

```swift
assertInlineSnapshot(of: value, as: .json) {  // ❌
  """
  {
    "id" : 42,
    "name" : "Blob"
  }
  """
}
```

```
❌ failed - Automatically recorded a new snapshot. Difference: …

  @@ −1,1 +1,4 @@
  −
  +{
  +  "id" : 42,
  +  "name" : "Blob"
  +}

Re-run "testMySnapshot()" to assert against the newly-recorded snapshot.
```

### When snapshots are written

Recorded snapshots are kept in memory, and are written into the test files once, when the test process
exits. If the process crashes or is stopped before that, everything it recorded is lost, also the
snapshots of tests that already reported "Automatically recorded a new snapshot". Fix the crash and run
the tests again to record them.

A `nil` value has no snapshot. An assertion without a closure passes for it, and nothing is written.

A snapshot is only written into the assertion that recorded it. All other snapshots are still written if
that isn't possible, and the test process prints an error with the file, line and test before it exits.
This happens when:

- The file changed since the test was built, and the assertion can't be found with certainty. Other test
  processes also change it: `swift test --parallel` runs each XCTest in its own process, and
  `--skip-build` keeps the old build. Run the tests again without these options to record the rest.
- The expectation is not a closure, or it has comments that would be lost.
- The call of a custom helper has a closure that may not be the snapshot. A closure is the snapshot if it
  has the label of the helper's ``InlineSnapshotSyntaxDescriptor``, or if it is where the descriptor's
  offset says. Write the snapshot with its label if the call leaves out an earlier closure.
- The file can't be read or written.

```
MySnapshotTests.swift:12:25: error: The inline snapshot recorded by "testMySnapshot()" was not written. …
```

An assertion that runs several times, for example in a loop or in a parameterized test, records one
snapshot if the value is always the same. If the values differ, the test fails and nothing is written.

> Warning: When a snapshot is written into a test file, the undo history of the test file in Xcode
> will be lost. Be careful to avoid losing work, and commit often to version control.
>
> We would love for this to be fixed. Please [file feedback][apple-feedback] with Apple to improve
> things, or if you have an idea of how we can improve things from the library, please
> [open an issue][issues] or [a pull request][pull-requests].

[apple-feedback]: https://www.apple.com/feedback/
[issues]: https://github.com/modern-swift-dev/swift-snapshot-testing/issues
[pull-requests]: https://github.com/modern-swift-dev/swift-snapshot-testing/pulls
[swift-snapshot-testing]: https://github.com/modern-swift-dev/swift-snapshot-testing

## Topics

### Essentials

- ``assertInlineSnapshot(of:as:message:options:matches:fileID:file:function:line:column:)``
- ``assertInlineSnapshotAsync(of:as:message:options:matches:fileID:file:function:line:column:)``
- ``InlineSnapshotAssertionOptions``

### Writing a custom helper

- ``InlineSnapshotSyntaxDescriptor``
