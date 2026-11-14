# Private PNG framing prerequisite

`CContentMedia` now contains the S15 bounded memory-only PNG framing gate. It
checks the signature, first/unique IHDR framing, bounded complete chunk lengths,
presence of IDAT, terminal zero-length IEND with no trailing bytes, and absence
of `acTL`, `fcTL` and `fdAT`. Explicit input and chunk-observation caps are
inclusive and cannot exceed the S15 initial maxima. A synchronous nonescaping
caller checkpoint is checked before work, each chunk and result publication;
failure publishes no partial observation. The implementation allocates no
memory and its one externally visible symbol has the `scc_` prefix.

This is an **unqualified framing observation**. It does not verify chunk CRCs,
decode data, check image dimensions/pixels, prove complete PNG semantics or
issue a media receipt. The test explicitly shows that a CRC mutation can pass
this framing check; the actual pinned libpng backend must reject it. No native
engine, generated source/configuration or `Native.lock` is claimed, and the
`CContentMedia` scaffold guard remains. The original S15 fixtures and contracts
are unchanged.

The actual source compiled independently with the selected Xcode 27.2 toolchain,
macOS 27.2 SDK and macOS 27 deployment target. The direct C executable reached
`PNG_FRAME_001`–`006` in debug, optimized and Address/Undefined Behavior
Sanitizer builds: actual static/truncated/trailing fixtures, every strict prefix, hostile
length, APNG marker variants, exact/zero limits, deterministic cancellation,
invalid arguments and the explicit CRC limitation. An `nm` inspection of this
one object found only `_scc_media_png_frame_scan_v1` as a defined global; it is
not a full native closure or external-link namespace audit.

A fresh root Compiler build still fails at an existing native guard. This run
reached `CContentHTML`; the immediately prior Compiler build reached
`CContentMedia`. Both, URL support and Compiler's own guard remain. The seven
selected media source revisions, actual selected source units, generated
configs, notices, allocator/thread bounds, complete decoder tests and full
link/symbol inventory remain to be prepared and qualified. There is no accepted
plan, source envelope, generation, pin, exposure or Liquid/Vapor host result
from this work. Exact commands, source/fixture identities, binaries and logs
are in `Evidence/runs/png-framing-prerequisite-2026-11-14/`.
