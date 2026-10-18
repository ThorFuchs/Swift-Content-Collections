# F-02 — Cross-check Against the Full 13-Case Source-to-Seal Atlas

The original test is preserved: the proposed F-02 design only addresses the *fan-out/coordinated single-owner streaming* seam, not the correctness of all source formats, schemas, inherited metadata, remote snapshots, or publisher outputs. Each row specifies the actual role of fan-out and its limiting risk.

| Case | Fan-out demand and plan | Result of F-02 contract |
|---|---|---|
| **UC-01** Plain CSV | One target, no fan-out; stream rows, zero-copy sharing not required | Degenerate one-branch plan; no new overhead required |
| **UC-02** Identified CSV products | One target with SKU identity index, no native fan-out | Identity remains semantic downstream; receipt independent |
| **UC-03** Keyed authors JSON | One target; enumeration of source JSON map is `JSONTransform`, not router computation | Key/value pairs preserved; deterministic order must be declared |
| **UC-04** TOML/YAML singleton | One document target; may need bounded complete-root construction | F-02 does not solve non-JSON-native values; profile may reject |
| **UC-05** Markdown posts | Many files feed one posts target; a secondary title index may also use same files | Files streamed once where compatible; F-01 origin bound per requesting branch only |
| **UC-06** Metadata hierarchy | Markdown and ancestor metadata may feed documents plus navigation views | F-02 can fan out inputs; inheritance ordering/dependencies remain F-03 |
| **UC-07** Blog ecosystem | Posts feed main posts collection plus category/archive view derivations | Fan-out possible; view identity/order and cross-collection dependencies remain F-03 |
| **UC-08** Nested JSON → settings/authors/articles | One JSON root, three declared structural selectors, three target schemas | **Primary F-02 exemplar.** One parse, independent branch views; shared completion gate |
| **UC-09** CSV + Markdown + authors JSON | A single source may contribute to multiple joins/views; three different sources coexist | F-02 covers reuse of each source stream; multi-source join, cardinality and consistency are F-03/F-05 |
| **UC-10** Authored-schema JSON document | One entire-root branch; optionally a second extracted records branch | Full-root subscriber may force bounded staging even if others select narrow paths |
| **UC-11** Remote paginated catalog | Several consumers may select different pages/fields from one paginated session | Routing can coordinate; snapshot and page consistency policy is F-05 |
| **UC-12** Empty records corpus | 0 emitted source records, but branch still receives completed logical `[]` | All branch completion receipts exist; schema weakness remains F-04 |
| **UC-13** Mixed-content XML document | One complete tree or several nested subtree views | Exact ordered projection profile still required; F-02 routes but doesn't invent XML semantics |

## Complete UC-08 walkthrough

**Input** `fixtures/UC08-library-source.json`:

```json
{
  "site": {"title": "Research Library", "locale": "en"},
  "authors": [{"id": "ada", "name": "Ada"}, {"id": "ben", "name": "Ben"}],
  "articles": [{"id": "time", "title": "The Shape of Time", "authorId": "ada"}]
}
```

**Authored intent** (`fixtures/UC08-plan.json`): target `siteSettings` is a document rooted at original `/site`; `authors` and `articles` are records arrays rooted at their corresponding arrays, each indexed by its `id` field.

**At plan time:** compilation collects all three consumers and their exact JSON Pointer selectors, checks host grants, ensures matching `json-strict-v1` profile and resolves their union `{ /site, /authors, /articles }`. A fourth branch, if introduced dynamically after acquisition starts, requires a new plan/build; it does not hijack the live session.

**At read time:** one authorized reader and one strict decoder validate the requested source verification scope. The branch dispatcher routes original values, original pointers and F-01 provenance as appropriate. It may complete individual branch *candidates* in any supported scheduling order, but retains a single source attempt/receipt identity.

**At branch materialization:** settings produces the exact document `{"title":"Research Library","locale":"en"}`; authors produces an ordered array with two elements; articles produces an array with one element. Each receives independent schema compilation/validation and semantic identity qualification. The article-to-author link is checked after both collections are built.

**At terminal completion:** provider, decoder, extractor, fan-out routing and each branch transform must all complete. The generation seal then activates one immutable generation with all three collections. No branch can be independently published from this candidate if another branch fails.

**Negative:** if a trailing malformed JSON token follows the `articles` array, all provisional branch outputs must fail under whole-source verification. If `/authors` is absent, the required authors selector fails without inventing an empty array. If two branches select the same `/articles` subtree, both receive the data or the build fails under bounded retention—not one silent omission.

## F-01 interoperation note

When `posts/research.md` is routed to two materializations, one may explicitly expose `origin.fileStem` to create a slug while the other uses only the source's `{frontMatter,body}` JSON. Their source-file read can still be shared, but the fact projection and its limits belong to the requesting branch only; the F-01 origin does not pollute Source JSON for all branches.
