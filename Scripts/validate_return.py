#!/usr/bin/env python3
"""Closed return-shape/inventory checks; asserted runtime provenance is not authenticated."""
from pathlib import Path,PurePosixPath
import json,hashlib,re,argparse,sys
MAX_TOTAL=1073741824;MAX_FILES=4096;MAX_ARTIFACT=67108864;MAX_RECORD=8388608
STATUSES={'passed','failed','blocked','notRun','notApplicable'}
LANES={'MAC_ARM64','LINUX_X64','LINUX_ARM64','IOS_DEVICE','IOS_SIM','WASI_CORE','MAC_INTEL_DISCOVERY','LIQUID_SEPARATE','VAPOR_SEPARATE'}
ROLES={'root','externalCore','externalReader','externalLiquid','externalVapor','separateBenchmarkPackage','nativeBuild','fixtureStore'}
NATIVE_CHECKS={'debug-build','optimized-build','native-media','native-faults','CLI-contracts','atlas','benchmarks'}
def need(ok,message):
 if not ok:raise ValueError(message)
def keys(obj,required):need(type(obj) is dict and set(obj)==set(required),'closed object shape differs')
def string(v,maximum,minimum=0):need(type(v) is str and minimum<=len(v)<=maximum,'invalid bounded string')
def identity(v,size,nullable=True):need(v is None and nullable or type(v) is str and re.fullmatch('[0-9a-f]{'+str(size)+'}',v) is not None,'invalid identity')
def relative(root,value):
 string(value,4096,1);need(len(value.encode())<=4096,'path byte bound')
 need(re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._/-]*',value) is not None,'path alphabet')
 need(all(x not in ['','.','..'] for x in value.split('/')),'unsafe path segment')
 p=root
 for part in value.split('/'):
  p=p/part;need(not p.is_symlink(),'symlink in artifact path')
 need(root.resolve() in p.resolve().parents,'artifact escape')
 return p
def read_json(path,max_bytes):
 need(path.is_file() and path.stat().st_size<=max_bytes,'JSON missing/oversize')
 def pairs(items):
  result={}
  for k,v in items:need(k not in result,'duplicate JSON member');result[k]=v
  return result
 return json.loads(path.read_text(),object_pairs_hook=pairs,parse_constant=lambda x:(_ for _ in ()).throw(ValueError('nonfinite JSON constant')))
def artifact(root,row):
 keys(row,['path','bytes','sha256']);p=relative(root,row['path'])
 need(type(row['bytes']) is int and 0<=row['bytes']<=MAX_ARTIFACT,'artifact byte bound')
 identity(row['sha256'],64,False)
 need(p.is_file() and p.stat().st_size==row['bytes'],'artifact size mismatch')
 need(hashlib.sha256(p.read_bytes()).hexdigest()==row['sha256'],'artifact digest mismatch')
 return row['path']
def record(root,path,inventory):
 d=read_json(relative(root,path),MAX_RECORD)
 keys(d,['format','checkID','lane','status','codeRevision','resolvedLockDigest','nativeInventoryDigest','fixtureInventoryDigest','buildTupleDigest','command','exitCode','artifacts','expectedScope','observedScope','blocker'])
 need(d['format']=='swift-content-check-record-v1','not an S15 check record')
 string(d['checkID'],128,1);need(d['lane'] in LANES and d['status'] in STATUSES,'invalid lane/status')
 identity(d['codeRevision'],40)
 for k in ['resolvedLockDigest','nativeInventoryDigest','fixtureInventoryDigest','buildTupleDigest']:identity(d[k],64)
 keys(d['command'],['argv','workingDirectoryRole']);av=d['command']['argv']
 need(type(av) is list and 1<=len(av)<=128,'argv count')
 for v in av:string(v,8192)
 need(sum(len(v.encode()) for v in av)<=65536,'argv UTF8 bound')
 need(d['command']['workingDirectoryRole'] in ROLES,'unknown directory role')
 need(d['exitCode'] is None or type(d['exitCode']) is int and 0<=d['exitCode']<=255,'exit code bound')
 string(d['expectedScope'],8192,1)
 for k in ['observedScope','blocker']:
  if d[k] is not None:string(d[k],8192)
 need(type(d['artifacts']) is list and len(d['artifacts'])<=256,'artifact count')
 seen=set();total=0
 for a in d['artifacts']:
  p=artifact(root,a);need(p in inventory and p not in seen,'record artifact absent/duplicate');seen.add(p);total+=a['bytes']
 need(total<=134217728,'per-check artifact sum')
 if d['status']=='passed':
  need(d['exitCode']==0 and d['artifacts'] and d['observedScope'] and d['blocker'] is None,'passed without result/evidence')
  for k in ['codeRevision','resolvedLockDigest','fixtureInventoryDigest','buildTupleDigest']:need(d[k] is not None,'passed missing identity')
  if d['checkID'] in NATIVE_CHECKS:need(d['nativeInventoryDigest'] is not None,'native passed missing inventory')
 elif d['status'] in ['blocked','notRun','notApplicable']:need(bool(d['blocker']),'unexecuted/excluded check missing reason')
 elif d['status']=='failed':need(d['observedScope'] is not None,'failed missing observation')
 return d
