# ADR 0013: Declarative materialization sources

**Status:** Implemented in CC03.3.

## Decision

The version 1 manifest accepts ordered materializations and reference bindings,
plus optional load-wide materialization limits. A transform is an explicit
root-relative file path; manifest decoding performs no transform-file I/O. Swift
keeps the existing inline `transform: String` initializer and gains an explicit
`.file` source. The public `transform` property changes from `String` to
`ContentTransformSource` before 1.0; file-backed declarations do not fabricate text.

During a load the existing materialization pipeline admits each transform file as
a regular file using nonblocking open and bounded reads. Paths are checked against
the resolved root using exact UTF-8 components, and bytes must be valid UTF-8.
One normalized relative path is physically read once per load; each declaration
charges its logical source bytes. File reads count against existing file and byte
limits. Source kind, path and exact admitted bytes enter generation identity;
legacy inline and no-materialization identities remain unchanged.

The filesystem is trusted against adversarial concurrent replacement: containment
and open are not atomic. General race-free confinement remains CC05. No new
evaluator, native-metric manifest DSL or recursive derivation is introduced.
