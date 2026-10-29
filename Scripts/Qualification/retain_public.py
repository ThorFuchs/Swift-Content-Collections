"""Bounded retention of the actual staged executable/modules before temp cleanup."""
from pathlib import Path
import hashlib,json,shutil
from run_check import bounded_run

def retain_public(staged,output,name):
 location=output/'binary-location';location.mkdir(mode=0o700)
 observed=bounded_run(['swift','build','--show-bin-path'],staged,location)
 (location/'observation.json').write_text(json.dumps(observed,indent=2)+'\n')
 result={'scope':'Actual staged binary/module bytes; no runtime or public authority upgrade','passed':False,'files':[]}
 if observed['exitCode'] or observed['captureFailure']:
  result['failure']='binaryLocationFailed';return result
 lines=(location/'stdout.log').read_text().splitlines()
 if not lines:
  result['failure']='binaryLocationMissing';return result
 products=Path(lines[-1]).resolve();build=(staged/'.build').resolve()
 if not products.is_relative_to(build):
  result['failure']='binaryLocationOutsideOwnedBuild';return result
 binary=(products/name).resolve()
 if not binary.is_file() or not binary.is_relative_to(build) or binary.stat().st_size>67108864:
  result['failure']='binaryMissingOrOversize';return result
 destination=output/'retained';destination.mkdir(mode=0o700)
 def keep(source,relative):
  source=source.resolve()
  if not source.is_relative_to(build) or source.stat().st_size>67108864:raise ValueError('module outside bounded owned build')
  target=destination/relative;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
  result['files'].append({'path':target.relative_to(output).as_posix(),'bytes':target.stat().st_size,'sha256':hashlib.sha256(target.read_bytes()).hexdigest()})
 keep(binary,name)
 required={'ContentCollectionsCore','JSON'}
 if name=='PublicSchemaConsumer':required|={'ContentCollectionsSchema','JSONSchema','JSONRegexRuntime'}
 if name=='PublicStorageCodecConsumer':required|={'ContentCollectionsStorage','_ContentDigestSupport','Crypto'}
 found=set()
 for module in sorted(required):
  folder=products/(module+'.swiftmodule')
  if folder.is_dir():
   for source in sorted(folder.iterdir()):
    if source.is_file() and source.suffix in {'.swiftmodule','.swiftdoc','.swiftinterface','.json'}:
     keep(source,Path('modules')/folder.name/source.name)
     if source.suffix=='.swiftmodule':found.add(module)
 result['products']=str(products)
 result['sourceSHA256']={str(p.relative_to(staged)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((staged/'Sources').rglob('*.swift'))}
 result['passed']=required<=found
 if not result['passed']:result['failure']='requiredActualModuleMissing'
 (output/'retained-identity.json').write_text(json.dumps(result,indent=2)+'\n')
 return result
