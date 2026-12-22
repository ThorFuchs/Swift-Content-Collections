# Website example (Vapor + Liquid)

A small Vapor 4 site that renders Liquid templates from a Content Collections snapshot, using the separate `ContentCollectionsLiquid` adapter.

```bash
swift run Website serve                     # http://127.0.0.1:8080
CONTENT_ROOT=/path/to/content swift run Website serve
CONTENT_DATABASE=/path/to/blog.sqlite swift run Website serve
```

- By default the site loads the shared `../Blog/content` declarative project: Markdown posts with YAML frontmatter, YAML authors, JSON tags, output schemas and file-backed materialization. `CONTENT_ROOT` selects another root. The `content/` directory remains a legacy fixture for the ordinary routes.
- `CONTENT_DATABASE` reads the project from a SQLite database that [ImportBlog](../SQLite/README.md#two-consumers) wrote. Each refresh copies one revision and closes the database before anything is rendered. The pages are byte for byte the same.
- All routes read a [public snapshot](../Publication/README.md): a second load that holds only permitted posts, authors, tags and fields. Drafts and withdrawn posts have no page, and no filter or descriptor reaches them. An older post outside the recent list keeps its page.
- `templates/` holds the Liquid pages; `{% render "layout" %}` and the `content_ref` / `content_refs` filters resolve references from the snapshot without any I/O during rendering.
- Each request captures one complete snapshot, projection, resident environment and template set. In development a watcher reloads changes. A failed load or projection keeps serving the preceding generation with a diagnostic banner, as long as the draft and withdrawal flags can be read and still allow every served record; otherwise nothing is served until the content is repaired. Production responses do not include the diagnostic.
- `/articles` renders prepared records with output-schema descriptors and explicitly trusted local-author Markdown HTML. `swift run Website --render-static` renders the same complete bytes without starting the server. The host admits absolute HTTP and HTTPS author URLs, omitting malformed or unsupported values; escaping is separate, and neither policy is a general sanitizer.

It uses Vapor and Swift-Liquid directly. Swift-Liquid-Vapor can replace the hand-written `page` helper once it is released.
