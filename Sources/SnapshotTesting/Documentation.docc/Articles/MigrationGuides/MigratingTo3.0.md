# Migrating to 3.0

Replace the `CustomDump` module with `ModernCustomDump`.

## Overview

Version 2.0 added a module named `CustomDump`, which made it impossible to use this package together with
[`swift-custom-dump`](https://github.com/pointfreeco/swift-custom-dump). Version 3.0 renames the module and
its product to `ModernCustomDump`, so a project can depend on both packages.

You only need to change something if you use the `CustomDump` product of this package, or if you
customize how your own types appear in `.customDump` snapshots.

## Renaming the module

Depend on the `ModernCustomDump` product, and change your imports:

@Row {
  @Column {
    <!-- sample: not compiled, 3.0 removed this module -->
    ```swift
    // Before

    import CustomDump

    customDump(user)
    ```
  }
  @Column {
    ```swift
    // After

    import ModernCustomDump

    customDump(user)
    ```
  }
}

The functions and protocols keep their names.

## Customized types

`.customDump` snapshots only use conformances to the protocols of `ModernCustomDump`:
`CustomDumpStringConvertible`, `CustomDumpReflectable`, and `CustomDumpRepresentable`. A type that
conforms to the protocols of `swift-custom-dump` is dumped as if it had no conformance. Import
`ModernCustomDump` in the files that declare these conformances.

Nothing changes if you import `SnapshotTestingCustomDump` for its `.customDump` strategy, and don't
customize any type.
