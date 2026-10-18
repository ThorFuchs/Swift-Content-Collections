# Storage import and authority boundary

Stage this package outside the root/source trees using Scripts/run_storage_external.py
against a clean committed root. SCC_ROOT_CHECKOUT identifies the explicit unpublished
checkout. The positive control imports/links the actual Storage product and checks
existing public dependency values. Six negative probes require intended package
access refusals, followed by an independent successful positive build. This is
public import/link and authority-refusal evidence, never public SCCV execution or
a reader/store/accepted artifact consumer. Actual SCCV execution is privileged
private evidence in Tests/StorageImplementation.
