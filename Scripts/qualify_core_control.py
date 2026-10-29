#!/usr/bin/env python3
"""Link a same-package control driver to actual optimized Core/JSON root objects."""
import argparse,hashlib,json,os,shlex,subprocess,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import ROOT,bounded_run

def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--build-log',type=Path,required=True);ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
 assert a.output.is_absolute() and not a.output.exists();a.output.mkdir(mode=0o700)
 lines=[x for x in a.build_log.read_text().splitlines() if 'builtin-SwiftDriver -- ' in x and '-module-name ContentCollectionsCore ' in x]
 assert lines,'actual verbose owning-target compile command required'
 owning=shlex.split(lines[-1].split(' -- ',1)[1]);flag=lambda name:owning[owning.index(name)+1]
 assert flag('-swift-version')=='6' and flag('-package-name')=='swift_content_collections' and '-O' in owning
 products=Path(flag('-I'));target=flag('-target');compiler=Path(owning[0])
 driver=ROOT/'Tests/CoreControlDriver/main.swift';binary=a.output/'core-control-driver'
 objects=[products/'ContentCollectionsCore.o',products/'JSON.o']
 modules=[products/(name+'.swiftmodule')/'arm64-apple-macos.swiftmodule' for name in ['ContentCollectionsCore','JSON']]
 filemap=Path(flag('-output-file-map'));sources=json.loads(filemap.read_text())
 sourcepaths=[Path(p) for p in sources if p]
 assert sourcepaths and all(p.is_relative_to(ROOT/'Sources/ContentCollectionsCore') for p in sourcepaths)
 inputs=[compiler,driver,filemap,*sourcepaths,*objects,*modules]
 assert all(p.is_file() for p in inputs)
 argv=[str(compiler),str(driver),'-parse-as-library','-module-name','SCCCoreControlDriver','-package-name',flag('-package-name'),'-swift-version','6','-target',target,'-sdk',flag('-sdk'),'-I',str(products),'-O',*map(str,objects),'-o',str(binary)]
 metadata={'rootRevision':subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
  'scope':'Privileged same-package optimized actual root module; not ordinary public consumer',
  'owningCompilerCommand':owning,'driverCommand':argv,'inputs':{str(p):{'bytes':p.stat().st_size,'sha256':sha(p)} for p in inputs},
  'environment':{k:os.environ.get(k) for k in ['DEVELOPER_DIR','SDKROOT','SWIFTCI_USE_LOCAL_DEPS']}}
 (a.output/'module-link-identity.json').write_text(json.dumps(metadata,indent=2)+'\n')
 link=a.output/'link';link.mkdir();r=bounded_run(argv,ROOT,link);(link/'observation.json').write_text(json.dumps(r,indent=2)+'\n')
 if r['exitCode'] or r['captureFailure']:return 1
 run=a.output/'run';run.mkdir();r=bounded_run([str(binary)],ROOT,run)
 text=(run/'stdout.log').read_text();required=['M0_OPT_001_zeroAtomic','M0_OPT_002_exactAndRelease','M0_OPT_003_boundedAncestry','M0_OPT_004_concurrentAdmission','M0_OPT_005_retainedAncestry','M0_OPT_006_quantumAndActualReport','M0_OPT_007_failedFullDebit','M0_OPT_008_cleanupQuantum','F04_OPT_001_exclusiveHandoff','F04_OPT_002_foreignLease','F04_OPT_003_actualContextRetention']
 r.update(argv=[str(binary)],binarySHA256=sha(binary),requiredAssertions=required,reached={x.strip() for x in text.splitlines() if (x.startswith('M0_OPT_') or x.startswith('F04_OPT_')) and not x.startswith('M0_OPT_TOTAL')}==set(required) and 'M0_OPT_TOTAL 11' in text)
 (run/'observation.json').write_text(json.dumps(r,indent=2)+'\n');print(json.dumps(r,indent=2))
 return 0 if r['exitCode']==0 and r['captureFailure'] is None and r['reached'] else 1
if __name__=='__main__':sys.exit(main())
