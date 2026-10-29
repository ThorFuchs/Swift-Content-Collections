Private actual-root Core implementation harness. It imports the root Core product
with explicit @testable access; no implementation source is copied. It is separate
from the public Portable suite and staged ordinary public consumers.

The six mirrored source files contain70 Swift Testing cases after F02/F03.
Scripts/test_core_scaffold.py checks exact root/harness assertion parity. Nonempty
actual discovery and reached/passed IDs govern qualification; the count is an
expectation, never execution evidence. Explicit concurrency tests remain inside
this suite even when the runner uses --no-parallel.

Run swift test --package-path Tests/CoreImplementation on the qualified full Xcode
Swift6.4 toolchain/SDK. Tests/CoreControlDriver is a separate privileged optimized
actual-module driver; it is not an added SwiftPM product or target. Full root tests
still encounter unrelated native/service guards and cannot be replaced by this
harness or a public-consumer signature check.
