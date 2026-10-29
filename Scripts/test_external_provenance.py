#!/usr/bin/env python3
"""Meaningful admission/identity refusals; no simulated build or runtime pass."""
import json,sys,tempfile,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from external_provenance import seed_lock,review_lock,pins,public_run_guard,MINIMUM_FREE_BYTES
ROOT=Path(__file__).resolve().parents[1]
class ExternalProvenanceChecks(unittest.TestCase):
 def test_F04_EVIDENCE_001_actual_root_lock_is_the_explicit_seed(self):
  with tempfile.TemporaryDirectory() as tmp:
   p=Path(tmp);stage=p/'stage';stage.mkdir();out=p/'evidence';out.mkdir()
   seed_lock(ROOT,stage,out)
   self.assertEqual((ROOT/'Package.resolved').read_bytes(),(stage/'Package.resolved').read_bytes())
   self.assertTrue(review_lock(ROOT,stage,out)['allPinStatesAndLocationsMatch'])
 def test_F04_EVIDENCE_002_version_revision_and_location_drift_each_fail(self):
  for field in ['version','revision','location']:
   with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp);stage=p/'stage';stage.mkdir();seed_lock(ROOT,stage,p)
    lock=stage/'Package.resolved';data=json.loads(lock.read_text());row=data['pins'][0]
    if field=='location':row[field]+='/unexpected'
    else:row['state'][field]='0.0.0' if field=='version' else '0'*40
    lock.write_text(json.dumps(data))
    self.assertFalse(review_lock(ROOT,stage,p)['allPinStatesAndLocationsMatch'])
 def test_F04_EVIDENCE_003_empty_or_duplicate_pin_inventory_is_not_success(self):
  with tempfile.TemporaryDirectory() as tmp:
   p=Path(tmp)/'lock.json';p.write_text('{"pins":[]}')
   with self.assertRaises(ValueError):pins(p)
   d=json.loads((ROOT/'Package.resolved').read_text());d['pins'].append(d['pins'][0]);p.write_text(json.dumps(d))
   with self.assertRaises(ValueError):pins(p)
 def test_F04_EVIDENCE_004_actual_process_slot_refuses_overlap_and_releases(self):
  with tempfile.TemporaryDirectory() as tmp:
   p=Path(tmp);a=p/'first';b=p/'second';a.mkdir();b.mkdir()
   with public_run_guard(ROOT,a,minimum_free_bytes=0):
    with self.assertRaises(ValueError):
     with public_run_guard(ROOT,b,minimum_free_bytes=0):self.fail('overlap admitted')
   with public_run_guard(ROOT,b,minimum_free_bytes=0):pass
 def test_F04_EVIDENCE_005_real_free_space_refusal_precedes_build(self):
  with tempfile.TemporaryDirectory() as tmp:
   p=Path(tmp)
   with self.assertRaises(ValueError):
    with public_run_guard(ROOT,p,minimum_free_bytes=2**63-1):self.fail('impossible disk request admitted')
   d=json.loads((p/'staging-admission.json').read_text());self.assertFalse(d['admitted']);self.assertGreater(d['observedFreeBytes'],0)
 def test_F04_EVIDENCE_006_missing_actual_resolver_output_cannot_match(self):
  with tempfile.TemporaryDirectory() as tmp:
   p=Path(tmp);stage=p/'stage';stage.mkdir()
   self.assertFalse(review_lock(ROOT,stage,p)['allPinStatesAndLocationsMatch'])
if __name__=='__main__':unittest.main(verbosity=2)
