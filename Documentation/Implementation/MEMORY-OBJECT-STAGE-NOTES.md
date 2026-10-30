# Private process-resident physical staging

This bounded Storage slice owns copies of physical frames under real Core ledger
leases and serves them after stage finish. Its single synchronous owner does not
claim concurrent backend transactions or durable storage. Duplicate IDs require
exact equal bytes; finite object and byte caps, cancellation and abort do not
publish a partial stage. A fetched object retains its own region after the stage
or parent ledger closes. Hashes and frame bytes remain unqualified input to the
existing physical verifier.

The actual Mac arm64 debug harness reached MEM_OBJ_001–007. It exercised a
multi-leaf SCCK build and full/range proof, duplicate and capacity failures,
cancellation, retained ownership, a corrupted frame refused by the real verifier,
and a complete value-directory build/validation and private root/directory pair
against the new stage. The directory integration test initially failed to compile
because of a throwing expression in a test macro; its source and original log
remain in Evidence/runs/memory-object-stage-2026-10-30. No incomplete fixture
was promoted to an accepted generation.

The previous 1f4ce6c binary separately passed all123 Storage tests, including six
SCCC checks. The current source's staged public consumers and any full current
Storage rerun have their own evidence and must not be inferred from that result.
Actual memory-store atomic commands, generation/manifest/seal, pinned read scope,
semantic descriptor closure and exposure issuance remain future work. S04 and
separate rich Liquid/Vapor upstream gates remain open.
