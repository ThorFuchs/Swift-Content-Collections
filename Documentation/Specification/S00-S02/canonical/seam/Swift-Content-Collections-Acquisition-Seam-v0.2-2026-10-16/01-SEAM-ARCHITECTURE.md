# Swift Content Collections — Acquisition Seam Architecture v0.2

**Status:** Proposed architecture for review, not a frozen public Swift API or an implementation completion claim.  
**Date:** 2026-10-16  
**Supersedes:** The provisional stream-type sketches in Acquisition Constitution v0.1 Annex A **only where explicitly refined**; retains all AC-001–AC-080 laws.  
**Scope:** `ContentSourceEnvelope`, `ContentSourceSession`, exact decoder-to-record handoff, completion, ownership, provenance, and their interface to JSON normalization.

## 1. Executive recommendation

The acquisition seam has **three independent stages that must complete together**: (1) authorized provider reading, (2) grammar/format decoding, and (3) declared record extraction. Each may produce useful intermediate data before reaching its terminal state. **No intermediate progress may be represented as successfully completed acquisition.**

The main types have deliberately different lifetimes and ownership:

| Concept | Meaning | Mutable? | External publication? |
|---|---|---:|---:|
| `ContentSourceSpecification` | Host-supplied source plan, format, extractor and policies | No | No |
| `ContentSourceGrant` | Host authority scoped to a source and allowed operations | No | Never serialized/rendered |
| `ContentSourceHeader` | Start-of-read, declared profile, preliminary observations | No (snapshot) | Diagnostic only |
| `ContentSourceSession` | Unique consumption/cleanup authority for one source attempt | Yes; one owner | Never |
| `ContentSourceRecord` | Unqualified extracted record, typed provenance, provisional origin | No | Not a Content Entry |
| `ProviderCompletion` | Full provider read, transfer integrity, source version claim | No | Internal evidence |
| `DecoderCompletion` | Final syntax/encoding/EOF checks | No | Internal evidence |
| `ExtractorCompletion` | Record count, extractor invariants and final record boundaries | No | Internal evidence |
| **`ContentSourceEnvelope`** | Immutable *completed* aggregation of all evidence above | No | Candidate-build evidence, never content payload by default |
| `ContentGeneration` | All-source, schema-qualified, sealed publication | No | Yes, after atomic activation |

**Core decision:** `ContentSourceEnvelope` is **not** the mutable bytes/record stream. It is constructed only when the orchestration layer has received valid, matching completion receipts. The open session exposes a header and a payload cursor; its final envelope is unavailable until all three proofs succeed.

## 2. Constitutional fit

This refines AC-017 through AC-026 and Annex A (sessions, envelope, provenance), AC-027–042 (decoder/extractor), AC-060–069 (budgets/completion/transactionality), and ACQ-O01/O07/O13/O14. It leaves intact:

- Host-only acquisition authority (AC-001/010/014); no ambient access in a decoder (AC-028).
- One exact JSON semantics authority, Swift-JSON (AC-005/043/045).
- Separate SourceID, SourceRecordLocator and ContentEntryID (AC-023/047).
- Final Content Schema and semantic qualification after normalization (AC-051–059).
- No provisional generation publication (AC-008/019/063–069).
- The prior generation remains available when an attempted refresh fails (AC-008/065).

The architecture is a **logical set of boundaries**, not a requirement to allocate full arrays at every stage or to use an actor for each one.

## 3. Pipeline diagram

```mermaid
flowchart TD
  A["Build coordinator + host grant"] --> S["ContentSourceSession\nopen/read/cancel/cleanup"]
  S --> H["Provisional ContentSourceHeader"]
  S --> P["Byte or structured-row cursor\nfinite demand and backpressure"]
  P --> D["ContentFormatDecoder\nexplicit format profile"]
  D --> X["ContentRecordExtractor\nrecord policy + locators"]
  X --> R["ContentSourceRecord\nunqualified + provenance"]
  R --> N["Normalize into exact JSON\nSwift-JSON / JSONTransform"]
  N --> C["Content Schema compiler\nsemantic assembly and qualification"]
  C --> G["Sealed ContentGeneration"]
  S -. "provider EOF + transport verification" .-> CP["ProviderCompletion"]
  D -. "grammar EOF + final state" .-> CD["DecoderCompletion"]
  X -. "extractor invariants" .-> CX["ExtractorCompletion"]
  CP --> E["ContentSourceEnvelope\nimmutable complete evidence"]
  CD --> E
  CX --> E
  E --> C
```

