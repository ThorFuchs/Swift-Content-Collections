# Blog example

A `content.json` manifest declares a TOML site document and three collections (Markdown posts with YAML frontmatter, YAML authors, JSON tags), references from posts to authors and tags, collection defaults (`draft: false`, `tags: []`) and two views (recent published posts, posts grouped by tag).

```bash
swift run Blog
swift run ResidentMarkdown  # trusted local Markdown rendered through a Liquid partial
swift run MaterializedArticles  # prepare and render articles from validated posts
```

`ResidentMarkdown` combines the `posts` schema's authored field annotations with
an HTML flow-fragment policy for the local Markdown bodies. The partial escapes
descriptor text explicitly. The host must trust the authors and review the HTML
placement; the policy does not sanitize HTML. The expected output is checked byte
for byte by `Scripts/qualify-examples.sh`.

`MaterializedArticles` adds a Swift-configured, single-source transform without
changing the manifest. It binds the already-declared author and tag references,
prepares names, URLs and labels, counts tags and validates the result against
`schemas/article.schema.json`. The published articles view
renders the output schema's title descriptor and the inherited trusted Markdown
body together. Its example links assume trusted local author URLs; HTML escaping is
not URL-scheme validation. The exact output is checked against `expected-materialized.html`.

Try breaking it: point a post's `author` at a missing slug (danglingReference), give a post `"date": 20261101` (schemaViolation), or add a `"sort"` on `/tags` to a view (viewEvaluation: arrays cannot be sorted).
