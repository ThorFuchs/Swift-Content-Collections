# ContentMediaQualificationTests

Implement the assertions assigned to T17; select exact obligations and fixture IDs in Documentation/Implementation/obligations-v1.json. Link each reached test/assertion to its ID in the return. Keep malformed/late-tail/cancellation/unknown-durable outcomes applicable to this suite. Remove the compile guard only with actual assertions; skips, empty filters and test doubles do not qualify production behavior. Root swift test builds all test target dependencies, even with --filter. Use Tests/Portable for the early Core-only boundary.
