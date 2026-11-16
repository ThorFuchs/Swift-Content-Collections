# Website example (Vapor + Liquid)

A small Vapor 4 site that renders Liquid templates from a Content Collections snapshot, using the separate `ContentCollectionsLiquid` adapter.

```bash
swift run Website serve                     # http://127.0.0.1:8080
CONTENT_ROOT=/path/to/content swift run Website serve
```

- `content/` has the same Markdown posts (YAML frontmatter), YAML authors and JSON tags as the Blog example, configured by `content/content.json`. Post bodies render with `{{ post.content }}`.
- `templates/` holds the Liquid pages; `{% render "layout" %}` and the `content_ref` / `content_refs` filters resolve references from the snapshot without any I/O during rendering.
- In the development environment a watcher polls the content tree once a second and reloads on change. Break a file (for example point a post's `author` at a missing slug): the previous snapshot keeps serving and every page shows the collected errors in a banner until the content is fixed.

It uses Vapor and Swift-Liquid directly. Swift-Liquid-Vapor can replace the hand-written `page` helper once it is released.
