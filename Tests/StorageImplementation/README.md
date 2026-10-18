# Actual-root private Storage qualification

This independent SwiftPM package depends on the existing root Storage/Core public
products and the selected public JSON product. Tests use privileged @testable
imports into the actual root modules, not copies of implementation source. Its two
assertion files and five fixture files are byte-identical mirrors of the existing
root ContentArtifactCodecTests target. Root codec test dependencies add only the
permitted direct JSON/Core test edges; the root keeps16 products/27 implementation
and17 original test targets. No public codec/service is introduced.

Run with the explicitly selected full Xcode developer directory/matching SDK,
Swift6.4/language6/floors27: swift test --package-path Tests/StorageImplementation.
Capture actual compiler/package/source-file maps, discovered/reached assertions
and complete original logs. Tests use source-relative inventoried fixtures;
the binary is not a self-contained fixture distribution. No all-platform or
release/native/Storage-service qualification follows from this Mac debug suite.
