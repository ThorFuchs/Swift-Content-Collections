# 0006 — swift-argument-parser for the CLI

Status: accepted, 16 November 2026.

**Context.** SPEC §14 defines the `swift-content` executable with `check` and `export`. We need strict option parsing, `--help`, `--version`, clear usage errors and shell completion.

**Decision.** Use Apple's `swift-argument-parser` (`1.6.0..<2.0.0`) in the CLI targets only. The library products do not depend on it.

**Consequences.**
- Usage errors are mapped to exit code `2` (ArgumentParser's default is 64), matching SPEC §14.
- Help and completion come from the declarations, so they cannot drift from the real options.
