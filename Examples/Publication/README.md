# Publication: one public read model

An editorial project holds more than its readers may see: drafts, withdrawn posts, notes, addresses. This
package derives a **public snapshot** from it and serves nothing else. It is host code over the
`ContentCollections` core. The library has no publication API and no new default: `ContentStore`,
`ContentLiquid` and `swift-content export` still work on the complete snapshot they are given.

```bash
swift run --package-path Examples/Publication PublicBlog            # output: expected-public-blog.txt
swift run --package-path Examples/Publication PublicBlog --export   # the public data as JSON
swift test --package-path Examples/Publication
```

## How it works

1. `ContentMemoryFileTree.capture` copies the editorial directory, so one refresh reads one set of files.
2. `PublicAuthorization.read` loads only the flags of posts, authors and tags.
3. The editorial project loads completely, with its own schemas, references and transforms.
4. `PublicBlog` writes the permitted records and fields into a second, in-memory content project and loads that.

Every list, group, detail page, ID lookup, reference, template and export reads the snapshot of step 4. A
private record cannot be reached by a fallback, because that snapshot was loaded from files that never contained it.
`Examples/Website` renders all its pages from it, live and static.

## The contract

| | Public | Private |
|---|---|---|
| Posts | `draft` is exactly `false` and `withdrawn` is absent or `false` | every other value, also one of the wrong kind |
| Post fields | `slug` (the ID), `title`, `date`, `author`, `tags`, body | all others, for example `editorNote` |
| Authors | used by a public post and not withdrawn: `slug`, `name`, `website` | others; `email`, `born` |
| Tags | used by a public post and not withdrawn: `slug`, `label` | others |
| Prepared articles | built from the public records with their own output schema | the editorial `articles` collection |
| Site document | not part of this read model | all of it |
| Source location | the logical file, such as `posts.json` | editorial paths and lines |
| Annotations | those of the public schemas | those of the editorial schemas |
| Generation | that of the public snapshot; private edits do not change it | the editorial generation |
| Diagnostics | none | `PublicationStore.failure`, for operators; it can quote private values |

The public schemas list the fields again and refuse all others (`additionalProperties: false`). A field that gets
past the selection by mistake fails the load.

**Relations.** A post's author is required. If the author is withdrawn, the whole public generation is rejected with
`danglingReference`; no post appears without its author. Tags are optional: a withdrawn tag is left out of the post.

**The page limit is not a permission.** `recentPosts` shows five posts. An older published post is still found by its
ID. A draft is found by neither.

**Native callers** that are trusted load the editorial project themselves and see every record and field.

## When a refresh fails

`PublicationStore` compares what it serves with what is allowed now:

`PublicationStore` is a target of its own (`PublicationControl`) and does not know the blog. [Examples/Reader](../Reader/README.md)
uses it with another output and another permission.

| The refresh fails, and … | Then |
|---|---|
| the flags were read and still allow every served record | the last output stays |
| a served post, author or tag is no longer allowed | nothing is served until a refresh succeeds |
| the flags cannot be read (a broken manifest, post, author or tag file, or an unavailable source) | nothing is served until a refresh succeeds |
| it was cancelled before the flags were read | nothing changes |

A post that is newly permitted takes nothing away, so it does not suppress the output. Refreshes are numbered before
they capture. One that started earlier and finishes later neither replaces newer output nor brings back a record that
a newer refresh found withdrawn. Until the refresh that carries a withdrawal has finished, the previous output is served.

**The host's responsibility.** The store only controls what it hands out. Responses already sent, a CDN or browser
cache, feeds, search indexes, files written by `--render-static` or `--export` and snapshots a caller still holds keep
the withdrawn record until the host purges or rebuilds them. Tie caches to the public generation, and delete generated
files when `current` becomes nil. Markdown HTML is copied from the editorial load: it is filtered by the same rules as
there, not sanitized again.
