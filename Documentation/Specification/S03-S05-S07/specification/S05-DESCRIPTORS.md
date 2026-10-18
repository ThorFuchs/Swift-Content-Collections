# S05 Effective descriptors

Each accepted accessible node has an immutable ContentDescriptor, with shared/interned storage. A raw schema node is a declaration; an effective descriptor is instance-applicable metadata under the compiled authority, successful evaluation branches, dynamic references and explicit semantic overrides.

## Qualified public sibling route

At Swift-JSON commit f975ac1c5a18af9b422db0994cbc551fd37eee2f:

- CompiledJSONSchema.validate(_:options:) returns JSONValidationResult or throws an operational error. node(at:limits:) is raw inspection, not an effective-schema resolver.
- JSONSchemaOptions exposes collectAnnotations, diagnosticPolicy, output, formatAssertion and limits. Descriptor evaluation requests collectAnnotations:true, diagnosticPolicy:.complete and the qualified diagnostic output profile explicitly. Defaults do not collect annotations.
- JSONValidationResult exposes isValid, annotations and diagnosticsComplete. JSONEvaluationAnnotation exposes instanceLocation, keywordLocation, absoluteKeywordLocation, keyword:JSONKey and value:JSON, representing successful-branch annotations.

Source snapshots and retrieval metadata are in evidence/github. This confirms an intended public route; it does not prove all annotation keywords, $dynamicRef traces, recursive contexts or accounting behavior satisfy Content's consumer requirements. Tests must qualify those cases at the eventual dependency pin. Never manufacture effective evidence using first-anyOf-branch or manual reference traversal.

If validation is invalid, there is no accepted descriptor set for that target. If requested diagnostics/annotations are incomplete, operationally exhausted or unsupported, the default descriptor profile fails with descriptorEvidenceIncomplete or unsupportedDescriptorProfile. A best-effort validity result cannot be promoted to complete metadata. A profile may deliberately omit a specific constraint summary and expose undetermined with a supported reason; it cannot silently omit required title/description contributors.

## Annotation resolution

At each concrete instance path collect the relevant successful-branch annotation contributions under qualified sibling semantics. allOf contributions apply together. All applicable successful anyOf branches contribute; a failed branch contributes no admitted metadata. oneOf requires its ordinary unique-success validation. if/then/else and references use actual evaluation applicability. Do not treat an annotation inside an unselected or failing branch as metadata.

Map instance pointers to typed ContentValuePath using the actual value: an object property named "0" is not array index 0. Exact key spelling is retained; wildcard display strings do not participate in mapping. Use resolved keyword location plus registry identity where available. If location data is insufficient to identify an annotation's resource/context unambiguously, the consumer must obtain a qualified sibling route or fail that profile.

For title and description independently:

1. Apply matching explicit semantic-plan overrides, choosing the unique highest-precedence value. Equal values at equal precedence coalesce; different ones fail descriptorAnnotationConflict. Origins include all winning override declarations and the schema contributions they replace.
2. Without an override, exact-equal string annotations coalesce. Different strings fail under strict-v1; schema-document order, nearest-looking $ref or shortest description is not a tiebreaker.
3. If no title is supplied, a property node gets its exact property spelling as displayFallback; a root or array element gets an empty string with displayFallback origin. If no description is supplied, use an empty string with absent origin. Explicit empty annotation/override strings retain their explicit origin and do not trigger fallback.

No case-folding, trimming or Unicode normalization is used to decide annotation equality. Titles/descriptions are display metadata, not trusted HTML. Bounded origins retain schema identities/locations and policy revisions, not copies of the entire instance.

## Constraint knowledge

ContentConstraintKnowledge<T> remains known(value), notApplicable or undetermined(reason). Known means the summary is proven by a qualified derivation for the recorded effective context; it is not a counterfactual prediction for all future values. NotApplicable means that question does not apply to this node/relationship. Undetermined means the schema was valid but the supported summary calculus cannot establish the answer. Evaluation/configuration/cancellation failures remain errors.

Initial summaries include requiredInParent and allowsNull. requiredInParent applies only to an object-member relationship. A qualified simple required obligation can prove true; proving false requires evidence no relevant applicable obligation requires it. Array items/roots are notApplicable. Conditional/dynamic cases without sufficient branch obligation evidence remain undetermined; title annotation presence alone proves nothing about requiredness.

allowsNull describes the schema's admitted null constraint in the recorded context. Null accepted at this node proves admission only when the evaluation context itself is valid for that question. A non-null observed value does not prove null is forbidden. Simple conjunctive type constraints can prove known(false); a qualified full context derivation may prove true. Do not rerun an isolated schema fragment with null and claim that resolves parent-dependent conditionals or dynamic scope. Unsupported summaries remain undetermined. No new general satisfiability engine is implemented.

readOnly/writeOnly/default/examples/format metadata may be exposed as bounded exact annotations with origins under their declared combination policy; conflicting singleton defaults/formats follow the same explicit-override-or-conflict rule. Their presence is not content mutation, access control or semantic-facet qualification. A format annotation can request a separately qualified facet only through the semantic plan. Required knowledge may be demanded by an authored policy; undetermined then blocks sealing with constraintKnowledgeRequired.

## Descriptor identity and interning

ContentDescriptor contains id, schema identity/authority reference, effective variant identity, title, description, origins, constraint knowledge, admitted annotation metadata and semantic-plan revision. Descriptor ID is generation-local; its logical meaning is qualified by the generation. Interning compares complete effective metadata, constraint context, policy and contributor identity, not merely the field name or schema pointer. Value-specific facets remain attached to their value address, not shared because two fields have the same title.

Equivalent effective results may share a descriptor even when multiple evaluation routes produced them, provided required provenance/context identity is retained. Dynamic scope cannot be collapsed using only static keyword locations. If the sibling surface does not expose a stable branch key, interning may conservatively avoid sharing and retain the bounded complete contributor set; it may not invent a false equivalence. Constraint summaries needing additional trace capability are gated separately.

Core getters return these accepted values synchronously, with no schema compilation, traversal or I/O. Storage must validate descriptor references/versions when preparing a generation. S08/S09 define physical encoding and verified decode; S14 defines finite descriptor/annotation/interner limits. Overflow or variant explosion fails the candidate rather than silently dropping metadata.
