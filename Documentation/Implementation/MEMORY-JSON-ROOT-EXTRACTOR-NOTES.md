# Private memory JSON root extraction

The private root extractor selects one exact JSON document value from an actual named memory attempt. Its provisional record retains both the decoded value's native region and the local attempt, with an additional admitted record region. It carries sequence zero and no invented byte coordinates. Null, empty strings and empty arrays/objects remain distinct. Callers using an alias must retain the record that owns it.

The actor excludes concurrent reads and finishing across suspension and checks cancellation, attempt and ledger after each await. It never treats an early record as completion: the caller must drain to real decoder EOF and then finalize the actual provider before obtaining local byte counts. Aborting during a suspended read or finish prevents the late result from escaping. Those local counts are not an extractor receipt or source envelope.

This lane issues no public attempt ID or scoped grant, accepted record, complete extractor/coverage evidence, semantic closure, seal or reader. S04 and rich-host issuance remain separate gates. See [the private profile](../Contracts/memory-json-root-extractor-v1.json) and exact-source evidence for test scope.