def validate(root):
 need(root.is_dir() and not root.is_symlink(),'return root must be a real directory')
 root=root.resolve();need(not (root/'return-manifest.json').is_symlink(),'symlink return manifest');d=read_json(root/'return-manifest.json',MAX_RECORD)
 keys(d,['format','codeRevision','scope','summary','artifacts','checks','taskUpdates','obligationUpdates','blockers','nextTasks'])
 need(d['format']=='scc-codex-return-v1','invalid return format');identity(d['codeRevision'],40)
 string(d['scope'],8192,1);string(d['summary'],8192,1)
 need(type(d['artifacts']) is list and len(d['artifacts'])<MAX_FILES,'return artifact count')
 inventory=set();total=(root/'return-manifest.json').stat().st_size
 for row in d['artifacts']:
  p=artifact(root,row);need(p!='return-manifest.json' and p not in inventory,'duplicate/self inventory');inventory.add(p);total+=row['bytes']
 need(total<=MAX_TOTAL,'return total bound')
 actual=set()
 for p in root.rglob('*'):
  need(not p.is_symlink(),'return contains symlink')
  if p.is_file():actual.add(p.relative_to(root).as_posix())
  else:need(p.is_dir(),'special file in return')
 need(actual==inventory|{'return-manifest.json'},'return inventory incomplete')
 need(type(d['checks']) is list and len(d['checks'])<=4096 and len(set(d['checks']))==len(d['checks']),'check list')
 records=[]
 for p in d['checks']:need(p in inventory,'check missing from inventory');records.append(record(root,p,inventory))
 need(len({r['checkID'] for r in records})==len(records),'duplicate check ID')
 by={r['checkID']:r for r in records}
 for family,idkey in [('taskUpdates','id'),('obligationUpdates','key')]:
  need(type(d[family]) is list and len(d[family])<=4096,'update list bound');seen=set()
  for row in d[family]:
   keys(row,[idkey,'state','checks','assertions','reason']);string(row[idkey],256,1);need(row[idkey] not in seen,'duplicate update');seen.add(row[idkey])
   need(row['state'] in ['notStarted','inProgress','completed','blocked','notRun'],'update state')
   need(type(row['checks']) is list and len(row['checks'])<=4096 and set(row['checks'])<=set(by),'unresolved check update')
   need(type(row['assertions']) is list and len(row['assertions'])<=4096,'assertion list')
   for v in row['assertions']:string(v,512,1)
   string(row['reason'],8192)
   if row['state']=='completed':need(row['checks'] and row['assertions'] and all(by[x]['status']=='passed' for x in row['checks']),'completion lacks passed checks/assertions')
   if row['state'] in ['blocked','notRun']:need(row['reason'],'blocked update lacks reason')
 for key in ['blockers','nextTasks']:
  need(type(d[key]) is list and len(d[key])<=4096,'bounded list')
  for v in d[key]:string(v,8192,1)
 if any(r['status']=='passed' for r in records):need(d['codeRevision'] is not None,'passed return lacks code identity')
 for r in records:
  if r['status']=='passed':need(r['codeRevision']==d['codeRevision'],'record/return revision mismatch')
 return {'scope':'return closed-shape, inventory and prerequisite checks only','files':len(actual),'bytes':total,'records':len(records),'runtimeProvenanceAuthenticated':False,'semanticAcceptanceReviewed':False}
if __name__=='__main__':
 ap=argparse.ArgumentParser();ap.add_argument('directory',type=Path);a=ap.parse_args()
 try:print(json.dumps(validate(a.directory),indent=2))
 except (ValueError,OSError,KeyError,TypeError) as e:print('Return rejected: '+str(e),file=sys.stderr);sys.exit(1)
