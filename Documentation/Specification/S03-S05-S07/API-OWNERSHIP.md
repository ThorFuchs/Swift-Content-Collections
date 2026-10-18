# API ownership delta

registers/api-ownership.json is a cumulative register: all 50 S02 type reservations are retained under their original owner; new types are added here. Existing canonical names ContentSourceProvider, ContentFormatDecoder, ContentRecordExtractor and PreparedContentRepresentation are retained. No redundant ContentProvider or ContentPreparedRepresentation alias is introduced.

| Owner | Added/refined surface |
|---|---|
| ContentCollectionsCore | Pure budget interfaces/leases; schema identity/origins; accepted body/resource/facet/representation metadata and complete prepared payloads |
| ContentCollectionsAcquisition | Source IDs/attempts, declarations/session/registry, scoped host authorization, byte/structured routes, typed decoder/extractor pumps, reports and coordinator-issued envelope |
| ContentCollectionsSchema | Policy/definition/declaration/semantic sidecar; public sibling compilation wrapper; inference profiles/accumulators/reports; complete annotation evaluation |
| ContentCollectionsCompiler | Representation requests/registry/converter/qualifier proposals/reports and controlled admission; shared active ledger implementation and build orchestration |
| ContentCollectionsStorage | Explicit bounded prepareBody/prepareResource/prepareRepresentation operations on the pinned read scope; verified artifact decode |

The pure Core budget interface is the only S02 ownership refinement. Active counters and grants remain higher-layer concerns. Core still depends only on the exact JSON foundation, and the existing 16 root products and acyclic dependency graph are unchanged. Compiler public protocols expose Core/Schema/Acquisition types, never native parser or CSQLite types.

Accepted-handle constructors use internal/package access and verified gateways within the root package. Third-party adapters implement public proposal/report protocols; the root compiler admits their output. The facade uses explicit aliases/forwards for selected supported public types, with no @_exported import. The cumulative register retains previous facade decisions; new authoring/adapter types default to direct module imports until S13 confirms facade ergonomics.

All signature tables are implementation targets requiring Swift 6.4 external-consumer qualification. Concrete backend-native cell/event families remain adapter-private. Future edits must update this register rather than allocating the same conceptual type in multiple modules.
