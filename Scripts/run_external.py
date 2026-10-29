#!/usr/bin/env python3
"""Stage an independent public consumer outside the clean root checkout."""
from pathlib import Path
import argparse,os,shutil,subprocess,sys,json,tempfile,re
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import bounded_run,ROOT
from retain_public import retain_public
from external_provenance import public_run_guard,seed_lock,review_lock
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
 with public_run_guard(ROOT,a.output), tempfile.TemporaryDirectory(prefix='scc-public-consumer-') as tmp:
  staged=Path(tmp)/name;shutil.copytree(ROOT/'Examples'/name,staged,ignore=shutil.ignore_patterns('.build','.swiftpm','Package.resolved'))
  seed_lock(ROOT,staged,a.output)
  old=os.environ.get('SCC_ROOT_CHECKOUT');old_adapter=os.environ.get('SCC_ADAPTER_CHECKOUT');os.environ['SCC_ROOT_CHECKOUT']=str(ROOT);os.environ['SCC_ADAPTER_CHECKOUT']=str(ROOT/'Integrations/Swift-Content-Collections-Liquid')
  try:
   result=bounded_run(['swift','run','--force-resolved-versions','-v',name],staged,a.output)
   result['pinReview']=review_lock(ROOT,staged,a.output)
   if not result['pinReview']['allPinStatesAndLocationsMatch']:result['exitCode']=1
   if a.consumer=='schema' and result['exitCode']==0 and result['captureFailure'] is None:
    reached=['EXT_SCHEMA_00'+str(i) for i in range(1,6)]
    result['requiredAssertions']=reached
    result['assertionsReached']=all(x in (a.output/'stdout.log').read_text() for x in reached)
    expected=json.loads((staged/'negative-expectations.json').read_text());negative=[]
    for probeName,spec in expected.items():
     probe=staged/'Sources/PublicSchemaConsumer/Probe.swift'
     probe.write_bytes((staged/'Negative'/(probeName+'.swift')).read_bytes())
     out=a.output/('negative-'+probeName);out.mkdir();r=bounded_run(['swift','build','--force-resolved-versions'],staged,out)
     diagnostic=(out/'stdout.log').read_text()+(out/'stderr.log').read_text()
     errors=sorted(set(line for line in diagnostic.splitlines() if re.search(r'Probe.swift:\d+:\d+: error:',line)))
     valid=r['exitCode']!=0 and not r['captureFailure'] and len(errors)==1 and spec['reason'] in errors[0] and spec['member'] in errors[0]
     r.update(assertion='EXT_SCHEMA_NEG_'+probeName,reached=valid,diagnostics=errors)
     (out/'observation.json').write_text(json.dumps(r,indent=2)+'\n');negative.append(r);probe.unlink()
    out=a.output/'positive-after-negatives';out.mkdir();control=bounded_run(['swift','build','--force-resolved-versions'],staged,out)
    (out/'observation.json').write_text(json.dumps(control,indent=2)+'\n')
    result['negativeProbes']=negative;result['positiveControl']=control
    result['negativeAssertionsReached']=all(n['reached'] for n in negative) and len(negative)==4 and control['exitCode']==0 and not control['captureFailure']
    if not result['assertionsReached'] or not result['negativeAssertionsReached']:result['exitCode']=1
   if a.consumer=='core' and result['exitCode']==0 and result['captureFailure'] is None:
    reached=['EXT_CORE_00'+str(i) for i in range(1,9)]
    positive=(a.output/'stdout.log').read_text()
    result['requiredAssertions']=reached
    result['assertionsReached']=all(x in positive for x in reached)
    negatives=[]
    expectations=json.loads((staged/'negative-expectations.json').read_text())
    for source in sorted((staged/'Negative').glob('*.swift')):
     probe=staged/'Sources'/name/'Probe.swift'
     probe.write_bytes(source.read_bytes())
     capture=a.output/('negative-'+source.stem);capture.mkdir(mode=0o700)
     observation=bounded_run(['swift','build','--force-resolved-versions'],staged,capture)
     diagnostic=(capture/'stdout.log').read_text()+(capture/'stderr.log').read_text()
     spec=expectations[source.stem]
     # Require the actual Probe source diagnostic, exact intended member and
     # reason. An SDK/import/unrelated compiler failure cannot satisfy a probe.
     errors=[line for line in diagnostic.splitlines() if re.search(r'Probe.swift:\d+:\d+: error:',line)]
     intended=[line for line in errors if spec['reason'] in line and spec['member'] in line and
               (spec['reason']=='cannot assign' or spec['reason']=='inaccessible' or spec['type'] in line)]
     expected=observation['exitCode']!=0 and observation['captureFailure'] is None and bool(intended) and len(intended)==len(errors)
     observation.update(assertion='EXT_NEG_'+source.stem,expectedCompileRejectionReached=expected,expectation=spec,intendedDiagnostics=intended)
     (capture/'observation.json').write_text(json.dumps(observation,indent=2)+'\n')
     negatives.append(observation)
     probe.unlink()
    result['negativeProbes']=negatives
    control=a.output/'positive-after-negatives';control.mkdir(mode=0o700)
    control_result=bounded_run(['swift','build','--force-resolved-versions'],staged,control)
    (control/'observation.json').write_text(json.dumps(control_result,indent=2)+'\n')
    result['positiveControl']=control_result
    result['negativeAssertionsReached']=len(negatives)==len(expectations) and all(x['expectedCompileRejectionReached'] for x in negatives) and control_result['exitCode']==0 and control_result['captureFailure'] is None
    if not result['assertionsReached'] or not result['negativeAssertionsReached']:result['exitCode']=1
   if result['exitCode']==0 and result['captureFailure'] is None:
    result['retention']=retain_public(staged,a.output,name)
   else:result['retention']={'passed':False,'failure':'positiveOrControlFailed'}
  finally:
   if old is None:os.environ.pop('SCC_ROOT_CHECKOUT',None)
   else:os.environ['SCC_ROOT_CHECKOUT']=old
   if old_adapter is None:os.environ.pop('SCC_ADAPTER_CHECKOUT',None)
   else:os.environ['SCC_ADAPTER_CHECKOUT']=old_adapter
  lock=staged/'Package.resolved'
  if lock.exists():shutil.copy2(lock,a.output/'Package.resolved')
  result.update({'format':'scc-external-observation-v1','consumer':name,'rootRevision':rev.stdout.strip(),'qualification':False,'scope':'actual public consumer; Core signature compilation, marked runtime assertions, exact negative probes and positive control remain separately reviewable'})
  (a.output/'observation.json').write_text(json.dumps(result,indent=2)+'\n')
  return 0 if result['exitCode']==0 and result['captureFailure'] is None and result['retention']['passed'] else 1
if __name__=='__main__':
 try:sys.exit(main())
 except (OSError,ValueError,subprocess.TimeoutExpired) as e:print(str(e),file=sys.stderr);sys.exit(1)
