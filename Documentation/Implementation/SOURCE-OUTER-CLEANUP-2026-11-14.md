# Provisional source cleanup and outer-operation ownership

The provisional session's package-only `abort()` previously returned the
inner memory coordinator's cleanup snapshot directly. If the inner read had
returned while its bridge was suspended, the coordinator could report
`completed` even though the enclosing session operation was still active. If
the inner finish had returned while the session was suspended before
observation verification, it could report `notRequired` in the same
situation. Neither report proved that the outer operation had returned.

The session now returns `pending` for either success-like inner snapshot while
its own operation is in flight. It retains the report's real resident lease
and preserves its primary/cleanup failure and dropped count. Existing pending,
failed and timed-out inner snapshots remain unchanged. The actor still
invalidates the in-flight operation and suppresses its late record or
observation. This is a provisional snapshot, not a final cleanup report or
source-completion evidence.

On the actual authorized memory/JSON route, `PUBLIC_SESSION_024` suspends the
bridge after the coordinator's read, checks repeated aborts remain pending,
then verifies the late record is refused and idle final cleanup completes.
`PUBLIC_SESSION_025` suspends the session after the inner finish and verifies
pending status, the original cancellation signal/sequence and refusal of the
late observation. Both tests failed against the previous code and passed after
the correction. The full Acquisition implementation harness passed 211 tests
in 29 suites. The root Acquisition and Formats targets built against their
root lock. A separate external typecheck rejected the new helper on package
protection; that is not an external package build. The actual harness lock has
the separately recorded transitive differences from the root lock.

The explicitly selected execution tuple was Xcode 27.2 / Swift 6.4.2 / macOS
SDK 27.2 on Mac arm64, Swift language mode 6. Original failed and passing logs,
source/test/lock identities and binaries are retained under
`Evidence/runs/rc1-source-pending-2026-11-14/`. No public interface or type
owner changed; no accepted report, envelope, generation, seal or reader was
issued.

The build-stopping `abortFinal` still rejects an in-flight outer session
operation. Implementing the specified public concurrent abort requires a
bounded owner that includes both the coordinator and outer-session operation
in its deadline, cancellation and final cached report; this change does not
claim that lifecycle. Actual public source opening, complete attempt-bound
provider/decoder/extractor evidence, admitted plan/build binding and the
restricted source-envelope issuer remain open. Native guards, S04 and the
separate Liquid and Vapor gates remain in force.
