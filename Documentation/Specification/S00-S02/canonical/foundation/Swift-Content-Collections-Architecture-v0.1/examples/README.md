# Illustrative content compiler and Liquid example

**These fixtures are conceptual; they are not a runnable SwiftPM example** and do not establish a valid implemented `x-content` extension or Liquid `.$` syntax. The strict JSON files are syntactically valid examples of a proposed declaration format. `article.schema.json` uses `x-content` as an **illustrative custom Content Schema extension** whose semantics and final syntax are not released.

- `collection-manifest.json`: proposed host/CLI manifest; root-relative paths assume a future example project and are not resolved here.
- `author-ada.json`, `article-introduction.json`: source records. A preparation plan resolves `author_id` into a typed author relation, normalizes article fields, and prepares the required representations.
- `author.schema.json`, `article.schema.json`: authored Draft 2020-12 documents with descriptions. Standard schema validation ignores `x-content` unless a separate Content compiler enforces its chosen profile.
- `views/article-detail.liquid`: proposed extended Swift-Liquid markup using `.$htmlText`, `.$descriptor`, `.$html`, plus standard `for`/`else` and explicit `escape`.
- `views/article-card.liquid`: use with explicit partial bindings.

**Intent:** Demonstrate author ergonomics and architectural boundaries before API shape is decided. No compile, render, sanitizer or schema test is claimed as passing.
