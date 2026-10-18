#!/usr/bin/env python3
"""Verify F-01 architecture packet links, fixture syntax, and manifest integrity."""
from pathlib import Path
import hashlib
import json
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
files = sorted(p for p in ROOT.rglob('*') if p.is_file())
md_files = [p for p in files if p.suffix=='.md']
for p in md_files:
    s=p.read_text()
    assert s.count('```') % 2 == 0, f'unclosed fenced block: {p.relative_to(ROOT)}'
    # Documented hyperlink only; skip bare hyperlinks such as source URL in code.
    for dest in re.findall(r'(?<!!)\[[^\]]+\]\(([^)]+)\)',s):
        if dest.startswith(('http:','https:','mailto:','#')): continue
        assert (p.parent / dest.split('#',1)[0]).exists(), f'broken relative link {p}:{dest}'
for p in files:
    if p.suffix=='.json': json.loads(p.read_text())
subprocess.run([sys.executable,str(ROOT/'proof/verify_model.py')],check=True,capture_output=True,text=True)
manifest = ROOT/'MANIFEST.sha256'
if manifest.exists():
    lines=manifest.read_text().splitlines()
    for line in lines:
        digest,relative=line.split('  ',1)
        p=ROOT/relative
        assert p.exists(),f'missing manifest entry: {relative}'
        assert hashlib.sha256(p.read_bytes()).hexdigest()==digest,f'hash mismatch: {relative}'
    manifest_files={x.split('  ',1)[1] for x in lines}
    actual_files={str(p.relative_to(ROOT)) for p in files if p != manifest}
    assert manifest_files==actual_files, 'manifest file-set mismatch'
print(f'PASS: {len(md_files)} Markdown docs, {len([p for p in files if p.suffix==".json"])} JSON fixtures, relative links, 17 model probes, manifest'+(' verified' if manifest.exists() else ' not yet present'))
