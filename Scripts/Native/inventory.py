#!/usr/bin/env python3
"""Fingerprint prepared native bytes; this is not a generated/qualified Native.lock."""
import argparse,hashlib,json,sys
from pathlib import Path
def inventory(root):
 root=root.resolve();files=[]
 for p in sorted(root.rglob('*')):
  if p.is_symlink():raise ValueError('symlink in native input')
  if p.is_file():files.append({'path':p.relative_to(root).as_posix(),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
 if not files:raise ValueError('empty native source input')
 return {'format':'scc-prepared-native-files-v1','qualified':False,'files':files}
if __name__=='__main__':
 ap=argparse.ArgumentParser();ap.add_argument('--root',type=Path,required=True);ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
 try:
  if not a.root.is_dir() or a.output.exists():raise ValueError('actual input directory and fresh output file required')
  if a.root.resolve() in a.output.resolve().parents:raise ValueError('output must be outside input tree')
  data=inventory(a.root)
  with a.output.open('x') as f:json.dump(data,f,indent=2);f.write('\n')
 except (OSError,ValueError) as e:print(str(e),file=sys.stderr);sys.exit(1)
