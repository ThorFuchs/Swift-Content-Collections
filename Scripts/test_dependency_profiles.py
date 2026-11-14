#!/usr/bin/env python3
"""Check the opt-in audit overlay without treating synthetic locks as evidence."""
import copy
import json
from pathlib import Path
import tempfile
import unittest

from audit_lock import audit
from dependency_profiles import swift_candidates

ROOT = Path(__file__).resolve().parents[1]


class DependencyProfileChecks(unittest.TestCase):
    def test_overlay_only_changes_the_declared_json_candidate(self):
        old = swift_candidates(ROOT, "baseline")
        new = swift_candidates(ROOT, "json19-candidate")
        self.assertEqual(len(old), len(new))
        differences = [(a, b) for a, b in zip(old, new) if a != b]
        self.assertEqual(len(differences), 1)
        before, after = differences[0]
        self.assertEqual(before["repository"], "ThorFuchs/Swift-JSON")
        self.assertEqual(after["commit"], "f2a0d12da7028edfbcb0cb307f19a921a3a12d03")
        self.assertEqual(after["version"], "1.9.0")
        self.assertEqual(after["selection"], "exactVersion")
        for key in set(before) - {"commit", "version", "selection"}:
            self.assertEqual(before[key], after[key])

    def test_altered_baseline_source_cannot_authorize_the_overlay(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "Dependencies").mkdir()
            (root / "Documentation/Contracts").mkdir(parents=True)
            source = json.loads((ROOT / "Dependencies/candidates-v1.json").read_text())
            source["swift"][0]["url"] = "https://example.invalid/Swift-JSON.git"
            (root / "Dependencies/candidates-v1.json").write_text(json.dumps(source))
            (root / "Documentation/Contracts/json19-migration-candidate-v1.json").write_bytes(
                (ROOT / "Documentation/Contracts/json19-migration-candidate-v1.json").read_bytes()
            )
            with self.assertRaises(ValueError):
                swift_candidates(root, "json19-candidate")

    def test_candidate_lock_does_not_hide_other_pin_drift(self):
        original = json.loads((ROOT / "Package.resolved").read_text())
        candidate = copy.deepcopy(original)
        pin = next(p for p in candidate["pins"] if p["identity"] == "swift-json")
        pin["state"] = {"revision": "f2a0d12da7028edfbcb0cb307f19a921a3a12d03", "version": "1.9.0"}
        with tempfile.TemporaryDirectory() as temp:
            lock = Path(temp) / "Package.resolved"
            lock.write_text(json.dumps(candidate))
            self.assertEqual(audit(lock, "json19-candidate")["reviewRequired"], [])
            self.assertIn("swift-json", audit(lock, "baseline")["reviewRequired"])
            other = next(p for p in candidate["pins"] if p["identity"] == "swift-collections")
            other["state"]["revision"] = "0" * 40
            lock.write_text(json.dumps(candidate))
            self.assertIn("swift-collections", audit(lock, "json19-candidate")["reviewRequired"])

    def test_selected_profile_is_explicit_and_rejects_unrelated_drift(self):
        self.assertEqual(swift_candidates(ROOT, "json19-selected"), swift_candidates(ROOT, "json19-candidate"))
        original = json.loads((ROOT / "Package.resolved").read_text())
        self.assertEqual(audit(ROOT / "Package.resolved", "json19-selected")["reviewRequired"], [])
        with tempfile.TemporaryDirectory() as temp:
            lock = Path(temp) / "Package.resolved"
            pin = next(p for p in original["pins"] if p["identity"] == "swift-collections")
            pin["state"]["revision"] = "0" * 40
            lock.write_text(json.dumps(original))
            self.assertIn("swift-collections", audit(lock, "json19-selected")["reviewRequired"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
