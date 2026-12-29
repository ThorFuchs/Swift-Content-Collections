# Load: how long a load takes, and where the time goes

Generated passages, each with an author, Unicode text, a decimal and an integer beyond 2^53, loaded from a directory.

```bash
swift test --package-path Examples/Load         # equal content and limits; part of CI
Scripts/measure-load.sh --checkout .            # times and memory, about four minutes
Scripts/measure-load.sh --release 1.2.0 --quick # the same code with a release, without 25,000 records
```

The generator writes its JSON by hand, and every record is compared with the generator before anything is measured. The
tests never look at a time.

## What is measured

| Column | Contents |
|---|---|
| Read | Listing the directory and copying its files |
| Load | Parsing, validation, references, prepared records and generation: one step in the library |

Inside a load, the library reports nothing. The script therefore compares pairs: with and without the schema rules
(`unchecked`), with and without prepared records, a parse alone, and a load with and without activation. Differences
between pairs are estimates.

The first run of each process is listed separately. The file system usually has the files in memory by then, so it shows
a cold process and not a cold disk. Memory is the peak of a process that does one thing (`VmHWM` on Linux, `ru_maxrss` on
macOS), including about 17 MiB for the process itself.

## What it showed

On a shared Linux machine with 4 CPUs (Swift 6.4.2, Swift-JSON 2.0.2, 29 December 2026):

| Records | Load | with prepared records | without schema rules |
|---:|---:|---:|---:|
| 500 | 54 ms | 124 ms | 38 ms |
| 5,000 | 0.31 s | 0.88 s | 0.15 s |
| 25,000 | 1.4 s | 4.4 s | 0.65 s |

- Copying the files takes 3 ms for 25,000 records. The time is in the load, and it grows with the number of records.
- The schema rules are about half of a load. Prepared records make it about three times as long.
- Parsing with positions is about a tenth. The positions give errors their line.
- About 25 ms do not depend on the number of records.
- Activation cannot be told apart from noise. While a new snapshot is prepared and the old one is still served, the peak
  is up to 1.7 times as high.

Up to 1.2.0 this example also measured rows and files from SQLite. Reading was the small part there as well; the
[old README](https://github.com/ThorFuchs/Swift-Content-Collections/blob/1.2.0/Examples/Load/README.md) has the figures.

## Limits

One file of 25,000 records (10 MB) is refused: 8 MiB is the default for one file, and with raised byte limits the JSON
parser's own limits still refuse it, which `ContentLimits` does not change. With 1,000 records in each file, 25,000 load
with the default limits. That is the way to go. A refused capture never cuts anything off, and the active snapshot stays.

## Conclusion

Nothing here justifies a cache or a partial reload. Look again if a real project has more than about 10,000 records, or has
to refresh more often than every few seconds.
