# Exposure carrier corrections

This is a bounded Core carrier correction toward a future Storage exposure
preparer. It does not create an accepted generation, read scope, seal, exposure
issuer, Content Liquid projector or Vapor integration.

- `PreparedContentBinding` no longer treats an ordinary value subtree as a
  record page when applying `recordsPerBinding`. Record and view pages still
  obey the inclusive cap. An entry requested through a `.value` carrier must be
  counted from the actual request by the future preparer; the carrier alone
  cannot know whether that value represents an entry selection.
- `PreparedContentExposure` now requires a binding's page report to name the
  same generation and selection as the delivered page, in addition to matching
  positions and continuation bytes. A view report cannot stand in for a
  records page just because their numeric positions happen to agree.

The actual private Core implementation harness reached
`EXPOSURE_CARRIER_001_recordLimitDoesNotRejectValueSubtrees` (zero and exact
record limits, plus a present null value) and
`EXPOSURE_CARRIER_002_pageReportMustMatchSelection` (matching records page and
foreign view report refusal). Its full suite passed 108 tests. The separate
Storage implementation harness passed the 11 `EXP_REQ_001`–`011` request-shape
tests. These use carrier fixtures, not accepted generation or seal evidence.

Original commands, failed sandbox/cache and network attempts, final logs,
binaries, source/lock identities and host tuple are under
`Evidence/runs/exposure-carrier-2026-11-14/`. Qualification is limited to the
recorded Mac arm64 debug harness graphs. These checks do not establish a clean
external public consumer, full cumulative exposure accounting, actual scope
close/pin behavior or a Storage issuer. The working tree remains dirty.

The next real generation remains dependent on complete admitted-plan/build
identity, completed source facts, Compiler semantic evidence, and complete
manifest/closure/seal authority. Storage must then implement atomic selection
and pin, scope lifecycle, and full typed preparation before an exposure issuer
can issue authority. S04 Content integration and the separately distributed
Liquid/Vapor adapter and host gates remain open.
