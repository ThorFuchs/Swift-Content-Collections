#!/usr/bin/env python3
"""Readiness index and concrete admitted return prerequisites; review is still required."""
from pathlib import Path
import argparse,json,sys
from validate_return import validate,read_json,record,MAX_RECORD
ROOT=Path(__file__).resolve().parents[1]
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--return-directory',type=Path);a=ap.parse_args()
 p=json.loads((ROOT/'Documentation/Implementation/progress-v1.json').read_text())
 missing=[g['id'] for g in p['gates'] if g['status']!='passed' or not g['records']]
 if not p['contentImplementationPresent'] or not p['runtimeQualificationExecuted'] or not p['unrestrictedFullRepositoryReady'] or missing:
  print(json.dumps({'fullRepositoryReady':False,'unsatisfiedGates':missing,'reason':'Required actual implementation, upstream integration and evidence review remain pending.'},indent=2));return 3
 if a.return_directory is None:print('blocked: current admitted return-directory and independent evidence review required',file=sys.stderr);return 3
 validate(a.return_directory);manifest=read_json(a.return_directory/'return-manifest.json',MAX_RECORD)
 paths=set(manifest['checks']);inventory={x['path'] for x in manifest['artifacts']}
 for g in p['gates']:
  for path in g['records']:
   if path not in paths:raise ValueError('gate record absent from actual return')
   d=record(a.return_directory,path,inventory)
   if d['status']!='passed':raise ValueError('gate references non-passed check')
 print('Concrete return prerequisites admitted. Independent exact-tuple semantic/provenance review remains required before release.');return 0
if __name__=='__main__':
 try:sys.exit(main())
 except (ValueError,OSError,KeyError) as e:print(str(e),file=sys.stderr);sys.exit(1)
