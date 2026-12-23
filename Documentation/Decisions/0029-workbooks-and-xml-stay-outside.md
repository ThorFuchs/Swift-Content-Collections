# 0029 — Workbooks and XML stay outside for now

**Status:** Proposed for 1.2 (issue #78). No format, dependency or manifest change.

| Format | Recommendation | Missing |
|---|---|---|
| XLSX | **Defer.** The requirements are in issue #36 | a reader for sheets, shared strings and cell types |
| XML | **Defer** | a parser with a contract that keeps order and namespaces, and a project that needs it |

NDJSON (issue #77) is different: Swift-JSON already reads each record exactly, so a host needs 73 lines and no new provider.

## What exists

- **Swift-ZIP 0.1.0** reads a workbook's container safely: limits for entries, bytes and ratio, checked paths, checksums,
  no encryption. It covers the container half of issue #36. Nothing found in the related packages reads the sheets inside.
- **Swift-HTML 0.3.0** says that it is not an XML parser.
- **Swift-DocStudio 0.8.0** has an internal XML tree for DOCX. It drops prefixes on purpose, so two attributes or elements
  with the same local name become one. That is right for its use and wrong for general content.
- **Foundation's `XMLParser`** keeps the order and gives the namespace of elements, but only prefixed names for attributes. On
  Linux with Swift 6.4.2, a document that ends early gave `parse() == true`, and only the delegate got the error. The
  text of `&e;`, declared in the document, was dropped without any error. 5,000 nested elements were accepted.

## XML example

```xml
<p xmlns="urn:example:text" xmlns:l="urn:example:link" xmlns:n="urn:example:note">Take the
<em>last</em> ferry, <l:ref l:to="pier" n:to="note-1">the pier</l:ref> closes, <em>early</em>.<n:ref>N</n:ref></p>
```

A faithful form keeps one ordered list of children and writes every name with its namespace, here as `{namespace}name`:

```json
{"name": "{urn:example:text}p", "attributes": {}, "children": [
  "Take the\n",
  {"name": "{urn:example:text}em", "attributes": {}, "children": ["last"]},
  " ferry, ",
  {"name": "{urn:example:link}ref",
   "attributes": {"{urn:example:link}to": "pier", "{urn:example:note}to": "note-1"}, "children": ["the pier"]},
  " closes, ",
  {"name": "{urn:example:text}em", "attributes": {}, "children": ["early"]},
  ".",
  {"name": "{urn:example:note}ref", "attributes": {}, "children": ["N"]}]}
```

A flat object such as `{"em": ["last", "early"], "ref": ["the pier", "N"], "text": "Take the ferry, closes, ."}` loses the
position of every element in the text, the difference between the two `ref`, and one of the two `to`. Nothing in the result
shows the loss. That is why there is no general "XML to JSON" option. A host that knows its vocabulary can map it.

## Who does what

| Parser (a package of its own) | Mapping (host) | Loader (unchanged) |
|---|---|---|
| well-formed input or an error; limits for bytes, depth, nodes, attributes and expansion | which elements become records, IDs and fields | file and record limits |
| no external entities, DTDs or network; refuse what it does not expand | what happens to mixed text, comments and unknown names: refuse, never drop | schema, IDs, references, views |
| ordered children, resolved namespaces, line and column | file, line and pointer in each error | all or nothing; the active snapshot stays |

If no faithful mapping is known, keep the original file next to the content and add a record with its path and what is known about
it. Do not store a lossy copy as if it were the source.

## Revisit when

- **XLSX:** a real project maintains content in workbooks and cannot export TSV or CSV; a maintained package reads sheets on top of
  a bounded ZIP reader; and synthetic files cover the cases of issue #36.
- **XML:** a real project names its vocabulary; a maintained parser meets the first column on Linux and Apple platforms; and
  test files cover mixed text, namespaces, entities, early ends and deep nesting.

Each would then get its own ADR and start as an example of the host, as SQLite and NDJSON did.
