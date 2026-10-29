"""Explicit selected-lock and finite staging admission for public consumers."""
from contextlib import contextmanager
from pathlib import Path
import fcntl,hashlib,json,os,shutil,tempfile

MINIMUM_FREE_BYTES=2*1024*1024*1024

def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def pins(path):
 data=json.loads(path.read_text());rows=data['pins']
 if not rows or len(rows)>64:raise ValueError('nonempty bounded resolver pin inventory required')
 result={}
 for row in rows:
  name=row['identity']
  if name in result:raise ValueError('duplicate resolver identity')
  result[name]={'state':row['state'],'location':row['location']}
 return result

@contextmanager
def public_run_guard(root,output,*,minimum_free_bytes=MINIMUM_FREE_BYTES):
 # One process-owned advisory slot for this user's SCC public build/retention
 # lane. No waiting worker or concurrent retention tree is spawned on conflict.
 lock=Path(tempfile.gettempdir())/('scc-public-qualification-v1-'+str(os.getuid())+'.lock')
 with lock.open('a+b') as handle:
  try:fcntl.flock(handle,fcntl.LOCK_EX|fcntl.LOCK_NB)
  except BlockingIOError:raise ValueError('public qualification lane occupied; run captures/retention sequentially')
  try:
   free=shutil.disk_usage(tempfile.gettempdir()).free
   if not isinstance(minimum_free_bytes,int) or not 0<=minimum_free_bytes<=2**63-1:raise ValueError('invalid disk admission threshold')
   admitted=free>=minimum_free_bytes
   (output/'staging-admission.json').write_text(json.dumps({'scope':'Process-owned sequential local staging lane and observed free-space admission; not a hard disk quota','rootCheckout':str(root),'minimumFreeBytes':minimum_free_bytes,'observedFreeBytes':free,'admitted':admitted,'lockPath':str(lock)},indent=2)+'\n')
   if not admitted:raise ValueError('insufficient observed free space for bounded public staging')
   yield
  finally:fcntl.flock(handle,fcntl.LOCK_UN)

def seed_lock(root,staged,output):
 source=root/'Package.resolved';target=staged/'Package.resolved'
 expected=pins(source);shutil.copy2(source,target)
 if sha(source)!=sha(target):raise ValueError('actual root lock seed byte mismatch')
 (output/'lock-seed.json').write_text(json.dumps({'scope':'Actual committed root lock copied as explicit resolver input, never a sibling source override or hidden mirror','rootLockSHA256':sha(source),'seedSHA256':sha(target),'rootPinStates':expected},indent=2)+'\n')

def review_lock(root,staged,output):
 actual=staged/'Package.resolved';expected=pins(root/'Package.resolved')
 observed=pins(actual) if actual.is_file() else None
 result={'allPinStatesAndLocationsMatch':observed==expected,'rootLockSHA256':sha(root/'Package.resolved'),'actualLockSHA256':sha(actual) if actual.exists() else None,'expectedPinStates':expected,'actualPinStates':observed,'scope':'Actual resolver output; envelope hash and selected pin identities recorded separately'}
 (output/'resolved-pin-review.json').write_text(json.dumps(result,indent=2)+'\n')
 if actual.exists():shutil.copy2(actual,output/'Package.resolved')
 return result
