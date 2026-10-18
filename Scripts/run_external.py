#!/usr/bin/env python3
"""Stage an independent public consumer outside the clean root checkout."""
from pathlib import Path
import argparse,os,shutil,subprocess,sys,json,tempfile,re
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import bounded_run,ROOT
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--consumer',choices=['core','reader','schema','full','liquid','vapor'],required=True);ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
 if not a.output.is_absolute() or a.output.exists():raise ValueError('fresh absolute output required')
 if ROOT in a.output.resolve().parents:raise ValueError('external consumer output must be outside root checkout')
 if shutil.which('swift') is None:print('blocked: Swift toolchain unavailable',file=sys.stderr);return 3
 rev=subprocess.run(['git','rev-parse','HEAD'],cwd=ROOT,capture_output=True,text=True,timeout=10)
 status=subprocess.run(['git','status','--porcelain'],cwd=ROOT,capture_output=True,text=True,timeout=10)
 if rev.returncode or status.returncode or status.stdout:print('blocked: clean committed root checkout required',file=sys.stderr);return 3
 name={'core':'PublicCoreConsumer','reader':'PublicReaderConsumer','schema':'PublicSchemaConsumer','full':'PublicFullLinkConsumer','liquid':'PublicLiquidConsumer','vapor':'PublicVaporConsumer'}[a.consumer]
 a.output.mkdir(parents=True,mode=0o700)
 with tempfile.TemporaryDirectory(prefix='scc-public-consumer-') as tmp:
  staged=Path(tmp)/name;shutil.copytree(ROOT/'Examples'/name,staged,ignore=shutil.ignore_patterns('.build','.swiftpm','Package.resolved'))
  old=os.environ.get('SCC_ROOT_CHECKOUT');old_adapter=os.environ.get('SCC_ADAPTER_CHECKOUT');os.environ['SCC_ROOT_CHECKOUT']=str(ROOT);os.environ['SCC_ADAPTER_CHECKOUT']=str(ROOT/'Integrations/Swift-Content-Collections-Liquid')
  try:
   result=bounded_run(['swift','run',name],staged,a.output)
   if a.consumer=='core' and result['exitCode']==0 and result['captureFailure'] is None:
    reached=['EXT_CORE_00'+str(i) for i in range(1,6)]
    positive=(a.output/'stdout.log').read_text()
    result['requiredAssertions']=reached
    result['assertionsReached']=all(x in positive for x in reached)
    negatives=[]
    for source in sorted((staged/'Negative').glob('*.swift')):
     probe=staged/'Sources'/name/'Probe.swift'
     probe.write_bytes(source.read_bytes())
     capture=a.output/('negative-'+source.stem);capture.mkdir(mode=0o700)
     observation=bounded_run(['swift','build'],staged,capture)
     diagnostic=(capture/'stdout.log').read_text()+(capture/'stderr.log').read_text()
     expected=observation['exitCode']!=0 and observation['captureFailure'] is None and bool(re.search(r"inaccessible|has no member 'settle'|cannot assign",diagnostic))
     observation.update(assertion='EXT_NEG_'+source.stem,expectedCompileRejectionReached=expected)
     (capture/'observation.json').write_text(json.dumps(observation,indent=2)+'\n')
     negatives.append(observation)
     probe.unlink()
    result['negativeProbes']=negatives
    result['negativeAssertionsReached']=len(negatives)==10 and all(x['expectedCompileRejectionReached'] for x in negatives)
    if not result['assertionsReached'] or not result['negativeAssertionsReached']:result['exitCode']=1
  finally:
   if old is None:os.environ.pop('SCC_ROOT_CHECKOUT',None)
   else:os.environ['SCC_ROOT_CHECKOUT']=old
   if old_adapter is None:os.environ.pop('SCC_ADAPTER_CHECKOUT',None)
   else:os.environ['SCC_ADAPTER_CHECKOUT']=old_adapter
  lock=staged/'Package.resolved'
  if lock.exists():shutil.copy2(lock,a.output/'Package.resolved')
  result.update({'format':'scc-external-observation-v1','consumer':name,'rootRevision':rev.stdout.strip(),'qualification':False,'scope':'actual public consumer and, for Core, ten rejected access-control probes; semantic/provenance review remains'})
  (a.output/'observation.json').write_text(json.dumps(result,indent=2)+'\n')
  return 0 if result['exitCode']==0 and result['captureFailure'] is None else 1
if __name__=='__main__':
 try:sys.exit(main())
 except (OSError,ValueError,subprocess.TimeoutExpired) as e:print(str(e),file=sys.stderr);sys.exit(1)
