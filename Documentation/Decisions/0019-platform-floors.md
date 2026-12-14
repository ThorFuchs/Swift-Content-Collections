# 0019 — Platform floors macOS 15 and iOS 18

**Status:** Accepted by the owner on 2026-12-13 (platform policy for all first-party packages).

The package required macOS 27 and iOS 27 only because the format packages did. Swift-JSON
and Swift-YAML/TOML/CSV (0.1.2) now declare macOS 15 and iOS 18, Swift-GFM and Swift-Liquid
declare less, so the higher floor excluded users for no technical reason.

The package and its examples now declare macOS 15 and iOS 18. Linux stays a first-class
target and CI runs on Linux x86_64, Linux arm64 and macOS; the macOS job builds against the
new deployment target, so an API newer than macOS 15 fails the build. WASI follows once the
package has no C dependency left (swift-crypto is removed after Swift-JSON 1.13).
