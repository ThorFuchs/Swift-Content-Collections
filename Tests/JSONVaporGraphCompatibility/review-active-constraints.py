#!/usr/bin/env python3
"""Compare actual active SwiftPM graph edges with dumped manifest constraints."""
import json
from pathlib import Path
import re
import subprocess
import sys


def version(text):
    match = re.fullmatch(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?", text)
    if not match:
        raise ValueError(f"unsupported semantic version: {text}")
    major, minor, patch, prerelease = match.groups()
    if prerelease is None:
        suffix = (1, ())
    else:
        parts = prerelease.split(".")
        if any(not part or (part.isdigit() and len(part) > 1 and part.startswith("0")) for part in parts):
            raise ValueError(f"invalid semantic prerelease: {text}")
        suffix = (0, tuple((0, int(part)) if part.isdigit() else (1, part) for part in parts))
    return (int(major), int(minor), int(patch), suffix)


def main():
    if len(sys.argv) != 5:
        raise ValueError("expected tree JSON, lock, manifest-dump directory and clean Content root")
    tree_path, lock_path, dumps, content_root = map(Path, sys.argv[1:])
    tree = json.loads(tree_path.read_text())
    lock = json.loads(lock_path.read_text())
    pins = {row["identity"]: row for row in lock["pins"]}
    if len(pins) != len(lock["pins"]) or not pins:
        raise ValueError("duplicate or empty lock")
    edges = set()
    paths = {}
    visits = 0
    def visit(node, depth=0):
        nonlocal visits
        visits += 1
        if visits > 4096 or depth > 128:
            raise ValueError("dependency tree exceeds finite review bounds")
        paths[node["identity"]] = node["path"]
        for child in node.get("dependencies", []):
            edges.add((node["identity"], child["identity"]))
            visit(child, depth + 1)
    visit(tree)
    rows = []
    for parent, child in sorted(edges):
        manifest = json.loads((dumps / (parent + ".json")).read_text())
        matches = []
        for dependency in manifest.get("dependencies", []):
            for kind, entries in dependency.items():
                for entry in entries if isinstance(entries, list) else []:
                    if isinstance(entry, dict) and entry.get("identity") == child:
                        matches.append((kind, entry))
        if len(matches) != 1:
            raise ValueError(f"expected exactly one manifest edge for {parent} -> {child}")
        kind, entry = matches[0]
        if kind == "fileSystem":
            if parent != tree["identity"] or Path(entry["path"]).resolve() != content_root.resolve():
                raise ValueError(f"unexpected local dependency: {parent} -> {child}")
            rows.append({"parent": parent, "child": child, "requirement": "explicit Content checkout", "satisfied": True})
            continue
        if kind != "sourceControl" or child not in pins:
            raise ValueError(f"unresolved or unsupported edge: {parent} -> {child}")
        pin = pins[child]
        locations = entry["location"]["remote"]
        if len(locations) != 1 or locations[0]["urlString"].removesuffix(".git").lower() != pin["location"].removesuffix(".git").lower():
            raise ValueError(f"source URL mismatch: {parent} -> {child}")
        requirement = entry["requirement"]
        state = pin["state"]
        tags = []
        selected_version = state.get("version")
        version_evidence = "lockVersion" if selected_version else None
        if selected_version is None and ("exact" in requirement or "range" in requirement):
            tags = subprocess.check_output(["git", "-C", paths[child], "tag", "--points-at", state["revision"]],
                                           text=True, stderr=subprocess.PIPE, timeout=30).splitlines()
            valid = []
            for tag in tags:
                try:
                    version(tag); valid.append(tag)
                except ValueError:
                    continue
            if len(valid) != 1:
                raise ValueError(f"expected one observed version tag for revision-only pin: {child}")
            selected_version = valid[0]
            version_evidence = "observedTagAtPinnedRevisionNotLockVersion"
        if "exact" in requirement:
            satisfied = version(selected_version) == version(requirement["exact"][0])
        elif "range" in requirement:
            bounds = requirement["range"][0]
            selected = version(selected_version)
            satisfied = version(bounds["lowerBound"]) <= selected < version(bounds["upperBound"])
        elif "revision" in requirement:
            satisfied = state["revision"] == requirement["revision"][0]
        else:
            raise ValueError(f"unsupported requirement: {parent} -> {child}")
        rows.append({"parent": parent, "child": child, "requirement": requirement,
                     "selected": state, "versionEvidence": version_evidence,
                     "observedVersionTag": selected_version if tags else None, "satisfied": satisfied})
    report = {"scope": "Active manifest edge URLs and exact/revision/semantic-version bounds using lock versions or explicitly observed tags at revision pins; not a replacement for SwiftPM's resolver or a security/license/runtime review",
              "activeEdgeCount": len(rows), "unsatisfied": [r for r in rows if not r["satisfied"]], "edges": rows}
    print(json.dumps(report, indent=2))
    return 1 if report["unsatisfied"] else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, json.JSONDecodeError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        print(f"constraint review failed: {error}", file=sys.stderr)
        sys.exit(1)
