# LiveReader: following a database (experimental)

Keeps the two editions of [../Reader](../Reader/README.md) current while an application writes them. Nobody calls
`refresh`: a commit does. What gets activated is still decided by the capture and the descriptor of that example.

```bash
swift run --package-path Examples/LiveReader FollowEditions   # output: expected-follow-editions.txt
swift test --package-path Examples/LiveReader
```

This is host code, not a feature of the library. `ContentStore` watches nothing.

## Versions

| | Swift-SQLite | Swift-JSON |
|---|---|---|
| This package | revision `88fdcc7f1a3167ed36d3918547cec30abb379a89`, not released | 2.0.1 |
| Reader, SQLite, SQLiteBuilder | 1.7.0 | 2.0.1 |

`SQLiteModelStore.projection` and `requestResync()` are missing in 1.7.0. The pinned revision replaces the version that
the reused packages ask for, so there is one Swift-SQLite and one Swift-JSON in this graph. The other packages do not see
it. `Package.resolved` records both sides, and `Scripts/qualify-examples.sh` checks them.

`LiveRefresh` itself has no dependencies. With 1.7.0, a host that knows its own commits yields to an `AsyncStream` after
each one; a test shows the same result that way. The projection saves the host from remembering to do that.

## A signal is a reason to look

```swift
let live = LiveRefresh(publications, following: database.releases())
await live.run()        // until the task is cancelled or the database is closed
live.check()            // from anywhere: a file or a permission changed
```

`releases()` follows one small value, the label in the table `release`, and names that table. The writer changes the
label in the same transaction as the content. The observed label is not compared with anything: another commit can
follow before the capture starts. The capture reads the revision again, in the transaction that reads the rows, and
compares it with the descriptor.

Refreshes run one after another. Signals during a refresh become one further refresh. So there is **no promise of one
publication per commit**: when C and D follow B quickly, only D may ever be activated.

## What is noticed, and how

| Change | Noticed by |
|---|---|
| Batch through this `SQLiteModelStore` with a new label | the projection |
| Batch for another table, rollback | nothing to notice; no read |
| Batch with the same label | one read of the label, no refresh |
| Full change buffer | the projection reads the newest label |
| Raw SQL, another `SQLiteDatabase`, another process | `requestResync()`, called by whoever knows about the write |
| The same without a new label | **not found by `requestResync()`**, because the observed value is equal; call `check()` |
| Files, descriptor, permission | `check()`, otherwise the timer |

The timer covers everything that nobody signals. After a success it waits for `maximumAge` (60 seconds by default). After
a failure it starts with `firstRetry` and doubles the wait up to `longestRetry`. So a pair of files and rows whose last
signal was lost is still found, and a withdrawn permission takes effect after `maximumAge` at the latest, plus the time of
one refresh. Without a timer (`maximumAge: nil`) the host has to report every such change.

**Order for a publisher.** ../Reader announces the descriptor last. With notifications it is better to write the export,
announce it, and commit the rows last: then the last step is the one that is reported. Both orders are safe. The other
one is refused at first and needs a `check()` or the retry.

## Failures and the end

- Invalid content or a mixed pair keeps the last publication while its editions are permitted. If the permission is gone
  or cannot be read, nothing is served, whatever the reason of the refresh was.
- If the projection throws, the reader refreshes anyway and follows the revisions again after the same growing delay.
- Cancelling the task ends the observation, the timer and a running refresh. `run()` returns when they have ended. The
  last publication stays in the store and **is not checked any more**; a host that must not serve it has to drop the store.
- The database belongs to the application. The reader does not close it.

## Limits

One refresh captures and validates everything again. The capture has the limits of `CaptureLimits`, reading the label has
a timeout of five seconds. Nothing is changed inside an active snapshot.

The tests use barriers and a replaced clock, no waiting times. They run on Linux and macOS in CI. For iOS, CI only builds
the libraries; no test runs there.
