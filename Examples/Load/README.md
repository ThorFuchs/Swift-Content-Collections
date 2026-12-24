# Load: how long a load takes, and where the time goes

Generated passages, each with an author, Unicode text, a decimal and an integer beyond 2^53. The same records come from a
directory, from files stored in SQLite, and from rows.

```bash
swift test --package-path Examples/Load         # equal content and limits; part of CI
Scripts/measure-load.sh --checkout .            # times and memory, about eight minutes
Scripts/measure-load.sh --release 1.1.1 --quick # the same code with a release, without 25,000 records
```

The generator writes its JSON by hand. A directory, a table of files and the rows must give the same generation, and
every record is compared with the generator before anything is measured. The tests never look at a time.

## What is measured

| Column | Contents |
|---|---|
| Read | Listing and reading the directory; or opening the database, the transaction, and closing |
| of it in the transaction | The queries and the copy of their rows, so how long the database is held |
| Rows to JSON | Checking the rows and writing them as files |
| Load | Parsing, validation, references, prepared records and generation: one step in the library |

These steps follow each other and do not overlap; the total is their sum. Inside a load, the library reports nothing. The
script therefore compares pairs: with and without the schema rules (`unchecked`), with and without prepared records, a
parse alone, and a load with and without activation. Differences between pairs are estimates.

The first run of each process is listed separately. The file system usually has the files in memory by then, so it shows
a cold process and not a cold disk. Memory is the peak of a process that does one thing (`VmHWM` on Linux, `ru_maxrss` on
macOS), including about 17 MiB for the process itself.

## What it showed

On a shared Linux machine with 4 CPUs (Swift 6.4.2, Swift-JSON 2.0.2, December 2026; the numbers are in the pull
request that raised Swift-JSON):

- **Loading takes more than 80 percent, not SQLite.** 25,000 rows hold the read transaction for about 55 ms. Writing them
  as JSON takes about 330 ms, the load about 2 s. The time grows with the number of records, not faster.
- **Parsing with positions is about a tenth of a load.** With Swift-JSON 2.0.1 it was half: on the same machine a load of
  25,000 records then takes about 3 s. The positions give errors their line.
- The schema rules are now the largest part, about half of a load of 5,000 records. With prepared records
  a load takes 2.5 to 3 times as long.
- About 25 ms do not depend on the number of records.
- Activation cannot be told apart from noise. While a new snapshot is prepared and the old one is still served, the peak
  is between 1.5 and 2 times as high.

## Limits

| Records in one file | Directory | Stored file | Rows |
|---|---|---|---|
| 5,000 (2 MB) | loads | refused: 1 MiB for one stored file | loads |
| 25,000 (10 MB) | refused: 8 MiB for one file | refused | refused: 8 MiB for one file |

With 1,000 records in each file, 25,000 load from every source with the default limits. That is the way to go: with raised
byte limits, one file of 25,000 records is still refused by the resource limits of the JSON parser, which
`ContentLimits` does not change. A refused capture never cuts anything off, and the active snapshot stays.

## Conclusion

Nothing here justifies a separate way for rows into the loader, a cache or a partial reload. A row path without JSON text
could save at most the writing and the parsing, but would need positions of its own. The first thing to look at is the cost of
positions in Swift-JSON's `parseDocument`: it helps every source and changes no API here. Look again if a real project
has more than about 10,000 records, or has to refresh more often than every few seconds.
