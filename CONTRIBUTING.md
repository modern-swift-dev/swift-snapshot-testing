# Contributing

## Documentation

The guides are Markdown files in [`Documentation/Site`](Documentation/Site), with their pictures beside them. The API reference comes from the DocC catalogs and the documentation comments in `Sources`. The [central documentation repository](https://github.com/modern-swift-dev/docs) builds both into the website. Its [README](https://github.com/modern-swift-dev/docs/blob/main/README.md) explains how guides are organized and how to preview them. A change appears on the website after the next release of this package.

The README of this repository only introduces the package. Put everything else in a guide. Don't repeat a DocC article in a guide: link to it.

Pictures are real snapshots. Copy them from `Tests/**/__Snapshots__`, or from the attachments of a test run: `swift test --attachments-path <folder>`.

### Samples

Run `make test-docs` on a Mac after changing the documentation or public API. It compiles every `swift` block of the README, the site pages, the DocC catalogs, and the documentation comments for iOS. The first run also builds the package.

The blocks of a site page belong together, so a block can use what the page showed before it. Everywhere else, each block is compiled by itself. All blocks can use the declarations of [`Documentation/SampleSupport.swift`](Documentation/SampleSupport.swift) without showing them. Show the imports in the first block of a site page. Without any import, a block gets the usual ones.

A block with the title `Package.swift` is compiled as arguments of `Package(name:)`. A comment on the line before a block changes how it is checked:

- `<!-- separate example -->` starts over on a site page.
- `<!-- sample: macOS -->` compiles it for macOS.
- `<!-- sample: manifest -->` compiles it as arguments of `Package(name:)`.
- `<!-- sample: not compiled, <reason> -->` skips a block that is incomplete, or shows removed API.

CI runs the same check on Linux, which has no SwiftUI, UIKit, or AppKit. There, a site page with a block that imports one of them is only checked for syntax errors, up to the next `<!-- separate example -->`. So are the DocC blocks of `SnapshotTesting` and `SnapshotPreviews` without an import. Run the check on a Mac too.
