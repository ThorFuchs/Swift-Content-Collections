# Public source-header boundary witness

Stage this package outside the repository against a clean, explicit `SCC_ROOT_CHECKOUT`; resolve its actual lock and inspect source mappings. It compiles the public header inspection signatures and runs exact identity/registration checks. It cannot itself obtain a header: public source sessions and host-issued acquisition authority are not yet implemented. Actual registered memory-opening issuance and retained-owner lifetimes are exercised separately by `SourceHeaderContracts` against the real private implementation.

Build the positive executable first. Then typecheck `Negative/HeaderConstructor.swift` with the same Swift version, SDK and built modules. It must fail on the header initializer's access control; an absent module, missing SDK or unrelated compiler error is not a valid negative witness. Record actual source, lock, compiler and reached assertions. No sibling local path overrides or synthetic receipts are involved.
