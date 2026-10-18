# F-03 — Scoped Metadata Inheritance

## 1. Why it is not an adapter feature

`docs/guide/.meta.yml` parses to Source JSON by its YAML projection profile. `docs/guide/start.md` parses into `frontMatter` and `body` by Markdown projection. Which metadata applies, who overrides whom, and how fields merge are *authored content materialization semantics* and therefore run through explicit JSONTransform plans—not the YAML or Markdown decoders.

F-01 supplies an approved `origin.logicalRelativePath` input when the developer intends ancestor-scope selection; the physical filesystem path remains private. Scope resolution is a **plan compiler/binder concern**: produce a finite, ordered set of JSON layers with proven origins; merge content under JSONTransform. The binder must never itself become a general merge/query evaluator.

## 2. Example

```
docs/.meta.yml                -> {"lang":"en","layout":"docs","tags":["general"]}
docs/guide/.meta.yml          -> {"layout":"guide","audience":"developer"}
docs/guide/start.md frontMatter -> {"title":"Start","layout":"special"}
```

An authored `ancestor-metadata` rule, with `root-to-leaf` scope and `page-frontmatter-wins` precedence, constructs the declared **named, aligned inputs** `[global, guide, page]`. With rightmost-overrides / arrays replace, effective metadata is:

```json
{"lang":"en","layout":"special","tags":["general"],"audience":"developer","title":"Start"}
```

The resulting post record is not the unioned inputs automatically: the developer's JSONTransform plan decides where `metadata`, `body`, `title`, etc. go into target JSON. The target schema then qualifies the materialized record.

## 3. Authoring dimensions that must be explicit

| Axis | Recommended v0.1 choice | Why |
|---|---|---|
| Scope | Logical relative path, segment-aware descendant matching | `guide` must not match `guidelines` |
| Rule order | Root → closer ancestor → document front matter | Deterministic, intuitive; alternatives may be authored |
| Same-priority conflicts | Fail unless an explicit deterministic total order resolves them | Avoid filesystem enumeration-last-wins |
| Object collision | Replace by default; optionally recursive object merge when declared | No accidental nested transformation |
| Arrays | Atomic replacement by default | No implicit concatenation, de-dup or set meaning |
| Missing field | No override | Preserve absence vs null |
| Explicit `null` | Real value that overrides when allowed | Never treat null as missing |
| Deletion | Separate, authored transform operation | No invented deletion semantics for null |
| Path normalization | Versioned logical path segmentation; reject `..`, escapes, ambiguous aliases | Host root confinement and deterministic scope |
| Unrelated metadata change | No invalidation of unrelated descendants when dependency proof exists | Incremental correctness |
| New metadata file inserted | Invalidate every affected page even if none previously depended on this file | Negative dependency/ancestor-scope watch |

If a chosen merge policy is unsupported by the qualified JSONTransform API, the plan must fail qualification or use a proven equivalent compiled JSONTransform expression; no temporary handwritten Swift content merge evaluator may silently become the implementation.

## 4. Meaningful variations

Jekyll supplies scoped front-matter defaults with more-specific scope and page front matter overrides. Hugo has explicit cascaded front matter, where a closer ancestor/page can override earlier cascade. Zensical has shared metadata files and staged navigation-derived titles. **We intentionally do not claim byte-for-byte compatibility with any of them.** A compatibility profile, if ever added, requires its own normative precedence tests and version.

Some document titles may be discovered only after Markdown analysis (e.g. first heading); this is a separately declared versioned **preparation fact producer** feeding the target JSON plan, not a side effect of the adapter or a hidden renderer callback. Navigation-specific title overrides may be applied to a *derived navigation view* without mutating the already-qualified article title. If a prepared fact changes the canonical target content, the value must be materialized and schema-qualified before sealing.

## 5. Dependencies

For `docs/guide/start.md`, depend on the content source, explicit origin path binding, every applicable present `docs/.meta.yml` and `docs/guide/.meta.yml`, **and the scope census capable of noticing absent closer metadata**. Merely recording positive file dependencies would miss a newly created `docs/guide/sub/.meta.yml` for a nested page.

A page rename changes path-scope matching, origin-based IDs/fields if declared, and downstream navigation/views. The compiler must invalidate the appropriate dependency closure even when the Markdown body bytes are unchanged.
