# Public Swift-JSON 1.9 Transform candidate checks

This independent SwiftPM test package exercises the actual public `JSON` and `JSONTransform` products at the exact 1.9.0 tag. It does not import Content or establish an admitted S04 plan, budget bridge, view, seal or accepted generation. `Package.resolved` must select revision `f2a0d12da7028edfbcb0cb307f19a921a3a12d03` from `https://github.com/ThorFuchs/Swift-JSON.git`; inspect the actual lock and public source before interpreting results. No sibling path override is used.

For a portable external observation, copy this directory outside the repository, use a fresh scratch path and run `env -u SWIFTCI_USE_LOCAL_DEPS swift test --package-path <copied-directory> --force-resolved-versions` with the intended Swift 6.4 toolchain and SDK. Record reached test IDs; an empty XCTest list is not a pass if Swift Testing did not run.

`Negative/Position.swift` and `Negative/Completion.swift` are deliberately noncompiling external consumer snippets. Typecheck each separately against the actual built `JSONTransform` and `JSON` modules with the matching toolchain. A valid negative observation requires both nonzero exit and a diagnostic that its corresponding initializer is inaccessible; a missing module or compiler error is not access-control evidence.
