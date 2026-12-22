# Contributing

Thank you for your interest. [Documentation/SPEC.md](Documentation/SPEC.md) describes what
the package does and is binding; [AGENTS.md](AGENTS.md) describes how we work, for people and
coding agents alike.

## Build and test

You need Swift 6.4 or later.

```bash
swift build
swift test -c release   # recommended: the schema compiler is much faster optimized
swift test              # the same tests in debug
bash Scripts/qualify-examples.sh   # CLI, examples and expected outputs, as CI runs them
```

CI also runs every test target under WASI and builds for static Linux, Android, macOS and
iOS (`Scripts/cross-platform.sh`). A change to documentation alone skips macOS.
[Documentation/Documentation-Site.md](Documentation/Documentation-Site.md) explains how to
build and check the documentation site.

## Proposing a change

- Open an issue first for new formats, public API or new dependencies; these need an ADR in
  `Documentation/Decisions/`.
- Keep pull requests small and focused, with tests. Behavior changes update SPEC.md in the
  same pull request.
- Use Swift Testing, Swift 6 language mode and strict concurrency. Content values stay
  Swift-JSON `JSON`; never convert them through `Double`, `Any` or `Codable` dictionaries.
- Every new `ContentError.Code` needs a negative test.

## License

By contributing you agree that your contributions are licensed under the
[Apache License 2.0](LICENSE).
