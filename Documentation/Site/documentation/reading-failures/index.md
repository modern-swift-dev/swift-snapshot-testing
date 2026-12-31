---
title: "Read a failed snapshot"
description: "Find the reference, the new snapshot, and the difference, open them in a diff tool, and keep them on CI."
group: Guides
order: 2
---

# Read a failed snapshot

When a snapshot doesn't match, the test result says what differs and where both files are. This guide shows how to read it, for images and for text.

## Images

This is the failure of the card in [Getting started](/docs/swift-snapshot-testing/documentation/getting-started/), after `alignment: .leading` was removed from its `VStack`. The test attaches three images to its result:

| `reference.png` | `failure.png` | `difference.png` |
| --- | --- | --- |
| ![The profile card as it was recorded. The name Blob and the text Online now start at the same left edge.](reference.png) | ![The new profile card. The name Blob is centered above the text Online now.](failure.png) | ![The difference image. It is black, except for the letters of Blob at their old and new positions.](difference.png) |

In the difference image, a pixel that didn't change is black. The lighter a pixel is, the more its color changed. Here only the name moved. The symbol, the background, and the second line are the same.

If the two images have different sizes, the message says so:

```text
Newly-taken snapshot (292x174 pixels at scale 2.0) does not match reference (276x174 pixels at scale 2.0).
```

A different scale often means that the test ran on another simulator than the reference. See [Keep image snapshots stable](/docs/swift-snapshot-testing/documentation/stable-images/).

## Text

For text, the message contains the lines that changed. A line with `−` is in the reference, and a line with `+` is in the new snapshot:

```text
@@ −1,7 +1,7 @@
 {
   "id" : 1,
−  "name" : "Blob",
+  "name" : "Bob",
   "tags" : [
     "admin"
   ]
 }
```

The comparison is exact, except for the kind of line ending. If two lines look the same, they can differ in a character that isn't visible, and the message explains it. The test also attaches the text as `difference.patch`.

## Where the files are

The message starts with the paths of the reference and of the new snapshot:

```text
Snapshot does not match reference.

@−
"file:///…/__Snapshots__/ProfileCardTests/profileCard.1.png"
@+
"file:///…/ProfileCardTests-8497c828/profileCard.1.png"
```

- **In Xcode**, open the test in the Report navigator to see the attachments.
- **With `swift test`**, Swift Testing saves the attachments if you pass a folder that exists: `swift test --attachments-path failures`.

## Open the files in a diff tool

Instead of the two paths, the message can contain a command for your diff tool. Copy it into a terminal. `.ksdiff` is for [Kaleidoscope](https://kaleidoscope.app):

```swift
import SnapshotTesting
import Testing

@Suite(.snapshots(diffTool: .ksdiff))
struct FeatureTests {}
```

For another tool, write a closure that gets the path of the reference and the path of the new snapshot:

```swift
extension SnapshotTestingConfiguration.DiffTool {
    static let compare = Self {
        "compare \"\($0)\" \"\($1)\" png: | open -f -a Preview.app"
    }
}
```

SnapshotTesting only prints the command. It doesn't run it.

## Keep the new snapshots of a CI job

By default, a new snapshot that doesn't match goes to the temporary folder. Choose another folder with the environment variable `SNAPSHOT_ARTIFACTS`, and upload it at the end of the job:

```sh
SNAPSHOT_ARTIFACTS="$PWD/artifacts" SNAPSHOT_TESTING_RECORD=never swift test
```

With `xcodebuild`, write `TEST_RUNNER_SNAPSHOT_ARTIFACTS` and `TEST_RUNNER_SNAPSHOT_TESTING_RECORD`.

The folder has one subfolder for each test file: its name, and a code that keeps files with the same name apart.

You can also set the folder for one assertion with `SnapshotAssertionOptions().savingArtifacts(in:)`. Then missing references and the `.failed` mode don't write to the references either. The new snapshot goes to that folder instead.

## Other failures

| Message | What to do |
| --- | --- |
| `No reference was found on disk.` | If the snapshot was recorded, check the new file and run the test again. If not, the message says why, for example because recording is off. |
| `Record mode is on.` | Turn off the [record mode](/docs/swift-snapshot-testing/documentation/recording-snapshots/) `.all`. |
| `Two different snapshots use the same reference` | [Rename one of them](/docs/swift-snapshot-testing/documentation/naming-references/). |
| `Failed to serialize … as …` | The reference is not an image. A file from Git LFS that was not downloaded is a common reason. |
| `Exceeded timeout of … seconds` | See [Test web views and content that loads](/docs/swift-snapshot-testing/documentation/loading-content/). |
