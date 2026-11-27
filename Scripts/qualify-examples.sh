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

swift run --package-path Examples/Basics Basics
swift run --package-path Examples/Blog Blog
swift build --package-path Examples/Website
swift run --package-path Examples/Website --skip-build Website serve --hostname 127.0.0.1 --port 18081 > "$tmp_dir/website.log" 2>&1 &
website_pid=$!
for attempt in {1..30}; do
  if curl -fsS http://127.0.0.1:18081/ > "$tmp_dir/index.html" 2>/dev/null; then
    break
  fi
  if ! kill -0 "$website_pid" 2>/dev/null; then
    cat "$tmp_dir/website.log" >&2
    exit 1
  fi
  sleep 1
done
if ! grep -q 'Hello, collections' "$tmp_dir/index.html"; then
  cat "$tmp_dir/website.log" >&2
  echo 'Website did not render the expected post' >&2
  exit 1
fi
