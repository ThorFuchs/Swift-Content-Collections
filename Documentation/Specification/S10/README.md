# Swift Content Collections — S10

Format profiles and backend selection, v0.1, 18 October 2026.

S10 completes the design contract for the built-in format and representation roster. It selects concrete parser engines and their private integration boundaries, fixes source-native projections, and reconciles the S03 input pump with Swift-JSON's actual asynchronous pull APIs. It does not implement or qualify Swift adapters.

Start with [DECISIONS.md](DECISIONS.md), then [profile catalogue](contracts/format-profiles.json), [backend register](contracts/backends.json), and the specification chapters below. Machine-readable expected cases are specifications, not observed backend test results.

1. [Admission, budgets and the pull route](specification/S10-ADMISSION-AND-DRIVING.md)
2. [JSON, tabular and text profiles](specification/S10-JSON-TABULAR-TEXT.md)
3. [YAML and TOML projections](specification/S10-YAML-AND-TOML.md)
4. [XML projection](specification/S10-XML.md)
5. [Markdown and front matter](specification/S10-MARKDOWN.md)
6. [HTML, URL and temporal qualification](specification/S10-QUALIFIERS.md)
7. [Public APIs and package graph](specification/S10-APIS-AND-PACKAGES.md)
8. [Backend integration and implementation gates](specification/S10-BACKEND-INTEGRATION.md)

The unchanged S09 ZIP is under evidence; recursively it preserves S06/S08, S03/S05/S07, S00–S02, the scope programme and original source corpus. S10 amendments take precedence only where DECISIONS explicitly says so. Other inherited rules remain binding.

Run `python3 verify_packet.py`. See [VALIDATION.md](VALIDATION.md) for what that checks and what remains unexecuted. Continue next with S11 provider qualification. JSONTransform remains a public sibling integration gate; this packet introduces no transform evaluator.
