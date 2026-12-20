# ``ContentCollectionsYAML``

Load YAML data files and decode YAML frontmatter.

## Overview

YAML is read with Swift-YAML under the YAML 1.2 core schema and mapped to exact JSON:
keys must be strings, numbers keep their exact decimal text, timestamps and other
non-core scalars stay strings, anchors are expanded within the content limits, and
duplicate keys or custom tags are errors.

```swift
import ContentCollections
import ContentCollectionsYAML

let configuration = ContentConfiguration(collections: [
    // One file per author; a file may also hold several `---` separated documents.
    .records("authors", sources: [.directory("authors", matching: "*.yaml")],
             format: .yaml, schema: "schemas/author.schema.json", id: .field("/slug")),
    // One file whose root is a sequence; each element is a record.
    .records("tags", sources: [.file("tags.yaml")],
             format: .yaml(layout: .array), schema: "schemas/tag.schema.json", id: .field("/slug")),
])
```

For a manifest, add the format to the registry with
``ContentCollections/ContentFormatRegistry/registeringYAML()`` and write `"format": "yaml"`
or `"format": { "yaml": { "layout": "array" } }`.

The same target provides ``YAMLFrontmatterDecoder`` for Markdown files:
`.markdown(frontmatter: .yaml)` in Swift, or
`registeringMarkdown(frontmatter: ["yaml": .yaml])` for manifests.

## Topics

### Data files

- ``YAMLContentFormat``

### Frontmatter

- ``YAMLFrontmatterDecoder``
