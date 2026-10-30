# Private memory byte pump

The private Acquisition pump owns the existing real memory cursor and claims one
operation before awaiting it. Competing demand/finish fails while the owner is
suspended. Abort revokes publication before cleanup; a late chunk or local count
observation cannot escape. Previously latched cancellation survives abort, and
retained chunks retain their own ledger leases. The test-only deterministic
hooks suspend after claim and after actual cursor finish. The additive profile is
[acquisition-memory-pump-v1.json](../Contracts/acquisition-memory-pump-v1.json).

`ACQ_PUMP_001`–`004` cover competing demand and finish, abort of suspended work,
first-cause cancellation and abort after the real cursor has finished but before
its result is published. The complete private Acquisition suite has twelve
passing Swift Testing cases on the qualified Mac arm64 debug tuple. Its local
count observation is not a provider receipt or completed source.

Real scoped grants, registry, public session, format/structured pipelines,
coverage and cleanup reporting remain open, as do complete Schema/Compiler
semantics, typed artifact closure, seal, reader, S04 and rich-host gates.
