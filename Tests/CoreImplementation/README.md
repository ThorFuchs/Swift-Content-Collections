Private implementation harness for W01/CC01. This builds the actual root Core product and uses
@testable access to exercise restricted ownership and the shared ledger helper. It is
separate from Tests/Portable and external public consumers; none of its internal calls
are claimed as public API. Root Core/Budget test files mirror these assertions while
other root test targets intentionally retain their guards. All three suite sources
(semantic, budget and CC01) are hash checked against their root copies. The 51 actual
Swift Testing cases require nonempty discovery and reached/passed assertion matching.
No implementation source files are copied into this package. No source files are replaced
or dependency mirrors installed. Run swift test --package-path Tests/CoreImplementation.
