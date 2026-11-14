#!/usr/bin/env python3
"""Verify this witness's real pins; extra transitive sources still need review."""
import hashlib
import json
from pathlib import Path
import sys

JSON_REVISION = "f2a0d12da7028edfbcb0cb307f19a921a3a12d03"
VAPOR_REVISION = "bb56fa8a8fddd0ad7bea8dd665f1145bc4c39c7b"


def read(path):
    data = json.loads(path.read_text())
    if data.get("version") not in (2, 3) or not isinstance(data.get("pins"), list):
        raise ValueError("unsupported or empty lock")
    pins = {}
    for pin in data["pins"]:
        identity = pin["identity"].lower()
        if identity in pins or pin.get("kind") != "remoteSourceControl":
            raise ValueError("duplicate identity or non-remote source")
        pins[identity] = pin
    if not pins:
        raise ValueError("empty lock")
    return pins


def main():
    if len(sys.argv) != 3:
        raise ValueError("expected consumer and candidate-root Package.resolved paths")
    consumer_path, root_path = map(Path, sys.argv[1:])
    consumer, root = read(consumer_path), read(root_path)
    for name, revision, url in (
        ("swift-json", JSON_REVISION, "https://github.com/thorfuchs/swift-json"),
        ("swift-json-vapor", VAPOR_REVISION, "https://github.com/thorfuchs/swift-json-vapor"),
    ):
        pin = consumer.get(name, {})
        if pin.get("state", {}).get("revision") != revision or pin.get("location", "").removesuffix(".git").lower() != url:
            raise ValueError(f"unexpected {name} revision or source mapping")
    if consumer["swift-json"]["state"].get("version") != "1.9.0":
        raise ValueError("Swift-JSON did not resolve as 1.9.0")
    differences = [name for name, pin in root.items() if consumer.get(name) != pin]
    extra = [consumer[name] for name in sorted(consumer.keys() - root.keys())]
    report = {
        "scope": "lock identities only; not binary attestation or transitive constraint review",
        "consumerLockSHA256": hashlib.sha256(consumer_path.read_bytes()).hexdigest(),
        "rootLockSHA256": hashlib.sha256(root_path.read_bytes()).hexdigest(),
        "rootPinDifferences": differences,
        "additionalDependenciesRequireReview": extra,
        "matchesRequiredRootPins": not differences,
    }
    print(json.dumps(report, indent=2))
    return 1 if differences else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, json.JSONDecodeError) as error:
        print(f"graph audit failed: {error}", file=sys.stderr)
        sys.exit(1)
