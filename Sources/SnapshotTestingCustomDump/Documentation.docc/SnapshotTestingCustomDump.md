# ``SnapshotTestingCustomDump``

Compare values as readable text with a custom dump snapshot strategy.

## Overview

This module adds the `.customDump` strategy to `Snapshotting`. It writes a value in the format of
the `customDump` function from `ModernCustomDump`, and compares that text line by line.

Add the `SnapshotTestingCustomDump` product to your test target and import it next to
`SnapshotTesting`:

```swift
import SnapshotTesting
import SnapshotTestingCustomDump

assertSnapshot(of: user, as: .customDump)
```

The strategy also works with `assertInlineSnapshot` from `InlineSnapshotTesting`.

To change how a type appears in a snapshot, import `ModernCustomDump` and conform the type to one of
its protocols, such as `CustomDumpReflectable`. Conformances to the protocols of
`swift-custom-dump` are not used.

## Topics

### Strategies

- ``SnapshotTesting/Snapshotting/customDump``
