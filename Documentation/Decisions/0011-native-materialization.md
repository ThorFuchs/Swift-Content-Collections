# ADR 0011: Native single-collection materialization

**Status:** Implemented in CC03.1.

## Decision

A Swift configuration may derive a named records collection from one fully validated
base records collection. Content Collections orchestrates Swift-JSON 1.10.0's released
`JSONTransform` compiler and guarded execution API; it does not implement a compiler or
evaluator. A plan is compiled once per load and each input must produce exactly one
object followed by EOF. Every output is validated against an explicitly authored
output schema and retains its origin's ID, location and Markdown body. Output-schema
annotations are authoritative.

Each definition supplies finite native execution limits. Separate finite load-wide
ceilings count definitions, source bytes, records, successful native compilation and
execution work, and conservative logical retained output weight. Cancellation and
native resource failures remain distinguishable. No incomplete candidate is published.

## Scope

This slice has no manifest syntax, transform files, external bindings, recursive or
derived-to-derived inputs, schema inference, persistent results or new language.
Views and the existing resident Liquid adapter consume prepared collections normally.
The logical ceilings do not claim to bound process memory or all caller-owned work.
