# Fixture reading copies

Each stage directory is a byte-identical convenience copy of that packet's fixtures. The complete original packet remains in Documentation/Specification/<stage>, including source provenance and expected-versus-executed status. fixture-inventory-v1.json binds every copied file. Do not mutate golden data just to match the implementation. Record a reviewed correction with provenance if a real contract issue is found.

S15 includes thirteen source-to-seal cases and eighteen small media binaries. Raw sources were newly authored where historical raw input was not retained. Expected atlas target bytes are original F05 bytes; collection-name maps are fixture envelopes. The selected native decoders have not run in this authoring session. JSONTransform-dependent projections remain gated. See S15/atlas/README.md and S15/source-to-seal-atlas.json for per-case input/program/evidence/counterexamples.
