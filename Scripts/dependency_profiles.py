"""Explicit audit-only dependency views; the original candidate inventory is immutable."""
from copy import deepcopy
import json


def swift_candidates(root, profile):
    baseline = json.loads((root / "Dependencies/candidates-v1.json").read_text())["swift"]
    if profile == "baseline":
        return baseline
    if profile not in ("json19-candidate", "json19-selected"):
        raise ValueError("unknown dependency audit profile")
    proposal = json.loads((root / "Documentation/Contracts/json19-migration-candidate-v1.json").read_text())
    if proposal["state"] != "implementationCandidateNotSelected":
        raise ValueError("JSON 1.9 overlay must remain explicitly unselected")
    entries = deepcopy(baseline)
    matches = [entry for entry in entries if entry["repository"] == "ThorFuchs/Swift-JSON"]
    if len(matches) != 1:
        raise ValueError("expected one baseline Swift-JSON candidate")
    entry = matches[0]
    if (entry["kind"] != "direct" or entry["selection"] != "revision"
            or entry["commit"] != proposal["selected"]["swiftJSONRevision"]
            or entry["url"] != "https://github.com/ThorFuchs/Swift-JSON.git"):
        raise ValueError("baseline Swift-JSON candidate differs from the reviewed overlay")
    entry["selection"] = "exactVersion"
    entry["version"] = proposal["candidate"]["swiftJSONVersion"]
    entry["commit"] = proposal["candidate"]["swiftJSONRevision"]
    if (entry["version"] != "1.9.0"
            or entry["commit"] != "f2a0d12da7028edfbcb0cb307f19a921a3a12d03"):
        raise ValueError("unexpected JSON 1.9 candidate identity")
    if profile == "json19-selected":
        selection = json.loads((root / "Documentation/Contracts/json19-selection-v1.json").read_text())
        if (selection.get("state") != "selectedQualificationInProgress"
                or selection.get("version") != entry["version"]
                or selection.get("revision") != entry["commit"]
                or selection.get("repository") != entry["url"]
                or selection.get("engineProfile") != "json19"):
            raise ValueError("selected JSON profile does not match the reviewed identity")
    return entries
