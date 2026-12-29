#!/usr/bin/env bash
set -euo pipefail

tmp_dir=$(mktemp -d)
website_pid=
cleanup() {
  if [[ -n "$website_pid" ]]; then
    kill "$website_pid" 2>/dev/null || true
    wait "$website_pid" 2>/dev/null || true
  fi
  rm -rf "$tmp_dir"
}
trap cleanup EXIT

swift run -c release --skip-build swift-content check --root Examples/Blog/content
swift run -c release --skip-build swift-content export --root Examples/Blog/content > "$tmp_dir/first.json"
swift run -c release --skip-build swift-content export --root Examples/Blog/content > "$tmp_dir/second.json"
cmp "$tmp_dir/first.json" "$tmp_dir/second.json"
swift run -c release --skip-build swift-content export --root Examples/Blog/content --collection articles > "$tmp_dir/articles.json"
swift run -c release --skip-build swift-content export --root Examples/Blog/content --view publishedArticles > "$tmp_dir/view.json"
grep -q '"authorName":"Grace Hopper"' "$tmp_dir/articles.json"
grep -q '"authorName":"Grace Hopper"' "$tmp_dir/view.json"
swift run -c release --skip-build swift-content check --root Examples/Blog/content --config legacy-content.json --format json > "$tmp_dir/legacy.json"
# Historical unversioned witness: 60a015dfd2714b0892167025cad59e39ce00b0686832db205175ede872c31296.
# Scripts/legacy-generation-oracle.py independently reconstructs that digest and this V2 value.
grep -q 'e7a5dd81e77e5879ca083d968befaae6c30c885d77206df514f20f787cf1b1d8' "$tmp_dir/legacy.json"

# Exercise real CLI failure classification and output-file atomicity on a disposable content tree.
cp -R Examples/Blog/content "$tmp_dir/broken"
printf 'previous' > "$tmp_dir/output.json"
printf '[' > "$tmp_dir/broken/transforms/article.jq"
if swift run -c release --skip-build swift-content export --root "$tmp_dir/broken" -o "$tmp_dir/output.json" > "$tmp_dir/failed.out" 2> "$tmp_dir/failed.err"; then
  echo 'invalid transform unexpectedly succeeded' >&2; exit 1
else
  status=$?
fi
[[ "$status" -eq 2 && ! -s "$tmp_dir/failed.out" && -s "$tmp_dir/failed.err" ]]
[[ "$(cat "$tmp_dir/output.json")" == 'previous' ]]
printf 'error("private")' > "$tmp_dir/broken/transforms/article.jq"
if swift run -c release --skip-build swift-content export --root "$tmp_dir/broken" -o "$tmp_dir/output.json" > "$tmp_dir/failed.out" 2> "$tmp_dir/failed.err"; then
  echo 'failing transform unexpectedly succeeded' >&2; exit 1
else
  status=$?
fi
[[ "$status" -eq 1 && ! -s "$tmp_dir/failed.out" && -s "$tmp_dir/failed.err" ]]
[[ "$(cat "$tmp_dir/output.json")" == 'previous' ]]
rm "$tmp_dir/broken/transforms/article.jq"
if swift run -c release --skip-build swift-content check --root "$tmp_dir/broken" > "$tmp_dir/failed.out" 2> "$tmp_dir/failed.err"; then
  echo 'missing transform unexpectedly succeeded' >&2; exit 1
else
  status=$?
fi
[[ "$status" -eq 1 && ! -s "$tmp_dir/failed.out" && -s "$tmp_dir/failed.err" ]]
printf '\377' > "$tmp_dir/broken/transforms/article.jq"
if swift run -c release --skip-build swift-content check --root "$tmp_dir/broken" > "$tmp_dir/failed.out" 2> "$tmp_dir/failed.err"; then
  echo 'invalid UTF-8 unexpectedly succeeded' >&2; exit 1
else
  status=$?
fi
[[ "$status" -eq 1 && ! -s "$tmp_dir/failed.out" && -s "$tmp_dir/failed.err" ]]
printf '.' > "$tmp_dir/broken/transforms/article.jq"
if swift run -c release --skip-build swift-content export --root "$tmp_dir/broken" -o "$tmp_dir/output.json" > "$tmp_dir/failed.out" 2> "$tmp_dir/failed.err"; then
  echo 'schema-invalid output unexpectedly succeeded' >&2; exit 1
else
  status=$?
