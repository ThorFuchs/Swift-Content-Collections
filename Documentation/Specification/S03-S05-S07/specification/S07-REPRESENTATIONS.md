# S07 Preparation, qualification and representation identity

Canonical JSON and accepted body artifacts are source meaning. A representation is an optional precomputed derivative for a declared use. Nothing in a template getter performs conversion, schema evaluation, sanitization, network access or storage I/O.

## Plan and pipeline

Each ContentRepresentationRequest declares exact name, source selector (canonical value or named body), converter/profile and revision, qualifier policy/revision, target context, explicit dependencies, requiredness and allowed optional data-failure policy. Admission resolves all implementations in the immutable host registry and checks compatibility before materialization. Unknown names/versions, missing implementations and unsupported target contexts are configuration errors even for optional output.

The Compiler executes a finite acyclic representation dependency plan after the relevant canonical inputs are fixed. A registered ContentRepresentationConverter receives only complete immutable admitted inputs, explicit prepared dependencies, a shared budget context and cancellation. It returns ContentRepresentationProposal: bounded proposed text/bytes, declared media, dependency observations and bounded diagnostic facts. It cannot return an accepted trust handle or acquire resources.

A registered ContentRepresentationQualifier receives the proposal and exact target policy/context. It rejects or produces final admitted text/bytes plus a ContentRepresentationQualificationReport. A qualifier may transform a derivative only when its profile explicitly specifies that algorithm; the report binds input and final output revisions. Canonical JSON/body content is never rewritten by a sanitizer or escaping operation. The Compiler verifies profile/context/dependencies and issues ContentRepresentation metadata and a restricted qualification receipt.

Public native protocols may be async for cooperative scheduling and bounded library work. They receive no source grant or I/O callback. Native registration is trusted host code and can technically escape those conventions; the framework makes no in-process sandbox claim. Data cannot select arbitrary native types or declare itself safe.

## Identity and reuse

Logical representation identity includes canonical owner address, exact representation name, source/body revision, converter identity/revision/configuration, qualifier identity/revision/configuration, target context, semantic-plan revision and all positive/absence/membership dependencies that affected it. Generation-local addresses are qualified by generation. Cross-generation reuse uses S08/S09 logical dependency proofs and rebinds to the new generation; it does not transplant old addresses blindly.

Identical final bytes do not merge trust, owner identity or policy. Content-addressed storage may deduplicate bytes privately. A policy/converter/context/resource change invalidates qualification unless a revision-qualified equivalence proof is explicitly supported. A byte digest alone is never that proof. Missing dependencies are dependencies too; adding a previously absent asset/link mapping can require recomputation.

Each report records input/output media and length, source and output revisions, actual profile revisions, target context, complete declared dependency coverage, bounded transformations/rejections, budget accounting and qualification outcome. The compiler validates references and context compatibility rather than trusting an adapter's true flag. Native qualifiers are nevertheless the trusted implementation of their declared policy; their correctness needs backend/consumer qualification.

## Availability

| Availability | Meaning in an accepted generation |
|---|---|
| qualified(metadata) | Required conversion and qualification completed; payload can be explicitly prepared |
| notRequested | Name is known in the generation's representation vocabulary but no request applied here |
| unavailable(reason) | Request applied but an authored applicability rule says the source kind/body is inapplicable; no conversion attempted |
| optionalFailure(diagnosticReference) | Explicitly permitted input/conversion/qualification data rejection for an optional request, with bounded recorded reason |

An unknown representation name throws unknownRepresentation. No failed required representation appears in a sealed generation. A required request that is unavailable also fails. Optional data-failure policy defaults to failCandidate; an author may opt into recordFailure for named data-rejection categories. Optional never suppresses cancellation, limits, integrity errors, registry/configuration problems, missing required dependencies, invalid receipts, backend crashes or incomplete source evidence. A policy rejection is not silently downgraded unless its exact category is explicitly permitted.

Availability is immutable after sealing. A reader cannot lazily retry a failed converter or generate a previously unrequested output. Rebuilding with a different request produces a new candidate/generation.

## Read APIs and context

Core owns ContentRepresentationName, ContentRepresentation, ContentRepresentationAvailability, ContentRepresentationContext, ContentQualificationReceipt and PreparedContentRepresentation. Metadata includes owner address, name, media, length, source/output identities, converter/qualifier revisions and target context. Restricted constructors are used through qualified Compiler admission or verified Storage decode; callers cannot elevate arbitrary strings by initializing a safe wrapper.

ContentValue.representation(named:) synchronously returns status/metadata. ContentReadScope.prepareRepresentation(owner,name,limits) asynchronously prepares the complete resident payload under an explicit bound. The returned handle retains immutable data and a generation lease; text/byte access is synchronous and performs no conversion or I/O. Requesting an unavailable/notRequested/optionalFailure payload throws representationUnavailable with its recorded reason. It never returns an empty string as a success substitute.

Initial contexts are plainText, htmlText and htmlFlowFragment(profile/context identity). HTML attribute, URL attribute, CSS, JavaScript, script-data and arbitrary namespace contexts are distinct and unsupported by these initial profiles. A qualified HTML fragment cannot be inserted into all of them. S12 must map accepted contexts to actual Swift-Liquid SystemValues without giving raw content the same capability. That bridge is not implemented in the main repository or claimed complete here.

## Version admission

Persisted body/resource/facet/representation and receipt versions are explicit. Unknown versions required to interpret the requested product fail preparation or generation admission; unknown required facets cannot be discarded as optional metadata. Optional unrequested future products may remain opaque only when their length/dependency framing is independently verified and no accepted getter claims to understand them. Reader capability negotiation and exact wire framing belong to S08/S09. Invalid or cross-generation references fail integrity/generation checks rather than returning missing.

## Ownership

Compiler owns ContentRepresentationRequest, immutable ContentRepresentationRegistry, converter/qualifier protocols, proposal/report types and the controlled admission operation. Format packages may implement registered converters (e.g. Markdown), with no new Core dependency on those packages. Core owns accepted metadata and prepared handle contracts. Storage owns bounded load/verification. The CLI chooses explicitly included implementations; no global hidden registry is consulted at render time.
