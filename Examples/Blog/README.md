# Blog example

A `content.json` manifest declares a TOML site document and three collections (Markdown posts with YAML frontmatter, YAML authors, JSON tags), references from posts to authors and tags, collection defaults (`draft: false`, `tags: []`) and three views (prepared articles, recent published posts, posts grouped by tag).

```bash
swift run Blog
swift run ResidentMarkdown  # trusted local Markdown rendered through a Liquid partial
swift run MaterializedArticles  # prepare and render articles from validated posts
swift run PreparedArticles      # one post as validated record, prepared article and list entry; output: expected-prepared.txt
swift test
```

`ResidentMarkdown` combines the `posts` schema's authored field annotations with
an HTML flow-fragment policy for the local Markdown bodies. The partial escapes
descriptor text explicitly. The host must trust the authors and review the HTML
placement; the policy does not sanitize HTML. The expected output is checked byte
for byte by `Scripts/qualify-examples.sh`.

The manifest declares `articles`, its ordered author and tag bindings, and the
`publishedArticles` view. `transforms/article.jq` prepares names, URLs and labels,
counts tags and validates the result against `schemas/article.schema.json`.
`MaterializedArticles` loads the manifest through `ContentStore` with no programmatic
materialization injection. The published articles view
renders the output schema's title descriptor and the inherited trusted Markdown
body together. Its example links assume trusted local author URLs; HTML escaping is
not URL-scheme validation. The exact output is checked against `expected-materialized.html`.

`PreparedArticle` holds what native Swift and Liquid share: a `Decodable` model and the card template. The tests load
variants of this project: several tags, no tags, an author without a website and one with an explicit null, no posts at
all, a missing author, a duplicate ID and a transform that breaks its schema. The transform turns a missing and a null
website into the same null. That is the only place where the two are merged.

Try breaking it: point a post's `author` at a missing slug (danglingReference), give a post `"date": 20261101` (schemaViolation), or add a `"sort"` on `/tags` to a view (viewEvaluation: arrays cannot be sorted).

`legacy-content.json` preserves the earlier no-materialization configuration for the
generation migration witnesses. `Scripts/legacy-generation-oracle.py` independently
reconstructs both the historical digest and its V2 replacement. Transform paths are root-relative regular files;
they are read during a load, not during manifest decoding. The filesystem is assumed
to be trusted against adversarial concurrent replacement.
