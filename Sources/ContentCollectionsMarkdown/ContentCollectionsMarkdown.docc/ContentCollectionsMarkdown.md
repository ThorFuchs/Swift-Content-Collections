# ``ContentCollectionsMarkdown``

Load Markdown files with frontmatter as content entries.

## Overview

Each Markdown file is one record. The frontmatter between the opening `---` and the next
`---` or `...` line becomes the entry's data and is validated against the collection's
schema. The rest of the file is the body: `ContentBody` keeps the exact
Markdown source and the HTML that Swift-GFM renders with GitHub Flavored Markdown
extensions.

The frontmatter text is decoded by a `ContentFrontmatterDecoder`. Add
`ContentCollectionsYAML` for YAML frontmatter.

```swift
import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsYAML

let configuration = ContentConfiguration(collections: [
    .records("posts", sources: [.directory("posts", matching: "*.md")],
             format: .markdown(frontmatter: .yaml),
             schema: "schemas/post.schema.json", id: .fileStem),
])
let snapshot = try await ContentLoader(root: contentRoot, configuration: configuration).load()
for post in try snapshot.records("posts") {
    print(post.id ?? "-", post.body?.html ?? "")
}
```

In a `content.json` manifest, register the format with its frontmatter decoders and name
the decoder in each collection:

```swift
let formats = ContentFormatRegistry.standard
    .registeringYAML()
    .registeringMarkdown(frontmatter: ["yaml": .yaml])
let store = ContentStore(root: contentRoot, formats: formats)
```

```json
"format": { "markdown": { "frontmatter": "yaml", "rawHTML": false, "requireFrontmatter": false } }
```

### Rules

- A file without frontmatter, or with empty frontmatter, has data `{}`. Set
  `requireFrontmatter` to make a missing block a `decode` error. An unclosed fence is
  always an error.
- Raw HTML in the Markdown is filtered unless `allowRawHTML` is set. Neither mode is a
  full HTML sanitizer: render bodies only from authors you trust.
- The full mapping rules are in SPEC.md §6 of the repository.

## Topics

### Format

- ``MarkdownContentFormat``