An already-structured provider may skip the byte decoder but must still furnish an **explicit `StructuredInputCompletion`** or equivalent qualification proving that the direct-record protocol finished; it does not simply pretend to be a successful byte decoder.

## 4. Five boundaries that must not be collapsed

1. **Authorization versus declaration.** The manifest requests access; the host issues the grant. A declared URL or path is not authority.
2. **Transport completion versus syntax completion.** Provider EOF does not prove that a JSON object, quoted CSV record, YAML block or Markdown front-matter boundary was syntactically closed.
3. **Syntax completion versus extractor completion.** A decoder may parse a document while a declared extractor's expected root, key uniqueness, cardinality or required subset fails.
4. **Record provenance versus Content Entry identity.** CSV row 42 is a valid source coordinate, not a durable article ID.
5. **Acquisition completion versus generation publication.** A completed envelope can still feed JSON candidates that fail schema, relationship or representation qualification.

The first three are the **acquisition completion triad**; the last two are the semantic/publication trust boundaries.

## 5. Single-owner streaming model

**Preferred:** one unique, move-only session cursor with explicit `next`, `finish`, `abort` semantics. A `~Copyable` Swift struct is an attractive first experiment, with an underlying provider cursor that remains invocation-owned. One host-controlled coordinator drives it; neither the decoder nor the extractor receives the provider grant or source handle.

The backing iterator/cursor can be generic and statically typed, while a public registry needs a deliberate type-erasure layer. A plain `any AsyncSequence` is not a sufficient lifetime contract. Public API should not expose unrestricted concurrent `next()` calls on one source session. Either enforce unique caller ownership statically, or reject concurrent reads explicitly at runtime; an actor alone is insufficient if it reenters across suspension without an in-flight guard.

The caller receives **at most the demanded chunk/record plus a finite declared number of in-flight elements**. No unbounded prefetch. The primary implementation can use a pull iterator that naturally conveys demand. For push/callback transports, an explicit bounded lossless channel with suspended producer and measured backpressure is needed. Never use a lossy `bufferingNewest/Oldest` AsyncStream as a lossless record channel. The default `AsyncStream` buffer is unbounded and therefore also disallowed as the unconstrained core transport.

The session is single-use: it may not be copied, replayed, restarted invisibly after an error, or published in an open state. A replay creates a **new** attempt with its own evidence, scoped grant and resource quota.

## 6. End-of-input, early stop, and failure

**Three outcomes, not one:**

- **Successful full completion:** Provider reader exhausts and verifies its own transfer/source checks; decoder verifies final grammar/encoding state; extractor verifies its final record policy. Only then is a completed envelope minted.
- **Intentional early selection:** A transform or extractor has enough result records. To treat the build as complete, the coordinator must continue *all required validation*, including draining through decoding and extraction as applicable. Bypassing the decoder by dropping unread bytes is not successful drain. If selection was a preview, record that it is a **partial diagnostic** rather than an eligible source completion.
- **Terminal error or cancellation:** Abort and clean up promptly; there is no obligation to drain invalid or canceled input. No complete envelope, no generation commit. Report bounded incomplete diagnostic information distinctly from completed evidence.

The distinction preserves Swift-JSON's semantics for `first`/short-circuiting and late-tail failures without forcing needless continued work after a failure has already made sealing impossible.

## 7. Error and cleanup atomicity

Session state machine:

