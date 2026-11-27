# Blog example

A `content.json` manifest declares a TOML site document and three collections (Markdown posts with YAML frontmatter, YAML authors, JSON tags), references from posts to authors and tags, collection defaults (`draft: false`, `tags: []`) and two views (recent published posts, posts grouped by tag).

```bash
swift run Blog
swift run ResidentMarkdown  # trusted local Markdown rendered through a Liquid partial
```

`ResidentMarkdown` opts the local `posts` collection into an HTML flow-fragment
policy. The host must trust the authors and review the template placement; the
policy does not sanitize HTML.

Try breaking it: point a post's `author` at a missing slug (danglingReference), give a post `"date": 20261101` (schemaViolation), or add a `"sort"` on `/tags` to a view (viewEvaluation: arrays cannot be sorted).
