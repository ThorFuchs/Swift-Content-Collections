# F-05 — Fail-Closed Behavior and External Publication

## 1. Candidate errors are not publication events

An erroneous source record, exhausted quota, late EOF/transport failure, unread malformed tail under whole-source policy, failed join, missing author, duplicate ID, invalid compiled schema, absent required representation, unverified dependency closure or missing immutable blob must **reject** the generation candidate.

The already active generation stays visible. An error is recorded with bounded diagnostics and stable IDs; no source stream returns success after cancellation, no branch can silently skip a malformed row without explicit quarantine policy, and no prior-generation cache hit may override changed dependencies.

## 2. Policy insufficient is distinct from data invalid

If an application demands a coordinated snapshot but only has completed independent HTTP responses, the candidate may be structurally valid and semantically qualified. It nevertheless **cannot seal under that policy**. This is `consistencyInsufficient`, not `invalidJSON` or `failedSchemaValidation`.

Similarly, a source physically stopped after selected pages may be eligible for selected-scope coverage but not a whole-source claim. The system should explain which obligation was unmet and, where safe, which policy or source capability would be required.

## 3. Activation conflict is distinct from validation failure

An already sealed candidate can lose a compare-and-swap race with another active generation. That is `activationConflict`: do not rewrite the candidate to appear to satisfy the new predecessor or silently force its activation. A follow-on build/rebase may reuse qualified immutable artifacts **only after** rechecking schema authority, consistency/coverage and F03 dependencies against the new active state.

## 4. Provider vs publisher scope

A Content Generation seal does not create a website, choose a route, guarantee HTML attributes are escaped for arbitrary contexts, upload assets to a CDN, or give all remote consumers an instantaneous cutover.

A publishing host may build a `PublishedRelease` from a pinned generation and then validate routes, links, target filesystem constraints, asset references, templates, HTML context policies, deployment consistency, remote cache invalidation and release activation. A failure at this point is a separate publishing failure. Depending on the host architecture, users may still see an older successfully deployed release while the Content Generation's active pointer has advanced.

Jekyll, Hugo, Astro and Zensical differ in precisely these publisher-specific behaviors. Content Collections owns the qualified data generation; a Jekyll- or Zensical-equivalent publisher owns its own output graph and release guarantees.

## 5. Security boundaries

- Host source grants control file, network and database access; a manifest request never upgrades grant rights.
- Provider return values and remote integrity fields are not self-authenticating witnesses. Strong cryptographic checks protect against accidental or adversarial byte changes only under clearly defined trust assumptions.
- Do not expose credentials, raw full absolute file paths, private signed URLs or bearer tokens in public seal metadata.
- Source-native selection cannot be used to bypass provider-level authorization; returned scopes must be subsets of grants.
- A qualified content record may still contain unsafe information for a specific output context; HTML and asset preparation policies are separate from JSON Schema validation.
- Determinism and provenance make claims inspectable but do not imply that the underlying source was truthful or benign.

## 6. Failure taxonomy

| Domain | Typical typed errors |
|---|---|
| Plan | missing source, bad selector, incompatible root shape, invalid stage DAG, unsupported profile |
| Authority | unauthorized grant/scope, untrusted source-fact binding, untrusted witness |
| Acquisition | canceled, scope incomplete, late decode error, failed selected enumeration, checksum mismatch |
| Consistency | revision changed, snapshot lost, insufficient coordinated witness, replay mismatch |
| Materialization | transform error, nondeterministic selector, missing field, over-budget sort/join |
| Schema | compiled-schema failure, invalid target, unsound bootstrap inference, unapproved evolution |
| Semantics | duplicate IDs, unresolved reference, invalid inherited precedence, invalid view membership |
| Representation | required body/asset missing, disallowed HTML context, integrity failure |
| Dependencies | stale cached artifact, unknown negative dependency, membership closure missing |
| Sealing | incomplete proof DAG, mismatched plan/build receipt, missing staged blob, corrupted manifest |
| Activation | stale expected generation, storage failure, crash recovery failure |
| Publication | output collision, deployment failure, release-pointer conflict, CDN/asset rollout issue |

## 7. No unilateral strength upgrading

A host may supply strict publication policies and downstream constraints; those cannot be satisfied by rewriting evidence. For example, a new `Content-Digest` header verified against bytes of page 3 cannot transform pagination pages 1–3 into a coordinated source snapshot. Each requirement must be met by the appropriate stage authority.
