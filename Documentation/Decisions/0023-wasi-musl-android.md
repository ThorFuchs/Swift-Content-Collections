# 0023 — WASI, static Linux and Android

**Status:** Accepted by the owner on 2026-12-14 (roadmap decision E4: WASI in 1.0) and 2026-12-19 (provider audit sprint CC11).

ADR 0019 named WASI as the next platform once no C dependency was left. Since the swift-crypto removal
there is none, and Swift-GFM, Swift-Liquid and the format packages build for WASI, so E4's caveat for
Markdown is resolved.

All products and traits now build for WASI (`wasm32-unknown-wasip1`), static Linux (Musl) and Android
(aarch64, API 28). The code changes are platform imports (`Musl`, `Android`, `WASILibc`), a directory
listing through `FileManager` on WASI (WASILibc's `dirent` name is not imported), no Ctrl-C handler in
`swift-content` on WASI, and one real 32-bit fix: the generation digest asked Swift-JSON for an input
capacity above `Int.max` on wasm32, so every load failed there.

CI runs every test target under wasmtime 51.0.1 and builds Musl and Android (no Swift Testing runtime in
the static SDK, no device for Android). `Scripts/cross-platform.sh` pins SDKs, wasmtime and the NDK by
SHA-256. Tests needing threads, FIFOs, sockets, permissions or symlinks leaving a preopen are compiled
out on WASI; the behaviour they cover is the shared POSIX path tested on Linux and macOS.
