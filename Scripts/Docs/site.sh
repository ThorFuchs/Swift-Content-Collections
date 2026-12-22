#!/usr/bin/env bash
# Builds and checks the documentation site for one source checkout.
#
#   bash Scripts/Docs/site.sh --out DIR [--source DIR] [--mode preview|release]
#        [--tag TAG --release-url URL --release-date ISO8601] [--work DIR]
#
# The scripts and the page design come from this checkout (the tooling). The package that is documented comes
# from --source, by default this checkout. A release site documents the checkout of the release tag, with the
# lockfiles, examples and DocC catalogs of that tag.
#
#   1. Scripts/Docs/docc.sh     one DocC archive per library product, warnings are errors
#   2. Scripts/Docs/results.py  the CLI, the examples, the quick starts and the catalog's states, really run
#   3. Scripts/Docs/site.py     the site
#   4. Scripts/Docs/check-site.py
#
# --out and --work must be new or empty. --work keeps the archives and results, so that steps 3 and 4 can be
# repeated alone while working on the page.
#
# Preview:  bash Scripts/Docs/site.sh --out /tmp/site && python3 Scripts/Docs/serve.py /tmp/site
# Adapted from Scripts/Docs/site.sh of Swift Math Engine (Apache-2.0).
set -euo pipefail

tooling="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$tooling" out="" work="" mode=preview tag="" release_url="" release_date=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) out="$2"; shift 2 ;;
    --source) source_dir="$2"; shift 2 ;;
    --work) work="$2"; shift 2 ;;
    --mode) mode="$2"; shift 2 ;;
    --tag) tag="$2"; shift 2 ;;
    --release-url) release_url="$2"; shift 2 ;;
    --release-date) release_date="$2"; shift 2 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
[[ -n "$out" ]] || { echo "usage: site.sh --out DIR [options]" >&2; exit 2; }
source_dir="$(cd "$source_dir" && pwd)"
work="${work:-$(mktemp -d)}"
mkdir -p "$work"
work="$(cd "$work" && pwd)"
sha="$(git -C "$source_dir" rev-parse HEAD)"
tooling_sha="$(git -C "$tooling" rev-parse HEAD)"
repository=ThorFuchs/Swift-Content-Collections
echo "== Documenting $sha ($mode) with the tooling at $tooling_sha; working files in $work"
swift --version 2>&1 | head -1

echo "== 1. DocC"
DOCS_HOSTING_BASE="${repository#*/}" DOCS_SOURCE_URL="https://github.com/$repository/blob/$sha" \
  bash "$tooling/Scripts/Docs/docc.sh" "$work/archives" "$source_dir"

echo "== 2. Results"
python3 "$tooling/Scripts/Docs/results.py" --source "$source_dir" --out "$work/results" --work "$work/packages"

echo "== 3. Site"
python3 "$tooling/Scripts/Docs/site.py" --source "$source_dir" --sha "$sha" --tooling-sha "$tooling_sha" \
  --archives "$work/archives" --results "$work/results" --out "$out" --mode "$mode" \
  --tag "$tag" --release-url "$release_url" --release-date "$release_date"

echo "== 4. Checks"
check=(python3 "$tooling/Scripts/Docs/check-site.py" "$out" --source "$source_dir" --work "$work" --expect-sha "$sha")
if [[ "$mode" == release ]]; then check+=(--expect-version "${tag#v}"); fi
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then check+=(--report "$GITHUB_STEP_SUMMARY"); fi
"${check[@]}"
