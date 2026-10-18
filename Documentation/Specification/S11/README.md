# Swift Content Collections — S11

Provider contracts and qualification plan, v0.1, 18 October 2026.

This packet specifies the complete included source-provider roster and chooses a concrete native HTTPS route. It closes authority, unit boundaries, ordering, retry, evidence and source-native SQLite mapping decisions. It contains source inspection and static packet QA, not an implemented or runtime-qualified provider suite.

Read [DECISIONS.md](DECISIONS.md), then these chapters:

1. [Roster, authority and supplied sources](specification/S11-ROSTER-AND-AUTHORITY.md)
2. [Composite source sessions](specification/S11-UNIT-COORDINATION.md)
3. [Filesystem profiles](specification/S11-FILESYSTEM.md)
4. [HTTP destination and transport boundary](specification/S11-HTTP-TRANSPORT.md)
5. [HTTP message, pagination, retries and replay](specification/S11-HTTP-PROTOCOL.md)
6. [SQLite access and query policy](specification/S11-SQLITE-ACCESS.md)
7. [SQLite exact row mapping and ordering](specification/S11-SQLITE-ROWS.md)
8. [Evidence and finite lifetime](specification/S11-EVIDENCE-AND-LIFETIME.md)
9. [APIs and package changes](specification/S11-APIS-AND-PACKAGES.md)

[contracts/provider-profiles.json](contracts/provider-profiles.json) is the closed roster. Qualification scenarios and expected fixtures are machine-readable under registers and fixtures. Run `python3 verify_packet.py`; [VALIDATION.md](VALIDATION.md) states exactly what it verifies. [INTEGRATION-GATES.md](INTEGRATION-GATES.md) assigns the remaining execution evidence.

The unchanged S10 ZIP under evidence recursively preserves the earlier specification packets and original source corpus. S11 amendments are enumerated in DECISIONS; all other inherited obligations remain binding. Sixteen root products, the two owning content modes and the Core→JSON-only dependency boundary are preserved. JSONTransform remains a public sibling dependency gate.
