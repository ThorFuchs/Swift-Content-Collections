# 0010 — Authored property descriptors

Status: accepted, 28 November 2026.

**Context.** Liquid consumers need selected authored field labels and deprecation notes from the schemas that validated their snapshot, without an effective-schema compiler or filesystem reads at render time.

**Decision.** Capture direct top-level property `title`, `description` and `deprecated` annotations once per shared authored schema and retain the compact, exact-keyed catalogue in each successful snapshot. The adapter may explicitly select collections and admit descriptors on present authored data fields using Swift-Liquid's public limits. The same environment may independently enable the Markdown policy.

**Consequences.** Absent annotations and fields remain absent, including distinct false and empty values. References, composition, nested properties, items and inferred schema facts are not traversed or synthesized. Descriptor text is ordinary author text, not qualified HTML. No compiled validator is retained solely for the catalogue; CC05 remains responsible for temporary projection construction bounds.
