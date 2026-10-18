#!/usr/bin/env python3
"""Link/run a privileged driver against an actual root SwiftPM private build.
No source substitution, new product/target or invented SwiftPM isolation flag.
"""
import argparse,hashlib,json,os,shlex,subprocess,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import ROOT,bounded_run

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--build-log',type=Path,required=True);ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
 assert a.output.is_absolute() and not a.output.exists();a.output.mkdir(parents=True)
 lines=a.build_log.read_text().splitlines()
 candidates=[shlex.split(line.split(' -- ',1)[1]) for line in lines if 'builtin-SwiftDriver -- ' in line and '-module-name _ContentDigestSupport ' in line]
 assert candidates,'actual verbose owning-target compile command required (force target rebuild if up to date)'
 command=candidates[-1]
 def flag(name):return command[command.index(name)+1]
 compiler=Path(command[0]);products=Path(flag('-I'));sdk=Path(flag('-sdk'));package=flag('-package-name');target=flag('-target')
 assert flag('-swift-version')=='6' and package=='swift_content_collections'
 filemap=Path(flag('-output-file-map'));sources=json.loads(filemap.read_text())
 sourcepaths=[Path(p) for p in sources if p];assert sourcepaths and all(p.is_relative_to(ROOT/'Sources/_ContentDigestSupport') for p in sourcepaths)
 objects=[products/'_ContentDigestSupport.o',products/'Crypto.o']
 modules=[products/'_ContentDigestSupport.swiftmodule'/f'{target.split("-")[0]}-apple-macos.swiftmodule',products/'Crypto.swiftmodule'/f'{target.split("-")[0]}-apple-macos.swiftmodule']
 for p in objects+modules:assert p.is_file(),p
 driver=ROOT/'Tests/DigestDriver/main.swift';binary=a.output/'digest-driver'
 argv=[str(compiler),str(driver),'-module-name','SCCDigestQualificationDriver','-package-name',package,'-swift-version','6','-target',target,'-sdk',str(sdk),'-I',str(products),'-g','-Onone',*map(str,objects),'-o',str(binary)]
 metadata={'owningCompilerCommand':command,'sourceFileMap':sources,'driverCommand':argv,'packageAccess':'privileged same owning package name; not external public API','inputs':{str(p):{'bytes':p.stat().st_size,'sha256':sha(p)} for p in [compiler,filemap,driver,*sourcepaths,*objects,*modules]},'environment':{k:os.environ.get(k) for k in ['DEVELOPER_DIR','SDKROOT','SWIFTCI_USE_LOCAL_DEPS']}}
 (a.output/'module-link-identity.json').write_text(json.dumps(metadata,indent=2)+'\n')
 link=a.output/'link';link.mkdir();result=bounded_run(argv,ROOT,link)
 (link/'observation.json').write_text(json.dumps(result,indent=2)+'\n')
 if result['exitCode'] or result['captureFailure']:print(json.dumps(result));return 1
 run=a.output/'run';run.mkdir();argv=[str(binary),str(ROOT/'Tests/DigestDriver/Fixtures/digest-vectors-v1.json'),str(ROOT/'Tests/DigestDriver/Fixtures/protocol-domain-vectors-v1.json')]
 result=bounded_run(argv,ROOT,run);result['argv']=argv;result['binarySHA256']=sha(binary)
 (run/'observation.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
 return 0 if result['exitCode']==0 and result['captureFailure'] is None else 1
if __name__=='__main__':sys.exit(main())
