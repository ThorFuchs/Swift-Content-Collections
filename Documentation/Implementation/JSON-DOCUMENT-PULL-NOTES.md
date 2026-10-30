# Private strict JSON-document pull

The existing Formats target now contains a real private single-document decoder
using the selected public Swift-JSON `JSONValueSequence`, fed by the restricted
Acquisition byte input. It accepts one exact JSON root only after the sibling's
strict trailing-data and EOF checks. No parser or decimal engine is copied. A
malformed or incomplete tail fails rather than yielding the earlier prefix.

The sibling iterator supplies no public work report at the selected pin. This
profile admits and fully debits its finite native work/numeric allowance up front,
retains a conservative native region through the actual call and any output
owner, and separately admits/charges the source-chunk copy. Its narrow unchecked
Sendable iterator box is reachable only through the decoder actor's exclusive
reading state: competing pulls fail, abort does not mutate the in-flight iterator,
and the region remains live until actual return. The precise profile and limits
are in [json-document-pull-v1.json](../Contracts/json-document-pull-v1.json).

`JSON_DOC_001`–`009` cover actual native document/EOF, late invalid tails,
null/empty distinction, duplicate keys, abort after native return and retained
native ownership, exact underfunded work admission, output lifetime, concurrent
pull rejection, cancellation and actual ancestor-clamped native options/full
debit. The combined Acquisition/Formats harness passed 27 Swift Testing cases
on Mac arm64 debug. Earlier compiler/test attempts and their corrections remain
in the evidence. Explicit test-only root dependency edges were added to match
actual imports; the ordinary implementation graph is unchanged.

The private decoder and local cursor summary do not establish provider
finalization, extractor/coverage/consistency, source-session operation token,
source envelope, Compiler acceptance, seal or pinned reader. Array/NDJSON and
other format services remain open, along with selected-pin S04 migration,
rich-host, native and release qualification.
