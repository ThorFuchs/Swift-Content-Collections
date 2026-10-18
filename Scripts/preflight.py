#!/usr/bin/env python3
"""Read-only host discovery; availability is not conformance."""
import json,platform,shutil,subprocess,os
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def capture(argv):
 try:
  p=subprocess.run(argv,cwd=ROOT,capture_output=True,text=True,timeout=20)
  return {'argv':argv,'exit':p.returncode,'stdout':p.stdout[:16384],'stderr':p.stderr[:16384]}
 except (OSError,subprocess.TimeoutExpired) as e:return {'argv':argv,'blocked':type(e).__name__}
def main():
 result={'format':'scc-host-observation-v1','scope':'availability/source observation only','host':platform.system(),'release':platform.release(),'architecture':platform.machine(),'python':platform.python_version(),'executables':{x:shutil.which(x) for x in ['swift','clang','git','xcrun','python3']},'SWIFTCI_USE_LOCAL_DEPS_is_set':'SWIFTCI_USE_LOCAL_DEPS' in os.environ,'observations':[]}
 for cmd in [['git','rev-parse','HEAD'],['git','status','--porcelain'],['swift','--version']]:result['observations'].append(capture(cmd))
 if platform.system()=='Darwin':
  for cmd in [['xcrun','--show-sdk-version'],['xcrun','--show-sdk-path']]:result['observations'].append(capture(cmd))
 print(json.dumps(result,indent=2))
if __name__=='__main__':main()
