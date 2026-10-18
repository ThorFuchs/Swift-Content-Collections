# Illustrative acquisition examples

These files **illustrate the constitutional boundaries**, not runnable `Swift-Content-Collections` 0.1 configuration syntax. No configuration/manifest parser has been implemented. The host grants access separately; manifests do not mint filesystem/network credentials.

- `acquisition-plan.example.json` — three logical sources assembled from a local JSON file, CSV table and Markdown directory; format/extractor selection explicit.
- `source-envelope.example.json` — example observed source facts and revision/consistency evidence; the digest fields are placeholders, not measured hashes.
- `authors.json` — small author records.
- `articles.csv` — preserves an article ID with leading zero and an empty summary field.
- `content/0001.md` — Markdown document with YAML front matter; the YAML profile must be qualified before this example is runnable.
- `expected-inference-policy.example.json` — illustrative conservative schema synthesis policy, not the final JSON Schema lockfile.

A successful build would produce qualified Content Entries and a sealed generation only after all sources complete, normalized JSON passes the selected Content Schema and required relationships resolve. A failed second build must retain the previous generation.
