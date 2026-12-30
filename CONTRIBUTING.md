# Contributing

## Documentation

Edit the Markdown pages in `Documentation/Site/` or the DocC catalogs beside their Swift targets.
Keep code examples and module-specific guides in this repository. Site pages use YAML `title` and
`description` fields. The central build replaces `{{version}}`, `{{releaseDate}}`, and `{{releaseURL}}`
with the latest published release data.

Run `make test-docs` after changing documentation or public API. It compiles every `swift` block of the
README, the site pages, the DocC catalogs, and the doc comments for iOS. Blocks can use the declarations of
[`Documentation/SampleSupport.swift`](Documentation/SampleSupport.swift) without showing them. Blocks
without an import get the usual ones. Put a comment on the line before a block to change how it is checked:

- `<!-- sample: macOS -->` compiles it for macOS.
- `<!-- sample: manifest -->` compiles it as arguments of `Package(name:)`.
- `<!-- sample: not compiled, <reason> -->` skips a block that is incomplete, or shows removed API.

The [central documentation repository](https://github.com/modern-swift-dev/docs) owns the shared
Astro theme, DocC generation, previews, and daily publication. Follow its
[build and preview instructions](https://github.com/modern-swift-dev/docs/blob/main/README.md) to review changes.
Commit documentation sources here; generated HTML is published centrally.
