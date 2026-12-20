# Archive

Material that is no longer binding. [SPEC.md](../SPEC.md) is the only specification.

| What | Where |
|---|---|
| `spec-v0/` | Process documents of the first implementation (this folder) |
| spec-v0 implementation (code, tests, fixtures) | tag `archive/spec-v0-implementation` |
| S00–S15 specification packets, with their canonical corpus, atlas fixtures and evidence (28 MB) | `Documentation/Specification/` at commit [55dedb8](https://github.com/ThorFuchs/Swift-Content-Collections/tree/55dedb8/Documentation/Specification) |
| Former `Evidence/` folder (bootstrap notes only) | same commit, `Evidence/` |
| Dated reviews and audits of November 2026 | [`Reviews/`](Reviews/) in this folder. Their links into source files, `Evidence/`, `Planning/` and `Implementation/` point at the earlier implementation and resolve only at commit 55dedb8 or tag `archive/spec-v0-implementation`. |

To read the packets locally:

```sh
git worktree add ../scc-specification 55dedb82e04eecf46c94496b3b6b7fe6864ca222
```

The packets were removed from `main` on 2026-12-19 (roadmap decision E1) so that a checkout
of the package is about 2 MB instead of 30 MB.
