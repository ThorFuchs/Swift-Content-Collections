# Choosing a package

Decide between this library, Swift Content Engine and a query against a database.

## Overview

| You want to | Use |
|---|---|
| load a directory, or files that you already have in memory, into a validated snapshot | this library alone |
| load from SQLite, Excel or a Git commit, combine several sources, or lead an entry back to its row | [Swift Content Engine](https://github.com/ThorFuchs/Swift-Content-Engine) |
| search, filter or page while somebody types | a query against a database of your app |

This library turns one complete ``ContentFileTree`` into a ``ContentSnapshot``. It decodes the formats, checks schemas, IDs
and references, and computes views and prepared collections. It opens no database.

Swift Content Engine uses this library. It captures its sources with a revision each, checks that the revisions belong
together, and knows for every entry which row or file it came from. For content in SQLite, start with its
[Magazine example](https://github.com/ThorFuchs/Swift-Content-Engine/tree/main/Examples/Magazine).

### A view is not a query

A ``ContentViewDefinition`` is part of the configuration. Its result is computed once, while content loads, and is the same
for every reader. A search field, changing filters or pages of a large table need a query at the moment somebody asks.
Keep a database for that in your app, for example with [Swift-SQLite](https://github.com/ThorFuchs/Swift-SQLite), and fill
it from the entries of a snapshot if the content comes from files. `Examples/Search` in the repository does this.
