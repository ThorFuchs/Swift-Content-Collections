#!/usr/bin/env python3
"""Local bounded execution observation; never promotes an exit to qualification."""
import argparse,hashlib,json,os,subprocess,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import ROOT,bounded_run
def identity():
 def git(*args):return subprocess.run(['git',*args],cwd=ROOT,capture_output=True,text=True,check=True).stdout.strip()
 paths=subprocess.run(['git','ls-files','--cached','--others','--exclude-standard','-z'],cwd=ROOT,capture_output=True,check=True).stdout.split(b'\0')
 return {'revision':git('rev-parse','HEAD'),'branch':git('branch','--show-current'),'status':git('status','--porcelain'),
         'trackedFileSHA256':{os.fsdecode(p):hashlib.sha256((ROOT/os.fsdecode(p)).read_bytes()).hexdigest() for p in paths if p and (ROOT/os.fsdecode(p)).is_file()},
         'lockSHA256':hashlib.sha256((ROOT/'Package.resolved').read_bytes()).hexdigest()}
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--output',type=Path,required=True);ap.add_argument('argv',nargs=argparse.REMAINDER);a=ap.parse_args()
 argv=a.argv[1:] if a.argv[:1]==['--'] else a.argv
 if not argv or a.output.exists() or not a.output.is_absolute():raise ValueError('fresh absolute output and argv required')
 a.output.mkdir(parents=True,mode=0o700)
 before=identity();(a.output/'source-before.json').write_text(json.dumps(before,indent=2)+'\n')
 result=bounded_run(argv,ROOT,a.output)
 result.update(argv=argv,cwd=str(ROOT),sourceBefore='source-before.json',sourceAfter='source-after.json',qualification=False,
   environment={k:os.environ.get(k) for k in ['DEVELOPER_DIR','SDKROOT','SWIFTCI_USE_LOCAL_DEPS']})
 (a.output/'source-after.json').write_text(json.dumps(identity(),indent=2)+'\n')
 (a.output/'observation.json').write_text(json.dumps(result,indent=2)+'\n')
 print(json.dumps(result,indent=2));return 0 if result['exitCode']==0 and result['captureFailure'] is None else 1
if __name__=='__main__':sys.exit(main())
