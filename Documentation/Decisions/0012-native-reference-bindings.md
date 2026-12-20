# ADR 0012: Native reference bindings for materialization

**Status:** Implemented in CC03.2.

## Decision

Record and reference indexes use Swift-JSON's exact UTF-8 `JSONKey` identity;
public ID APIs remain `String`, and integer IDs retain decimal-string semantics.
Reference declarations and selection compare exact parsed pointer segments.

A Swift materialization definition may bind named JSONTransform variables to exact,
already-declared references of its validated base source. The declaration controls
the target and nullability. Concrete pointers and one terminal wildcard are
supported; the latter yields target data in source-array order with duplicates and
permitted nulls preserved. Missing fields fail unless explicitly mapped to JSON
null. Bindings contain only exact target JSON data, never entry wrappers or bodies.

The released Swift-JSON compiler and execution API receive precisely the declared
variables and values. No provider callback, new evaluator, arbitrary query or
cross-generation lookup is introduced. All base references are validated first;
any binding or output failure rejects the complete candidate snapshot.

Finite limits bound binding declarations and reference occurrences before array
construction; native invocation admission still applies. These logical limits do
not guarantee process memory or cover all caller-owned work. Binding definitions,
authoritative relationship details and policies enter generation identity only
when bindings are present, preserving existing unbound generations.

## Deferred

Manifest syntax, transform files, nested wildcards, recursive derivation and
general joins require separate work. CC03.3 will address the declarative experience.
