# S13 Native CLI commands and outcomes

## Invocation and authority

Executable/product `swift-content` belongs to ContentCLI. It is a finite command adapter over public library operations. It has no new content tag, renderer, site generator, package-private JSON evaluator or embedded shell. contracts/cli-commands-v1.json is the normative grammar: exact subcommands and named options, no ambiguous abbreviations or positional fallback. Unknown/duplicate options, missing values, invalid IDs and conflicting selections fail usage before source/store mutation. `--` ends option parsing only where the command explicitly permits an operand; V1 commands use named options and reject extra operands. UTF-8 argv/control-file bytes and aggregate count/length have explicit limits.

Control path arguments must be explicit absolute paths, interpreted by the CLI host under the invoking user's OS rights. There is no implicit cwd scan, home directory configuration, tilde expansion, wildcard expansion inside the executable, environment substitution or automatic plugin search. The shell may process arguments before invocation; that is outside the CLI grammar. Control reads use no-symlink regular-file checks and bounded immutable snapshots. Explicit authority files request scoped source/store/output capabilities; data cannot broaden them. Plan/request scope must be listed in authority.store.scopes, and the chosen store access role must allow that exact command. Roles are not an ordered privilege ladder. Output file paths are independently authorized by the CLI invocation/output grant and never borrowed from an input source grant.

Stock CLI includes the declared native format/provider roster and known fixed profile presets. Native FD/row/immutable-image/namespace/capture bindings require an actual configured CLI host bridge; unsupported mechanisms report capabilityUnavailable before source open. The CLI never fabricates an SQLite namespace lease merely from a pathname. TLS trust roots/credentials/native bindings are explicit host resources, not resolved by a source document. No root Liquid/Vapor dependency is introduced; rendering remains separately composed.

## Commands

| Command | Observable work | Mutating store effect |
|---|---|---|
| capabilities | Emit installed implementation/codec/platform/qualification inventory | None |
| plan check | Strict parse/structural/cross-reference diagnostics; report unadmitted status | None |
| plan admit | Resolve known complete codecs/defaults/capability/authority requirements; emit admitted report/preimage | None |
| store init | Exclusive creation of a chosen empty native store under S09 profile | New store only; never overwrite existing |
| prepare | Admit, acquire all required sources, materialize/qualify, persist and seal an inactive generation | Candidate/seal, active and frozen pins unchanged |
| validate | Same required source/materialization/schema/semantic/evidence checks in a bounded temporary candidate; no durable eligible seal | No activation or frozen-pin transition |
| activate | Execute exact request ID, sealed generation, full expected active/authority token and registered policy | S09 atomic CAS/idempotency transition only |
| activation status | Resolve an exact prior request disposition | Read journal/status only |
| inspect | Pinned catalog/manifest/active token/page or bounded redacted plan/evidence metadata | None |
| verify | Verify selected sealed byte/profile/artifact/evidence closure under explicit scope | None; no source refresh |
| export | Pinned exact JSON/page/tabular output under export request | None |

There is no prepare --activate or force-overwrite/widen flag. Activation is separately requested against a concrete reviewable seal and expected state. Library callers can compose those operations explicitly. `verify` proves internal integrity/known profile/receipt closure for the named generation, not upstream factual truth, freshness, common distributed snapshot or reexecution of all source checks. Partial verify scopes label exactly what was checked and cannot claim complete closure. `validate` must still close late provider/decoder/extractor/fanout evidence; it is not a schema-only prefix check. A primitive-only admitted plan can execute without JSONTransform; a required generic program remains dependency-gated.

## Mutation identity and uncertain outcomes

prepare requires an explicit new `--operation-file` path. Before opening sources or mutating the store, the host allocates trusted build/generation IDs, exclusively creates a bounded mode-0600 private operation record containing store/scope/build/generation/plan revision and syncs its bytes and parent-directory publication under the selected qualified filesystem profile. If that record cannot be created/synced, no operation starts. The record is not an accepted receipt or activation authority. Store build/generation status and original result receipts remain authoritative; the operation record lets a user identify a seal if final stdout/result-file delivery fails. Updating this external record is not part of a multi-file store transaction and never changes commit truth.

Activation request data already supplies the exact a1 request ID and full expected state. A retry uses identical request bytes/identity; changed fields with the same ID fail. A lost acknowledgement is resolved using activation status, not by allocating a new request or assuming rollback. Cancellation before a commit point aborts where supported; after a known commit it cannot revoke the committed generation. If commit outcome is unknown, report activationOutcomeUnknown with disposition unknown and exit 8 even if cancellation or output failure was also observed. A known conflict uses exit 9. S14 final diagnostic precedence must preserve these disposition facts.

Commands buffer/prepare structured success output before publishing it where possible, but durable mutation and a terminal/file response are separate systems. A successful seal/activation followed by EPIPE, disk-full or final report failure remains committed. Report outputFailure plus the known disposition on stderr if possible, use exit 7 for known committed result-delivery failure, and point to operation/request identity; never label it aborted. Uncertain durable state uses exit 8 and status reconciliation. A prepare execution failure may leave noneligible candidate scratch; active content and pins remain unchanged unless an explicit activation succeeded.

## Streams and exit codes

stdout carries exactly one machine JSON result or requested export bytes; progress/diagnostics go to stderr. No banners, colors, progress meters or human text mix into stdout. Diagnostic JSON lines are bounded, redacted and carry phase/code/operation identity/disposition; S14 supplies the shared full envelope while S13 fixes required fields in the CLI contract. Success result format is `swift-content-cli-result-v1`; plan-check success explicitly says unadmitted. A JSON status object is never appended to raw JSON/CSV/TSV payload. Secret authority/configuration snapshots are not dumped.

Exit codes: 0 complete command/output success; 2 usage; 3 configuration/schema/profile/dependency admission failure; 4 authorization/unsupported native capability; 5 source/target/semantic data rejection; 6 resource limit; 7 I/O/integrity/result-delivery failure with known disposition; 8 uncertain durable outcome; 9 activation conflict; 10 cooperative cancellation without signal. Handled SIGINT/SIGTERM use 130/143 unless uncertain commit requires exit 8. A final cancellation check precedes success result issuance, without rewriting a commit already made. Process crashes cannot promise a flushed diagnostic.
