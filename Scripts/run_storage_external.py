#!/usr/bin/env python3
"""Independent staged import/link and authority-refusal checks, no public codec."""
from pathlib import Path
import sys,argparse,subprocess,tempfile,shutil,os,json,re
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import ROOT,bounded_run
from retain_public import retain_public
from external_provenance import public_run_guard,seed_lock,review_lock

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
 assert a.output.is_absolute() and not a.output.exists() and ROOT not in a.output.parents
 revision=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT).decode().strip()
 assert not subprocess.check_output(['git','status','--porcelain'],cwd=ROOT).strip(),'clean committed source required'
 a.output.mkdir(mode=0o700)
 old=os.environ.get('SCC_ROOT_CHECKOUT');os.environ['SCC_ROOT_CHECKOUT']=str(ROOT)
 try:
  with public_run_guard(ROOT,a.output), tempfile.TemporaryDirectory(prefix='scc-storage-public-') as tmp:
   staged=Path(tmp)/'PublicStorageCodecConsumer';shutil.copytree(ROOT/'Examples/PublicStorageCodecConsumer',staged,ignore=shutil.ignore_patterns('.build','.swiftpm','Package.resolved'))
   seed_lock(ROOT,staged,a.output)
   result=bounded_run(['swift','run','--force-resolved-versions','-v','PublicStorageCodecConsumer'],staged,a.output)
   result['pinReview']=review_lock(ROOT,staged,a.output)
   if not result['pinReview']['allPinStatesAndLocationsMatch']:result['exitCode']=1
   output=(a.output/'stdout.log').read_text();result['positiveMarkers']=['EXT_STORAGE_001','EXT_STORAGE_002']
   result['positiveReached']=all(x in output for x in result['positiveMarkers'])
   expectations=json.loads((staged/'negative-expectations.json').read_text());negatives=[]
   if result['exitCode']==0 and result['captureFailure'] is None and result['positiveReached']:
    for name,expect in expectations.items():
     probe=staged/'Sources/PublicStorageCodecConsumer/Probe.swift';probe.write_bytes((staged/'Negative'/(name+'.swift')).read_bytes())
     out=a.output/('negative-'+name);out.mkdir();record=bounded_run(['swift','build','--force-resolved-versions'],staged,out)
     logs=(out/'stdout.log').read_text()+(out/'stderr.log').read_text()
     errors=[line for line in logs.splitlines() if re.search(r'Probe.swift:\d+:\d+: error:',line)]
     # Public lookup hides package names entirely on this Swift toolchain.
     # Private actual-root tests/source establish the same names do exist;
     # require the exact module+name refusal and an independent positive build.
     exact=f"module '{expect['module']}' has no member named '{expect['member']}'"
     unique=sorted(set(errors)) # SwiftBuild may echo one diagnostic on both streams.
     reached=record['exitCode']!=0 and record['captureFailure'] is None and len(unique)==1 and exact in unique[0]
     record.update(assertion='EXT_STORAGE_NEG_'+name,expected=expect,diagnostics=errors,uniqueDiagnostics=unique,reached=reached)
     (out/'observation.json').write_text(json.dumps(record,indent=2)+'\n');negatives.append(record);probe.unlink()
    out=a.output/'positive-after-negatives';out.mkdir();control=bounded_run(['swift','build','--force-resolved-versions'],staged,out)
    (out/'observation.json').write_text(json.dumps(control,indent=2)+'\n');result['positiveControl']=control
   else:result['positiveControl']=None
   if (staged/'Package.resolved').exists():shutil.copy2(staged/'Package.resolved',a.output/'Package.resolved')
   result.update(rootRevision=revision,negativeProbes=negatives,negativeReached=len(negatives)==len(expectations) and all(x['reached'] for x in negatives),qualification=False,scope='Public native request data/import/link and package gateway refusal only; no public codec/readback/completed exposure service')
   success=result['exitCode']==0 and result['captureFailure'] is None and result['positiveReached'] and result['negativeReached'] and result['positiveControl']['exitCode']==0 and result['positiveControl']['captureFailure'] is None
   result['retention']=retain_public(staged,a.output,'PublicStorageCodecConsumer') if success else {'passed':False,'failure':'positiveOrControlFailed'}
   success=success and result['retention']['passed']
   (a.output/'observation.json').write_text(json.dumps(result,indent=2)+'\n');return 0 if success else 1
 finally:
  if old is None:os.environ.pop('SCC_ROOT_CHECKOUT',None)
  else:os.environ['SCC_ROOT_CHECKOUT']=old
if __name__=='__main__':sys.exit(main())
