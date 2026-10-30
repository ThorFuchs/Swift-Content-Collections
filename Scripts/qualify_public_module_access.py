#!/usr/bin/env python3
"""Ordinary module access only. This is NOT a staged SwiftPM consumer/build/run."""
from pathlib import Path
import argparse,json,subprocess,shlex,re,hashlib,sys
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import ROOT,bounded_run

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--build-log',type=Path,required=True);ap.add_argument('--module',choices=['ContentCollectionsCore','ContentCollectionsSchema','ContentCollectionsStorage'],required=True);ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
 assert a.output.is_absolute() and not a.output.exists()
 assert not subprocess.check_output(['git','status','--porcelain'],cwd=ROOT).strip()
 lines=[l for l in a.build_log.read_text().splitlines() if 'builtin-SwiftDriver -- ' in l and '-module-name '+a.module+' ' in l];assert lines
 owning=shlex.split(lines[-1].split(' -- ',1)[1]);flag=lambda n:owning[owning.index(n)+1]
 external='scc_independent_public_access_probe';assert external!=flag('-package-name')
 products=Path(flag('-I'));module=products/(a.module+'.swiftmodule')/'arm64-apple-macos.swiftmodule';assert module.is_file()
 base=[owning[0],'-typecheck','-parse-as-library','-swift-version','6','-package-name',external,'-target',flag('-target'),'-sdk',flag('-sdk'),'-I',str(products),'-module-name','SCCPublicAccessProbe']
 name={'ContentCollectionsCore':'PublicCoreConsumer','ContentCollectionsSchema':'PublicSchemaConsumer','ContentCollectionsStorage':'PublicStorageCodecConsumer'}[a.module];folder=ROOT/'Examples'/name
 a.output.mkdir(mode=0o700)
 def run(name,source):
  p=a.output/name;p.mkdir();r=bounded_run(base+([str(x) for x in source] if isinstance(source,list) else [str(source)]),ROOT,p);(p/'observation.json').write_text(json.dumps(r,indent=2)+'\n');return r,p
 positive,_=run('positive',sorted((folder/'Sources'/name).rglob('*.swift')));assert positive['exitCode']==0 and positive['captureFailure'] is None
 negatives=[]
 expected=json.loads((folder/'negative-expectations.json').read_text())
 for name,spec in expected.items():
  r,p=run('negative-'+name,folder/'Negative'/(name+'.swift'))
  diagnostic=(p/'stdout.log').read_text()+(p/'stderr.log').read_text()
  errors=sorted(set(l for l in diagnostic.splitlines() if re.search(r'\.swift:\d+:\d+: error:',l)))
  intended=[l for l in errors if spec['reason'] in l and spec['member'] in l]
  reached=r['exitCode']!=0 and r['captureFailure'] is None and bool(errors) and len(intended)==len(errors)
  r.update(assertion='ORDINARY_MODULE_NEG_'+name,reached=reached,diagnostics=errors)
  (p/'observation.json').write_text(json.dumps(r,indent=2)+'\n');negatives.append(r)
 control,_=run('positive-after',sorted((folder/'Sources'/folder.name).rglob('*.swift')))
 result=dict(scope='Ordinary distinct-package-name actual-module typechecks only. No independent SwiftPM staging/resolver/link/runtime qualification. Those lanes remain separately required.',codeRevision=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),owningCompilerCommand=owning,argvBase=base,actualModule=dict(path=str(module),bytes=module.stat().st_size,sha256=hashlib.sha256(module.read_bytes()).hexdigest()),module=a.module,positive=positive,negative=negatives,control=control,allReached=len(negatives)==len(expected) and all(x['reached'] for x in negatives) and control['exitCode']==0 and control['captureFailure'] is None)
 (a.output/'observation.json').write_text(json.dumps(result,indent=2)+'\n');return 0 if result['allReached'] else 1
if __name__=='__main__':sys.exit(main())
