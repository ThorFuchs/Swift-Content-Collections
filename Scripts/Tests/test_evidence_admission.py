import unittest,tempfile,json,sys,hashlib
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from validate_return import validate,relative,record
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'Qualification'))
from run_check import bounded_run
class EvidenceAdmissionTests(unittest.TestCase):
 def make(self,p):
  (p/'log.txt').write_text('actual captured example\n')
  row={'path':'log.txt','bytes':(p/'log.txt').stat().st_size,'sha256':hashlib.sha256((p/'log.txt').read_bytes()).hexdigest()}
  d={'format':'scc-codex-return-v1','codeRevision':None,'scope':'test example','summary':'not a runtime result','artifacts':[row],'checks':[],'taskUpdates':[],'obligationUpdates':[],'blockers':['not executed'],'nextTasks':['T00']}
  (p/'return-manifest.json').write_text(json.dumps(d));return d
 def test_complete_inventory_is_admitted_without_runtime_promotion(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);self.make(p);r=validate(p);self.assertEqual(r['files'],2);self.assertFalse(r['runtimeProvenanceAuthenticated'])
 def test_escape_and_ambiguous_segments_are_rejected(self):
  with tempfile.TemporaryDirectory() as t:
   for v in ['../x','a//b','a/./b','a/../b','a\\b','/absolute','a/']:
    with self.subTest(path=v),self.assertRaises(ValueError):relative(Path(t),v)
 def test_symlink_artifact_is_rejected(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);self.make(p);(p/'alias').symlink_to(p/'log.txt')
   with self.assertRaises(ValueError):validate(p)
 def test_tampered_artifact_is_rejected(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);self.make(p);(p/'log.txt').write_text('tampered')
   with self.assertRaises(ValueError):validate(p)
 def test_uninventoried_file_is_rejected(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);self.make(p);(p/'extra').write_text('missing inventory')
   with self.assertRaises(ValueError):validate(p)
 def test_completed_task_without_assertions_is_rejected(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);d=self.make(p);d['taskUpdates']=[{'id':'T00','state':'completed','checks':[],'assertions':[],'reason':''}];(p/'return-manifest.json').write_text(json.dumps(d))
   with self.assertRaises(ValueError):validate(p)
 def test_passed_record_without_identities_is_rejected(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);d=self.make(p)
   rec={'format':'swift-content-check-record-v1','checkID':'core-build','lane':'LINUX_X64','status':'passed','codeRevision':None,'resolvedLockDigest':None,'nativeInventoryDigest':None,'fixtureInventoryDigest':None,'buildTupleDigest':None,'command':{'argv':['swift','build'],'workingDirectoryRole':'root'},'exitCode':0,'artifacts':d['artifacts'],'expectedScope':'Core','observedScope':'claimed','blocker':None}
   (p/'check.json').write_text(json.dumps(rec))
   with self.assertRaises(ValueError):record(p,'check.json',{'log.txt','check.json'})
 def test_duplicate_json_member_is_rejected(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);self.make(p);(p/'return-manifest.json').write_text('{"format":"a","format":"b"}')
   with self.assertRaises(ValueError):validate(p)
 def test_capture_log_overflow_fails_instead_of_qualifying_truncation(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);r=bounded_run([sys.executable,'-c','import os; os.write(1,b"x"*20000)'],p,p,timeout=5,limit=1024)
   self.assertEqual(r['captureFailure'],'logLimitExceeded')
 def test_capture_deadline_is_a_failure(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t);r=bounded_run([sys.executable,'-c','import time; time.sleep(5)'],p,p,timeout=0.05)
   self.assertEqual(r['captureFailure'],'deadlineExceeded')
if __name__=='__main__':unittest.main()
