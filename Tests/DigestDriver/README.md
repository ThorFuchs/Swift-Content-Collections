# Privileged private digest qualification

This is a standalone driver, not a root SwiftPM target/product or public consumer.
Build the existing root `_ContentDigestSupport` target with `swift build --target
_ContentDigestSupport -v`, then run `python3 Scripts/qualify_digest.py --build-log
<complete-verbose-stdout> --output <fresh-absolute-directory>` under the explicit
qualified Xcode/SDK environment. The script derives flags/package identity/module
paths from real compiler metadata and links the actual emitted module/object. It
never compiles an implementation copy. Rebuild the target to obtain a verbose
compile command if an incremental build is already up to date.

Fixtures are byte-identical supplied CC02 expected data, not production artifacts.
The driver emits exact vector/chunk digests and actual framing lengths, lifecycle
checks, observed/expected state refusals, retained-owner and cancellation tests.
It uses Foundation only to read test JSON/hex and report assertions. Production
hashing/framing is exclusively the actual root private module importing Crypto.
Owner conservative debit shown in the driver is explicitly a policy example,
not qualification of any T05/T08/T14 gateway. No engine report or accepted artifact
is minted. Tests distinguish complete fixture raw hashing from incremental SCCD
production hashing; neither qualifies a canonical Content value codec.
