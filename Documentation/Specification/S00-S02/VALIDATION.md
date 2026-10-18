# Specification packet validation

**Date:** 18 October 2026, Europe/Berlin.

| Check | Result |
|---|---|
| Inherited detailed rule preservation | 218 rules across all eight source families |
| Canonical source member bytes | 292 match their retained original archive-member hashes |
| Compact F05 rule crosswalk | All 28 summary rules map explicitly; all 36 detailed rules retained |
| Consolidated baseline IDs | BL-01 through BL-40 present |
| Primary root product graph | 16 products; acyclic including the optional Markdown preparation edge |
| Canonical API ownership | 50 unique types, each assigned to one owner |
| Semantic fixture corpus | 14 specification examples parse exactly and match their declared root shapes |
| Exact text/number fixture sanity | Unicode scalar distinctions and long decimal/integer tokens retained |
| Decoder-negative fixture | Actually contains a duplicate decoded key |
| Qualification register | 32 planned implementation checks; none reported as executed Swift tests |
| Relative Markdown links | All authored and canonical relative links resolve |
| Source/readiness status | Full implementation readiness remains false; remaining chapters/dependencies visible |
| SHA-256 manifest and ZIP CRC | Checked after packaging |

The verifier is **static packet/specification validation**, not a Content Collections implementation, inference model or storage proof. No new runtime feasibility experiment was required. The prior Python/SQLite results and narrow Swift 6.2.1 experiments remain attributed to their original packets.

The working environment restarted during assembly. The saved scope/source packet restored all original inputs; canonical copies were rebuilt and their hashes checked. This event does not alter the specification or evidence class.

Run from the extracted packet root:

    python verify_packet.py

This checks the complete file manifest, source/rule references, package graph, API register, fixture sanity and Markdown links. To inspect content before sealing a new packet version, use the explicit --content-only option.

S00–S02 are specified at the documented milestone boundary. The remaining S03–S16 contracts, actual sibling/backend pins, Swift 6.4 consumers, native fault tests and performance qualification remain unfinished.