fi
[[ "$status" -eq 1 && ! -s "$tmp_dir/failed.out" && -s "$tmp_dir/failed.err" ]]
[[ "$(cat "$tmp_dir/output.json")" == 'previous' ]]
printf '{"version":1,"collections":{},"materializations":{"bad":{"from":"x","transform":4}}}' > "$tmp_dir/broken/content.json"
if swift run -c release --skip-build swift-content check --root "$tmp_dir/broken" > "$tmp_dir/failed.out" 2> "$tmp_dir/failed.err"; then
  echo 'malformed manifest unexpectedly succeeded' >&2; exit 1
else
  status=$?
fi
[[ "$status" -eq 2 && ! -s "$tmp_dir/failed.out" && -s "$tmp_dir/failed.err" ]]

# A core-only consumer (traits: []) must resolve neither Swift-Liquid nor swift-argument-parser (ADR 0021).
swift run --package-path Examples/CoreOnly CoreOnly
swift run --package-path Examples/CoreOnly Catalog > "$tmp_dir/catalog.txt"
cmp "$tmp_dir/catalog.txt" Examples/CoreOnly/expected-catalog.txt
swift test --package-path Examples/CoreOnly
if grep -Eq '"identity" : "(swift-liquid|swift-argument-parser)"' Examples/CoreOnly/Package.resolved; then
    echo "Examples/CoreOnly resolved a trait-gated dependency" >&2
    exit 1
fi
swift build --disable-default-traits
swift run --package-path Examples/Basics Basics
swift run --package-path Examples/Basics IDLookup > "$tmp_dir/id-lookup.txt"
grep -q '^lookup "7" -> seven$' "$tmp_dir/id-lookup.txt"
grep -q '^lookup "7.0" -> no entry$' "$tmp_dir/id-lookup.txt"
grep -q 'duplicateID' "$tmp_dir/id-lookup.txt"
swift run --package-path Examples/Basics SourceRevisions > "$tmp_dir/revisions.txt"
grep -q '^live read  : a=10 EUR, b=900 EUR$' "$tmp_dir/revisions.txt"
grep -q '^  matches A: true$' "$tmp_dir/revisions.txt"
swift run --package-path Examples/Basics ResidentLiquid
swift run --package-path Examples/Basics TabSeparated
swift run -c release --skip-build swift-content export --root Examples/Basics/catalog > "$tmp_dir/tsv.json"
grep -q '"price":9007199254740993' "$tmp_dir/tsv.json"
grep -q '"name":"Pens\\u0009assorted"' "$tmp_dir/tsv.json"
swift run --package-path Examples/Blog Blog
swift run --package-path Examples/Blog ResidentMarkdown > "$tmp_dir/resident-first.html"
swift run --package-path Examples/Blog --skip-build ResidentMarkdown > "$tmp_dir/resident-second.html"
cmp "$tmp_dir/resident-first.html" "$tmp_dir/resident-second.html"
cmp "$tmp_dir/resident-first.html" Examples/Blog/expected-resident.html
swift run --package-path Examples/Blog MaterializedArticles > "$tmp_dir/materialized-first.html"
swift run --package-path Examples/Blog --skip-build MaterializedArticles > "$tmp_dir/materialized-second.html"
cmp "$tmp_dir/materialized-first.html" "$tmp_dir/materialized-second.html"
cmp "$tmp_dir/materialized-first.html" Examples/Blog/expected-materialized.html
swift run --package-path Examples/Blog PreparedArticles > "$tmp_dir/prepared.txt"
cmp "$tmp_dir/prepared.txt" Examples/Blog/expected-prepared.txt
swift test --package-path Examples/Blog
swift run --package-path Examples/Basics DirectoryMetadata > "$tmp_dir/directory-metadata.txt"
cmp "$tmp_dir/directory-metadata.txt" Examples/Basics/expected-directory-metadata.txt
swift run --package-path Examples/Basics IncompletePages > "$tmp_dir/incomplete-pages.txt"
cmp "$tmp_dir/incomplete-pages.txt" Examples/Basics/expected-incomplete-pages.txt
swift run --package-path Examples/Basics ObjectKeys > "$tmp_dir/object-keys.txt"
cmp "$tmp_dir/object-keys.txt" Examples/Basics/expected-object-keys.txt
# The public read model: no private value in any output, and what a failed refresh keeps or drops.
swift run --package-path Examples/Publication PublicBlog > "$tmp_dir/public-blog.txt"
cmp "$tmp_dir/public-blog.txt" Examples/Publication/expected-public-blog.txt
swift run --package-path Examples/Publication --skip-build PublicBlog --export > "$tmp_dir/public-blog.json"
if grep -q PRIVATE "$tmp_dir/public-blog.json"; then
  echo 'the public export contains a private value' >&2; exit 1
