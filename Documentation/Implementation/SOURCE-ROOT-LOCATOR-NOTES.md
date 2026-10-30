# Source document-root locator: scoped implementation

The Acquisition-owned `ContentSourceRecordLocator` exposes the exact logical document-root coordinate as data. The private real memory JSON extractor attaches that value to its observed record. A locator is freely reproducible and has no issuer or read authority; the actual source and attempt remain independently identified.

The public source header, session, complete source envelope, accepted generation and pinned read scope are not issued by this slice. Other locator profiles, provider and extractor registration identities, and ownership of public escaping source-name values remain open. S04 transform and rich-host qualification remain open.

The private implementation harness `SOURCE_LOCATOR_001` checks the locator on a real extracted and completed JSON document. `SOURCE_LOCATOR_002` checks that equal coordinates across real attempts do not collapse distinct attempt identities. Test evidence records whether these assertions actually ran.