```mermaid
stateDiagram-v2
  [*] --> Planned
  Planned --> Authorized
  Authorized --> Open
  Open --> Reading
  Reading --> Reading: next / backpressure
  Reading --> Draining: downstream selection completed early
  Reading --> ProviderEOF: full source consumed
  Draining --> ProviderEOF: remainder decoded / validated
  ProviderEOF --> DecoderFinal: grammar / encoding finalize
  DecoderFinal --> ExtractorFinal: extraction finalize
  ExtractorFinal --> Completed: match receipts / mint envelope
  Open --> Failed: open / policy error
  Reading --> Failed: I/O / grammar / resource error
  Draining --> Failed: late-tail error
  ProviderEOF --> Failed: final verification error
  DecoderFinal --> Failed: extractor invariant error
  Open --> Cancelled: cancellation
  Reading --> Cancelled: cancellation
  Draining --> Cancelled: cancellation
  Completed --> [*]
  Failed --> [*]
  Cancelled --> [*]
```

All terminal paths must release owned file handles, sockets and buffers within the supported transport cancellation/cleanup contract. `abort`/`close` success means **cleanup attempted/completed as declared**, not validated acquisition. Cleanup errors are retained without turning a failed build into a successful one. A destructor may provide best-effort leak prevention, but no destructor-only work is allowed to mint a completed envelope.

A renderer or template never holds a session, envelope builder or source grant. The acquisition result is consumed during preparation only.

## 8. Source consistency and digest scope

A complete digest of bytes **observed** is valid integrity evidence for those bytes. It does not establish that a source stayed unchanged before/after reading, or that two API pages or two database queries represent one snapshot.

Record separate fields for:

- `requestedLocator` / `resolvedLocator` and redaction policy;
- source attempt and provider identity/version;
- *declared* revision indicators (strong or weak ETag, mtime, database read token);
- *observed* content digest, byte/row count, framing and completion;
- read consistency guarantee with its mechanism and limitations;
- parser/extractor ID/version, exact profile and final check status;
- provenance coverage and source-location precision;
- limits and the exact diagnostic status.

Use a versioned hashing domain/tag for structured direct-record canonicalization; a mutable dictionary's ad hoc serialization is not a stable source digest. Do not export credentials, secret-bearing requested URLs or source grants in user-facing diagnostics.

## 9. Ownership of error categories

| Failure class | Who detects | Published result |
|---|---|---|
| Unauthorized locator/redirect | Host/provider | No envelope |
| Incomplete transfer, checksum mismatch | Provider | No envelope |
| Invalid UTF-8, malformed/late format tail | Decoder | No envelope |
| Duplicate headers, wrong root, extractor cardinality | Extractor | No envelope |
| Missing/null/wrong-kind normalization | Content compiler or JSONTransform | Acquisition may be complete, generation fails |
| Schema invalidity | JSONSchema + Content Schema compiler | Generation fails; does not rewrite envelope |
| Resource exhaustion/cancellation | Owning stage / build coordinator | Terminal failure, no envelope or generation |
| Snapshot unavailable under strict policy | Provider/host consistency policy | No eligible completed envelope |

Acquisition success is not interchangeable with semantic success. Never relabel a validly acquired but schema-invalid record as an acquisition failure: the report must preserve stage ownership and diagnostic clarity.

## 10. Portability and performance

- Core types, stage contracts and in-memory sessions must not depend on process cwd, filesystem, network or Apple frameworks. Core portability requires real compilation/execution evidence.
- File/HTTP/database providers live behind optional adapters with independently qualified runtime/platform boundaries.
- No hard promise of constant memory for a sort, whole-document JSON decode, or schema inference: those can require finite materialization. Each adapter declares an algorithmic storage profile.
- Logical retained bytes, queue depth, allocated buffers, and remote/proprietary work are separate measures; no finite logical quota is automatically a hard RSS bound.
- A performance optimization can fuse stages or borrow buffers only after proving exactly the same completed records, error priority, provenance and finalization outcomes.

## 11. Proposed decision status

**Proposed for ratification now:** distinction between open session and completed envelope; provider/decoder/extractor completion triad; no raw early-stop success; single-owner invocation; bounded lossless demand; structured provenance and stage-separated failures.

**Remain implementation-open:** concrete generic/type-erased Swift facade; `~Copyable` versus runtime serialization on cross-actor handoff; async buffer leasing/zero-copy; portability of the selected source adapters; schema-native token handling; detailed source confinement; and the final public names. These need Swift 6.4 cross-platform qualification, not assumptions inferred from a single Linux compiler probe.
