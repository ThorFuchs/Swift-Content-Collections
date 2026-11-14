#!/usr/bin/env python3
"""Compare declared engine identities with an actual SwiftPM lock (static only)."""
import argparse
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
# These are the currently selected implementations, not a historical-profile inventory.
# Require exactly one match for every declaration so a renamed/removed declaration is
# a review failure rather than a silently successful audit.
DECLARATIONS = (
    ("documentDefinition", "Sources/ContentCollectionsFormats/JSONDocumentProfile.swift",
     r'private static let definition: StaticString = "json-document-v1\|Swift-JSON:([0-9a-f]{40})\|'),
    ("effectiveOptions", "Sources/ContentCollectionsFormats/JSONDocumentProfile.swift",
     r'private static let effectiveDefinition: StaticString = "json-document-v1\|Swift-JSON:([0-9a-f]{40})\|'),
    ("memoryRegistry", "Sources/ContentCollectionsFormats/MemoryJSONRegistry.swift",
     r'private static let formatDefinition: StaticString = "json-document-v1\|Swift-JSON:([0-9a-f]{40})\|'),
)


def audit(root: Path, lock: Path) -> dict:
    data = json.loads(lock.read_text())
    if data.get("version") not in (2, 3):
        raise ValueError("unsupported lock version")
    pins = [p for p in data.get("pins", []) if p.get("identity", "").lower() == "swift-json"]
    if len(pins) != 1:
        raise ValueError("expected exactly one swift-json pin")
    pin = pins[0]
    if pin.get("kind") != "remoteSourceControl" or pin.get("location", "").removesuffix(".git").lower() != "https://github.com/thorfuchs/swift-json":
        raise ValueError("unexpected swift-json source mapping")
    revision = pin.get("state", {}).get("revision", "")
    if not re.fullmatch(r"[0-9a-f]{40}", revision):
        raise ValueError("invalid swift-json revision")
    profile_path = "Sources/ContentCollectionsCore/SchemaIdentityPorts.swift"
    profile_text = (root / profile_path).read_text()
    selected = re.findall(r'package static let selected: Self = \.(legacy|json19)', profile_text)
    if len(selected) != 1:
        raise ValueError("schemaProfile: expected exactly one selected engine profile")
    declarations = []
    for name, path, pattern in DECLARATIONS:
        if selected[0] == "json19":
            pattern = pattern.replace("definition:", "definitionJSON19:")
            pattern = pattern.replace("effectiveDefinition:", "effectiveDefinitionJSON19:")
            pattern = pattern.replace("formatDefinition:", "formatDefinitionJSON19:")
            pattern = pattern.replace("json-document-v1", "json-document-v2")
        matches = re.findall(pattern, (root / path).read_text())
        if len(matches) != 1:
            raise ValueError(f"{name}: expected exactly one current declaration, found {len(matches)}")
        declarations.append({"name": name, "path": path, "revision": matches[0], "matchesLock": matches[0] == revision})
    document = (root / "Sources/ContentCollectionsFormats/JSONDocumentProfile.swift").read_text()
    registry = (root / "Sources/ContentCollectionsFormats/MemoryJSONRegistry.swift").read_text()
    if 'switch (_ContentJSONEngineProfile.selected, scope)' not in document or 'Self.selectedFormatDefinition' not in registry:
        raise ValueError("source profiles: selected-engine routing is absent")
    revisions = re.findall(r'case \.' + selected[0] + r': "([0-9a-f]{40})"', profile_text)
    if len(revisions) != 1:
        raise ValueError("schemaProfile: expected exactly one selected engine revision")
    codec = (root / "Sources/ContentCollectionsStorage/SchemaCanonicalCodec.swift").read_text()
    for required in ('engine.wireProfile', 'engine.engineRevision', 'legacyVerificationOnly ? .legacy : .selected'):
        if required not in codec:
            raise ValueError("schemaProfile: expected selected-engine projection is absent")
    declarations.append({"name": "schemaProfile", "path": profile_path, "revision": revisions[0],
                         "matchesLock": revisions[0] == revision})
    return {"scope": "static selected-source declaration and lock comparison only",
            "selectedRevision": revision, "declarations": declarations,
            "matches": all(item["matchesLock"] for item in declarations),
            "binaryOrRuntimeAttested": False}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--lock", type=Path, default=ROOT / "Package.resolved")
    args = parser.parse_args()
    try:
        result = audit(ROOT, args.lock)
        print(json.dumps(result, indent=2))
        return 0 if result["matches"] else 1
    except (OSError, KeyError, TypeError, ValueError, json.JSONDecodeError) as error:
        print(f"JSON provenance audit failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
