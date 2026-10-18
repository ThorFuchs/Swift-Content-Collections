# Swift Content Collections — S12 consumer and sibling hosts

Version 0.1 • 2026-10-18 • Specification milestone, implementation qualification pending.

This packet fixes native preparation, finite host exposure, numeric projection, representation placement, resource delivery and separate Liquid adapter contracts. It grounds sibling mappings in immutable GitHub source snapshots inspected today. The unchanged S11 ZIP under evidence recursively carries all prior contracts and original uploads.

**Current source is decisive:** Swift-JSON main is `0cb8ca40eb3c3bcf479006c2dcd88672f0a9b83b` (2026-10-18, Navigation V1 snapshots and checked public projections); Swift-Liquid main is `1c37b11f1487453772aaae9e6be0cfd75ab2af01` (2026-10-16, parser cost documentation). Liquid currently supplies LiquidValue, LiquidObject, engine/render/inspection/limits/custom-filter APIs. It does **not** supply the proposed closed SystemValues/Views contract or an extended `.$` mode. The expected Swift-Liquid-Vapor remote returned 404 and was absent from the accessible repository inventory. This establishes an unavailable source/interface gate, not a claim about whether an unpublished implementation exists.

The required rich adapter remains dependency-gated. A deliberately selected ordinary-value projection can use existing Liquid APIs; it does not satisfy descriptors/closed-system/qualified-representation integration. There is no automatic fallback from the rich profile. Vapor composition is specified as responsibilities and sequencing; no guessed Vapor API imports are presented as current code.

Read specification/S12-NATIVE-AND-EXPOSURE.md, S12-LIQUID-PROJECTION.md, S12-SYSTEM-CONTRACT-HANDOFF.md, S12-RENDER-BOUNDARY.md, S12-RESOURCES-AND-HOSTS.md and S12-APIS-AND-PACKAGES.md in that order. SOURCE-REGISTER.md separates actual public APIs, internal evidence and proposed contracts. Contracts and expected fixtures are machine-readable; qualification scenarios are planned, not executed Swift tests.

The root retains 16 products and 26 targets. The Liquid adapter is a separate distribution. No root dependency on Liquid or Vapor is added. Run `python3 verify_packet.py` from this directory for artifact consistency; VALIDATION.md states its scope. Full implementation readiness remains false: S04, S13–S16 and the explicit sibling gates remain outstanding.