fi
swift test --package-path Examples/Publication
# A reader for two editions, next to the library and as a package elsewhere.
swift test --package-path Examples/Reader
swift run --package-path Examples/Reader Reader > "$tmp_dir/reader.txt"
cmp "$tmp_dir/reader.txt" Examples/Reader/expected-reader.txt
swift run --package-path Examples/Reader PublishEditions > "$tmp_dir/publish-editions.txt"
cmp "$tmp_dir/publish-editions.txt" Examples/Reader/expected-publish-editions.txt
bash Scripts/qualify-external-reader.sh --checkout .
# Full-text search with the filters of the views.
swift test --package-path Examples/Search
swift run --package-path Examples/Search SearchBlog > "$tmp_dir/search-blog.txt"
cmp "$tmp_dir/search-blog.txt" Examples/Search/expected-search-blog.txt
# One JSON object per line, as a format of the host.
swift test --package-path Examples/LineRecords
swift run --package-path Examples/LineRecords ReadLines > "$tmp_dir/read-lines.txt"
cmp "$tmp_dir/read-lines.txt" Examples/LineRecords/expected-read-lines.txt
# Generated records: equal content, and what the limits refuse. Times are measured elsewhere.
swift test --package-path Examples/Load
if grep -Eq '"identity" : "swift-(sql|sqlite|content-engine)"' Package.resolved Examples/{Basics,Blog,CoreOnly,LineRecords,Load,Publication,Reader,Website}/Package.resolved; then
  echo 'a package without a database resolved one' >&2; exit 1
fi
grep -A 6 '"identity" : "swift-sqlite"' Examples/Search/Package.resolved | grep -q '"version" : "1\.'
for example in Reader Search; do
  grep -A 6 '"identity" : "swift-json"' "Examples/$example/Package.resolved" | grep -q '"version" : "2\.'
done
swift build --package-path Examples/Website
swift test --package-path Examples/Website
# Static output and HTTP response are the reference, byte for byte.
check_website() {
  local port="$1"
  swift run --package-path Examples/Website --skip-build Website --render-static > "$tmp_dir/static.html"
  cmp "$tmp_dir/static.html" Examples/Blog/expected-materialized.html
  swift run --package-path Examples/Website --skip-build Website serve --hostname 127.0.0.1 --port "$port" > "$tmp_dir/website.log" 2>&1 &
  website_pid=$!
  for attempt in {1..30}; do
    if { exec 3<>"/dev/tcp/127.0.0.1/$port"; } 2>/dev/null; then
      printf 'GET / HTTP/1.0\r\nHost: localhost\r\nConnection: close\r\n\r\n' >&3
      cat <&3 > "$tmp_dir/response"
      exec 3>&-
      break
    fi
    if ! kill -0 "$website_pid" 2>/dev/null; then
      cat "$tmp_dir/website.log" >&2
      exit 1
    fi
    sleep 1
  done
  if [[ ! -f "$tmp_dir/response" ]] ||
     ! head -n 1 "$tmp_dir/response" | grep -Eq '^HTTP/1\.[01] 200' ||
     ! grep -q 'Hello, collections' "$tmp_dir/response"; then
    cat "$tmp_dir/website.log" >&2
    if [[ -f "$tmp_dir/response" ]]; then cat "$tmp_dir/response" >&2; fi
    echo 'Website did not render the expected post' >&2
    exit 1
  fi
  exec 4<>"/dev/tcp/127.0.0.1/$port"
  printf 'GET /articles HTTP/1.0\r\nHost: localhost\r\nConnection: close\r\n\r\n' >&4
  IFS= read -r response_status <&4
  if [[ ! "$response_status" =~ ^HTTP/1\.[01][[:space:]]200 ]]; then
    echo "Unexpected articles response: $response_status" >&2
    exit 1
  fi
  while IFS= read -r response_header <&4; do
    [[ "$response_header" == $'\r' ]] && break
  done
  cat <&4 > "$tmp_dir/http-articles.html"
  exec 4>&-
  cmp "$tmp_dir/static.html" "$tmp_dir/http-articles.html"
  kill "$website_pid" 2>/dev/null || true
  wait "$website_pid" 2>/dev/null || true
  website_pid=""
}
check_website 18081
