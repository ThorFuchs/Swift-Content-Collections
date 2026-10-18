Run swift test --package-path Tests/Portable. This independent package imports public
Core and its explicit JSON dependency, avoiding the root test-target native closure.
Its 14 XCTest cases exercise the supported public configuration/value contracts;
it uses no @testable import or privileged issuer. Private ledger/lifetime checks
remain in the actual root-module implementation harness. Root unit suites remain
additional full-package checks. An empty or skipped required test run is not a pass.
