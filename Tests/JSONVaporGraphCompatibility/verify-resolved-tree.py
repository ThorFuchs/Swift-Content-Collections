#!/usr/bin/env python3
"""Check a real SwiftPM dependency tree, lock, checkout commits and cache origins."""
import json
from pathlib import Path
import subprocess
import sys


def git(*args):
    return subprocess.check_output(["git", *map(str, args)], text=True, stderr=subprocess.PIPE, timeout=30).strip()


def normalized(url):
    return url.removesuffix(".git").lower()


def main():
    if len(sys.argv) != 5:
        raise ValueError("expected tree JSON, lock, clean Content root and SwiftPM scratch path")
    tree_path, lock_path, content_root, scratch = map(Path, sys.argv[1:])
    tree = json.loads(tree_path.read_text())
    lock = json.loads(lock_path.read_text())
    if lock.get("version") not in (2, 3) or not lock.get("pins"):
        raise ValueError("unsupported or empty lock")
    pins = {}
    for pin in lock["pins"]:
        name = pin["identity"].lower()
        if name in pins or pin.get("kind") != "remoteSourceControl":
            raise ValueError("duplicate identity or non-remote lock source")
        pins[name] = pin
    content_root = content_root.resolve()
    consumer_root = Path(tree["path"]).resolve()
    checkout_root = (scratch / "checkouts").resolve()
    repository_root = (scratch / "repositories").resolve()
    found = {}
    parents = {}
    visits = 0

    def visit(node, parent=None, depth=0):
        nonlocal visits
        visits += 1
        if visits > 4096 or depth > 128:
            raise ValueError("dependency tree exceeds finite review bounds")
        name = node["identity"].lower()
        if parent is not None:
            parents.setdefault(name, set()).add(parent)
        facts = (node["url"], node["version"], str(Path(node["path"]).resolve()))
        if name in found and found[name] != facts:
            raise ValueError(f"inconsistent tree entries for {name}")
        found[name] = facts
        for child in node.get("dependencies", []):
            visit(child, name, depth + 1)

    visit(tree)
    local = {tree["identity"].lower()}
    content_matches = [name for name, (_, _, path) in found.items() if Path(path) == content_root]
    if len(content_matches) != 1 or Path(found[tree["identity"].lower()][2]) != consumer_root:
        raise ValueError("expected exactly one explicit Content root and one consumer root")
    local.add(content_matches[0])
    if set(found) - local != set(pins):
        raise ValueError("dependency tree and lock contain different remote identities")
    if git("-C", content_root, "status", "--porcelain"):
        raise ValueError("Content root is not a clean checkout")
    rows = []
    for name in sorted(pins):
        pin = pins[name]
        url, version, path = found[name]
        path = Path(path)
        expected_url = pin["location"]
        if not url.startswith("https://") or normalized(url) != normalized(expected_url):
            raise ValueError(f"tree/lock URL mismatch for {name}")
        if path.parent != checkout_root:
            raise ValueError(f"unexpected non-SwiftPM checkout path for {name}")
        state = pin["state"]
        if state.get("version") is not None and state["version"] != version:
            raise ValueError(f"tree/lock version mismatch for {name}")
        actual = git("-C", path, "rev-parse", "HEAD")
        if actual != state.get("revision") or git("-C", path, "status", "--porcelain"):
            raise ValueError(f"checkout revision or cleanliness mismatch for {name}")
        origin = git("-C", path, "config", "--get", "remote.origin.url")
        origin_path = Path(origin).resolve()
        if origin_path.parent != repository_root:
            raise ValueError(f"unexpected checkout origin for {name}")
        source = git("--git-dir", origin_path, "config", "--get", "remote.origin.url")
        if normalized(source) != normalized(expected_url):
            raise ValueError(f"SwiftPM cache source mismatch for {name}")
        rows.append({"identity": name, "url": expected_url, "revision": actual,
                     "version": state.get("version"), "parents": sorted(parents.get(name, []))})
    print(json.dumps({"scope": "actual tree, pin and checkout/cache origins only; not constraint, security or runtime qualification",
                      "contentRevision": git("-C", content_root, "rev-parse", "HEAD"),
                      "remoteCount": len(rows), "allObservedSourcesMatch": True,
                      "sources": rows}, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, json.JSONDecodeError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        print(f"resolved-tree audit failed: {error}", file=sys.stderr)
        sys.exit(1)
