# 0009 — Resident Markdown representations

Status: accepted, 28 November 2026.

**Context.** A validated snapshot already holds the original Markdown and its prepared HTML. The host needs to render that HTML through Swift-Liquid's closed-system profile without reparsing or inventing content.

**Decision.** The adapter may project `body` for explicitly selected collections under a host-supplied, versioned HTML flow-fragment policy. Its primary is `ContentBody.markdown`; its `.$html` is exactly `ContentBody.html`. The policy is the host's trust assertion, not a safety or provenance certificate. No other representations or descriptors are prepared. In flat mode `body` is reserved for selected collections; nested mode retains authored `data.body`.

**Consequences.** Ordinary projection and the existing `content` field stay unchanged. Missing bodies remain absent, and Liquid's native admission and rendering limits apply. The resident tree is constructed before admission; CC05 will address bounded temporary construction. Hosts must review authors and HTML placement; this decision does not add sanitization or context-sensitive autoescaping.
