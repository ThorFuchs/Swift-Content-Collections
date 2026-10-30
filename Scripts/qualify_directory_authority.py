#!/usr/bin/env python3
"""Privileged module access control only, separate from public consumers/runtime."""
from pathlib import Path
import argparse,hashlib,json,subprocess,shlex,sys,re,os
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import ROOT,bounded_run

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--build-log',type=Path,required=True);ap.add_argument('--output',type=Path,required=True);ap.add_argument('--module',choices=['ContentCollectionsStorage','ContentCollectionsCore','ContentCollectionsSchema'],default='ContentCollectionsStorage');a=ap.parse_args()
 assert a.output.is_absolute() and not a.output.exists()
 assert not subprocess.check_output(['git','status','--porcelain'],cwd=ROOT).strip()
 a.output.mkdir(mode=0o700)
 lines=[l for l in a.build_log.read_text().splitlines() if 'builtin-SwiftDriver -- ' in l and '-module-name '+a.module+' ' in l];assert lines
 owning=shlex.split(lines[-1].split(' -- ',1)[1]);flag=lambda n:owning[owning.index(n)+1]
 products=Path(flag('-I'));module=products/(a.module+'.swiftmodule')/'arm64-apple-macos.swiftmodule';assert module.is_file()
 base=[owning[0],'-typecheck','-swift-version','6','-package-name',flag('-package-name'),'-target',flag('-target'),'-sdk',flag('-sdk'),'-I',str(products),'-module-name','SCCDirectoryAuthorityProbe']
 def run(name,path):
  out=a.output/name;out.mkdir();r=bounded_run(base+[str(path)],ROOT,out)
  (out/'observation.json').write_text(json.dumps(r,indent=2)+'\n');return r,out
 driver=ROOT/('Tests/DirectoryDriver' if a.module=='ContentCollectionsStorage' else 'Tests/SchemaOwnerDriver' if a.module=='ContentCollectionsSchema' else 'Tests/CoreOwnerDriver');positive,_=run('positive',driver/'Positive.swift');assert positive['exitCode']==0 and positive['captureFailure'] is None
 negatives=[]
 for p in sorted((driver/'Negative').glob('*.swift')):
  r,out=run(p.stem,p);text=(out/'stdout.log').read_text()+(out/'stderr.log').read_text()
  errors=sorted(set(l for l in text.splitlines() if re.search(r'\.swift:\d+:\d+: error:',l)))
  reached=r['exitCode']!=0 and r['captureFailure'] is None and len(errors)==1 and ('inaccessible' in errors[0] or 'no accessible initializers' in errors[0])
  r.update(assertion=('SCH_AUTHORITY_' if a.module=='ContentCollectionsSchema' else 'F04_AUTHORITY_' if a.module=='ContentCollectionsCore' else 'EXP_REQ_AUTHORITY_' if p.stem=='ExposureRequest' else 'F04_PRODUCER_AUTHORITY_' if p.stem.startswith('Resident') else 'SCH_ID_AUTHORITY_' if p.stem=='SchemaCanonical' else 'CC08_AUTHORITY_' if p.stem.startswith('Identity') else 'CC07_AUTHORITY_' if p.stem.startswith('Artifact') else 'CC06_AUTHORITY_')+p.stem,expected='package type is visible; completion initializer is inaccessible',diagnostics=errors,reached=reached)
  (out/'observation.json').write_text(json.dumps(r,indent=2)+'\n');negatives.append(r)
 control,_=run('positive-after',driver/'Positive.swift')
 inputs=[Path(owning[0]),module,driver/'Positive.swift',*(driver/'Negative').glob('*.swift')]
 r=dict(rootRevision=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT).decode().strip(),owningCompilerCommand=owning,argvBase=base,inputs=[dict(path=str(p),bytes=p.stat().st_size,sha256=sha(p)) for p in inputs],positive=positive,negative=negatives,control=control,scope='Privileged same-package-name actual built module typechecks, not public API or runtime evidence',allReached=all(x['reached'] for x in negatives) and len(negatives)==(14 if a.module=='ContentCollectionsStorage' else 4 if a.module=='ContentCollectionsSchema' else 1) and control['exitCode']==0 and control['captureFailure'] is None)
 (a.output/'observation.json').write_text(json.dumps(r,indent=2)+'\n');return 0 if r['allReached'] else 1
if __name__=='__main__':sys.exit(main())
