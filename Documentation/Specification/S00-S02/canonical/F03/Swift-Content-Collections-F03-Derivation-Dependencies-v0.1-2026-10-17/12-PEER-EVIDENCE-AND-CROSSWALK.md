# F-03 — Peer Evidence, Sources and Baseline Crosswalk

**External facts verified 17 October 2026.** The peers demonstrate requirements and design tensions; they do not prove our proposed system is implemented, fully compatible, or faster.

## 1. Peer findings

| Peer | Grounded behavior | What it teaches F-03 | Not an equivalence claim |
|---|---|---|---|
| **Jekyll** | Config `defaults` assigns values to scopes by path/type, with more-specific path overriding broader defaults and a page's own front matter overriding defaults. | Need ordered, auditable precedence/scope and change invalidation. | We do not promise exact Jekyll default matching or Liquid compatibility. |
| **Hugo** | Front matter `cascade` propagates fields to descendants unless overridden by the page or closer ancestor; target matching is available. | Inheritance is an explicit semantic operation, not the format decoder's responsibility. | No Hugo-specific page/bundle/taxonomy topology is introduced. |
| **Zensical** | Supports `.meta.yml` shared page metadata; navigation and blog views have staging. Compatibility documentation describes resolved metadata being used for nav-weight after other navigation processing. | Need dependency-ordered semantic inputs, delayed views and accurate missing-file invalidation. | No full Zensical workflow or MiniJinja runtime inside Content Collections. |
| **Astro** | `getCollection` supports filtered entry access and collection `reference()` expresses relations; optional schemas validate typed content. | Qualified references and view selection have clear precedent; reference lookup is not a new owning graph. | Astro's live and build-time loaders and TS compiler are separate scope. |

Primary sources:

- Jekyll defaults: <https://jekyllrb.com/docs/configuration/front-matter-defaults/>
- Hugo front matter/cascade: <https://gohugo.io/content-management/front-matter/>
- Zensical shared metadata/front matter: <https://zensical.org/docs/authoring/frontmatter/>
- Zensical compatibility metadata and nav-weight ordering: <https://zensical.org/docs/compatibility/mkdocs/plugins/>
- Zensical navigation: <https://zensical.org/docs/setup/navigation/>
- Zensical blog: <https://zensical.org/docs/setup/blog/>
- Astro content collections: <https://docs.astro.build/en/guides/content-collections/>

Source-code context from previous peer code review and local F-02 artifacts:

- `zensical/zensical`, workflow module: <https://github.com/zensical/zensical/blob/786383193ba87e7091456e3e30926375b1510127/crates/zensical/src/workflow.rs>
- `zensical/zensical`, ancestor metadata invalidation: <https://github.com/zensical/zensical/blob/786383193ba87e7091456e3e30926375b1510127/crates/zensical/src/compat/mkdocs/plugin/meta/admission.rs>
- `withastro/astro`, content synchronization, reference verification: <https://github.com/withastro/astro/blob/c75e89711a4935a0befea6f768842f6d6a9de2bb/packages/astro/src/content/content-layer.ts>

Caveat: Zensical's public metadata proposal [ZAP 002](https://zensical.org/spark/proposals/zap-002-metadata/) discusses additional future precedence needs; it is *not* evidence that its proposal is fully implemented. The F-03 recommended precedence is **ours**, authored and versioned, not a claimed exact reproduction of that proposal.

## 2. Crosswalk with previously accepted/proposed architecture

| Prior baseline | F-03 retains | F-03 adds / sharpens |
|---|---|---|
| Main Architecture v0.1 | Schema-qualified content compiler, views by entry refs, no general content graph | Explicit dependency graph of build operations |
| Acquisition Constitution v0.1 | Host source grants, exact Source JSON normalization, provenance, finite budgets | Derived operations cannot bypass authority |
| Acquisition Seam v0.2 | Stage receipts, no premature source certification | Stage DAG can consume only qualified input receipts |
| Source-to-Seal E2E 13 cases | UC-06/07/09 remain open logical boundary cases | Explicit inheritance/join/view/invalidation contracts |
| F-01 | Source origin facts separate from Source JSON | Scope binder uses only admitted facts and reads negative scopes |
| F-02 | Unique source owner, branch isolation, bounded fanout | Dependencies declared before open, no arbitrary dynamic feed |
| F-04 (next) | Target-only mandatory schema and synthetic schema semantics | F-03 stage fingerprints anticipate schema-version changes; does not decide weakness policy |
| F-05 (later) | Source verification vs consistency vs activation separate | F-03 does not promote weak consistency because a join succeeded |

## 3. Proposed constitutional delta

Append `SCC-F03-001`…`SCC-F03-018` as a focused logical amendment after review. **Do not silently replace** source-authority, target-schema or publication guarantees from older documents; note any unresolved API-level tension in the decision register. The present packet does not itself ratify these amendments.
