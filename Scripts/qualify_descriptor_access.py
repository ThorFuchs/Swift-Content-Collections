#!/usr/bin/env python3
"""Actual built-module access probes, distinct from staged public qualification."""
import argparse, hashlib, json, os, re, shlex, sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent/'Qualification'))
from run_check import ROOT, bounded_run

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--products',type=Path,required=True)
    ap.add_argument('--build-log',type=Path,required=True)
    ap.add_argument('--output',type=Path,required=True)
    a=ap.parse_args()
    assert a.products.is_absolute() and a.output.is_absolute() and not a.output.exists()
    a.output.mkdir(mode=0o700)
    swift=Path(os.environ['DEVELOPER_DIR'])/'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'
    sdk=Path(os.environ['SDKROOT'])
    source=ROOT/'Examples/PublicCoreConsumer'
    owning=next(s for s in a.build_log.read_text().splitlines() if 'builtin-SwiftDriver -- ' in s and '-module-name ContentCollectionsCore ' in s)
    owning=shlex.split(owning.split(' -- ',1)[1])
    flag=lambda name:owning[owning.index(name)+1]
    assert flag('-swift-version')=='6' and Path(flag('-I')).resolve()==a.products.resolve()
    packageName=flag('-package-name')
    argv=[str(swift),'-typecheck','-swift-version','6','-target','arm64-apple-macosx27.0','-sdk',str(sdk),'-I',str(a.products),'-module-cache-path',str(ROOT/'.build/out/ModuleCache.noindex')]
    positive=source/'Sources/PublicCoreConsumer/PreparedSurface.swift'
    results=[]
    def run(name,files,flags=()):
        out=a.output/name;out.mkdir()
        command=[*argv,*flags,*map(str,files)]
        r=bounded_run(command,ROOT,out)
        r['argv']=command
        (out/'observation.json').write_text(json.dumps(r,indent=2)+'\n')
        return r,out
    first,_=run('positive-before',[positive]);assert first['exitCode']==0 and not first['captureFailure']
    expected=json.loads((source/'negative-expectations.json').read_text())
    for name in ['descriptor-report-init','descriptor-report-immutable','descriptor-projection-hidden','descriptor-facts-hidden']:
        probe=source/'Negative'/(name+'.swift')
        r,out=run(name,[probe]);spec=expected[name]
        diagnostics=(out/'stderr.log').read_text()+(out/'stdout.log').read_text()
        errors=[line for line in diagnostics.splitlines() if re.search(r'\.swift:\d+:\d+: error:',line)]
        intended=[line for line in errors if spec['member'] in line and spec['reason'] in line]
        reached=r['exitCode']!=0 and not r['captureFailure'] and len(intended)==len(errors)>0
        results.append(dict(assertion='DESC_ACCESS_'+name,reached=reached,intendedDiagnostics=intended))
    # Public status facts are observable, but even same-package code cannot
    # construct the private gateway's report/completion from caller counters.
    control=a.output/'PackagePositive.swift'
    control.write_text('import ContentCollectionsCore\nfunc packageInput() -> _ContentDescriptorFacts { .init() }\n')
    packagePositive,_=run('same-package-positive',[control],['-package-name',packageName])
    assert packagePositive['exitCode']==0 and not packagePositive['captureFailure']
    privileged,out=run('same-package-constructor',[source/'Negative/descriptor-report-init.swift'],['-package-name',packageName])
    errors=[s for s in (out/'stderr.log').read_text().splitlines() if re.search(r'\.swift:\d+:\d+: error:',s)]
    constructor=privileged['exitCode']!=0 and not privileged['captureFailure'] and bool(errors) and all('inaccessible' in s and 'init' in s for s in errors)
    last,_=run('positive-after',[positive]);positiveOK=last['exitCode']==0 and not last['captureFailure']
    inputs=[swift,sdk/'SDKSettings.json',positive,a.build_log,*sorted((ROOT/'Sources/ContentCollectionsCore').glob('*.swift'))]
    for module in ['ContentCollectionsCore','JSON']:
        inputs.append(a.products/(module+'.swiftmodule/arm64-apple-macos.swiftmodule'))
    summary={'scope':'Four ordinary access refusals and one distinct same-package constructor refusal against actual built root modules. Typecheck only, no independent staged package/runtime qualification. No package name/testable import on ordinary probes.',
        'checks':results,'samePackageConstructor':constructor,'positiveControl':positiveOK,
        'actualOwningCompilerCommand':owning,'actualPackageName':packageName,'samePackagePositiveControl':packagePositive,
        'passed':all(r['reached'] for r in results) and constructor and positiveOK,
        'inputs':{str(p):dict(bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest()) for p in inputs}}
    (a.output/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
    print(json.dumps({k:v for k,v in summary.items() if k!='inputs'},indent=2))
    return 0 if summary['passed'] else 1
if __name__=='__main__':sys.exit(main())
