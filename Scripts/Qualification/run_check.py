#!/usr/bin/env python3
"""Bounded command capture. Execution observation != S15 qualified check record."""
from pathlib import Path
import argparse,json,os,platform,selectors,signal,subprocess,time,shutil,sys,hashlib
ROOT=Path(__file__).resolve().parents[2]
LANES=['MAC_ARM64','LINUX_X64','LINUX_ARM64','IOS_DEVICE','IOS_SIM','WASI_CORE','MAC_INTEL_DISCOVERY','LIQUID_SEPARATE','VAPOR_SEPARATE']
NATIVE={'MAC_ARM64':('Darwin',{'arm64','aarch64'}),'LINUX_X64':('Linux',{'x86_64','amd64'}),'LINUX_ARM64':('Linux',{'aarch64','arm64'})}
def bounded_run(argv,cwd,out,timeout=600,limit=4*1024*1024):
 """POSIX capture; deadline/overflow fails and terminates the owned process group."""
 env=dict(os.environ);env.pop('SWIFTCI_USE_LOCAL_DEPS',None)
 started=time.monotonic();reason=None;total=0;exitcode=None
 with (out/'stdout.log').open('xb') as stdout,(out/'stderr.log').open('xb') as stderr:
  proc=subprocess.Popen(argv,cwd=cwd,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
  sel=selectors.DefaultSelector()
  for stream,sink in [(proc.stdout,stdout),(proc.stderr,stderr)]:
   os.set_blocking(stream.fileno(),False);sel.register(stream,selectors.EVENT_READ,sink)
  try:
   while sel.get_map():
    if time.monotonic()-started>timeout:reason='deadlineExceeded';break
    for key,_ in sel.select(timeout=min(0.1,max(0.001,timeout-(time.monotonic()-started)))):
     chunk=os.read(key.fileobj.fileno(),65536)
     if not chunk:sel.unregister(key.fileobj);key.fileobj.close();continue
     total+=len(chunk)
     if total>limit:reason='logLimitExceeded';break
     key.data.write(chunk)
    if reason:break
   if reason:
    try:os.killpg(proc.pid,signal.SIGTERM)
    except ProcessLookupError:pass
    try:proc.wait(timeout=2)
    except subprocess.TimeoutExpired:
     try:os.killpg(proc.pid,signal.SIGKILL)
     except ProcessLookupError:pass
   try:exitcode=proc.wait(timeout=2)
   except subprocess.TimeoutExpired:
    reason=reason or 'processDidNotExit'
    try:os.killpg(proc.pid,signal.SIGKILL)
    except ProcessLookupError:pass
    exitcode=proc.wait(timeout=2)
  finally:
   sel.close()
   for s in [proc.stdout,proc.stderr]:
    if not s.closed:s.close()
   if proc.poll() is None:
    try:os.killpg(proc.pid,signal.SIGKILL)
    except ProcessLookupError:pass
    proc.wait(timeout=2)
 return {'exitCode':exitcode,'captureFailure':reason,'seconds':time.monotonic()-started,'observedLogBytes':total}
def relevant_guards(check):
 g=json.loads((ROOT/'Documentation/Implementation/module-graph.json').read_text())['nodes']
 seeds={'core-build':['ContentCollectionsCore'],'budget-contracts':['ContentCollectionsCore'],'artifact-codecs':['ContentCollectionsStorage'],'native-media':['ContentCollectionsCompiler'],'native-faults':['ContentCollectionsSQLiteStore'],'CLI-contracts':['ContentCLI'],'atlas':['ContentCollections']}.get(check,list(g))
 if check=='resolve':return []
 seen=set()
 def visit(n):
  if n in seen:return
  seen.add(n)
  for e in g[n]:visit(e)
 for n in seeds:visit(n)
 roots=[ROOT/'Sources'/n for n in seen]
 # SwiftPM root test filters still compile other root test dependencies.
 if check in ['budget-contracts','artifact-codecs','native-media','native-faults','CLI-contracts','atlas']:roots.append(ROOT/'Tests')
 return sorted(str(p.relative_to(ROOT)) for d in roots for p in d.rglob('*') if p.suffix in ['.swift','.c','.cpp'] and 'SCC_SCAFFOLD' in p.read_text())
def execute(check,lane,output,argv=None,cwd=None):
 if not output.is_absolute() or output.exists():raise ValueError('fresh absolute output directory required')
 if output.resolve()==ROOT or ROOT in output.resolve().parents and not (ROOT/'Evidence/runs') in output.resolve().parents:raise ValueError('inside-repository output belongs under Evidence/runs/<fresh-run>')
 output.mkdir(parents=True,mode=0o700)
 commands=json.loads((ROOT/'Documentation/Implementation/checks-v1.json').read_text())['commands'];by={x['id']:x for x in commands}
 if argv is None:
  if check not in by:raise ValueError('unknown check')
  argv=by[check]['argv'];cwd=ROOT
 guards=relevant_guards(check);blockers=[]
 if lane in NATIVE:
  host,arches=NATIVE[lane]
  if platform.system()!=host or platform.machine().lower() not in arches:blockers.append('host does not match requested native lane')
 else:blockers.append('this native observation runner does not implement this cross-compilation/host lane; use exact lane task/SDK driver')
 if shutil.which('swift') is None:blockers.append('Swift toolchain unavailable')
 if guards:blockers.append('unfinished owner/test guards: '+','.join(guards))
 if any('<' in a for a in argv):blockers.append('unbound command-plan parameter; use dedicated driver')
 if check.startswith('external-') or check=='benchmarks':blockers.append('use staged external/benchmark driver and actual witnesses')
 result={'format':'scc-bootstrap-execution-v1','check':check,'lane':lane,'argv':argv,'status':'blocked' if blockers else 'notRun','blockers':blockers,'qualification':False,'codeRevision':None,'artifacts':[]}
 try:
  rev=subprocess.run(['git','rev-parse','HEAD'],cwd=ROOT,capture_output=True,text=True,timeout=10)
  if rev.returncode==0:result['codeRevision']=rev.stdout.strip()
 except (OSError,subprocess.TimeoutExpired):pass
 if not blockers:
  try:
   result.update(bounded_run(argv,cwd,output));result['status']='executedUnqualified' if result['exitCode']==0 and result['captureFailure'] is None else 'failed'
  except OSError as e:result['status']='failed';result['executionFailure']=type(e).__name__
 for p in sorted(output.iterdir()):
  if p.is_file():result['artifacts'].append({'path':p.name,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
 (output/'observation.json').write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps({'status':result['status'],'qualification':False,'observation':str(output/'observation.json'),'blockers':blockers},indent=2))
 return 3 if blockers else (0 if result['status']=='executedUnqualified' else 1)
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--check',required=True);ap.add_argument('--lane',choices=LANES,required=True);ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
 try:return execute(a.check,a.lane,a.output)
 except (OSError,ValueError) as e:print(str(e),file=sys.stderr);return 1
if __name__=='__main__':sys.exit(main())
