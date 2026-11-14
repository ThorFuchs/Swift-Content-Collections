# Swift-JSON 1.8 / 1.9 public compatibility probe

This independent consumer compares exact public releases on native macOS and WASI/Node. It exercises exact large-number parsing, strict streaming completion and invalid-tail rejection, balanced composition, and the two documented composition-accounting changes. The `JSON_19` build condition asserts the observed version-specific behavior; it does not change the upstream library or substitute for the actual downstream application's tests.

Run on a host with Xcode 27, Swift 6.4.2, the matching `swift-6.4.2-RELEASE_wasm` SDK and Node installed:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/JSONReleaseCompatibility/run.py --work-dir /private/tmp/a-fresh-json-compat-run
```

The directory must not exist. The script creates independent exact-tag packages, performs genuine resolution and verifies each tag's revision, then runs both binaries and records original logs and locks in that directory. It requires access to the public repository. The probe never imports Content or sibling source paths. It is a small compatibility sample, not complete API, WASI-host, downstream, performance or release qualification.

`Negative/` contains separate external-consumer typechecks for the five JSONInspection types implicated by the 1.8-to-1.9 API digester output, plus a positive import control. Typecheck against the **1.8.0** built modules with the matching compiler. The positive import must succeed; each negative must fail because its named type is unavailable. A missing module or a different compiler failure is not a valid access-control observation.
