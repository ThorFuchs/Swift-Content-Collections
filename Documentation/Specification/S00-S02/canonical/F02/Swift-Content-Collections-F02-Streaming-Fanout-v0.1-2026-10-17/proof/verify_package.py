"""Static F02 packet audit: hashes, link resolution, JSON, IDs, case coverage."""
import hashlib
import json
from pathlib import Path
import re
import sys

base=Path(__file__).resolve().parents[1]
errors=[]
files=[p for p in base.rglob('*') if p.is_file() and p.name!='MANIFEST.sha256' and '__pycache__' not in p.parts]

for p in files:
    if p.suffix=='.json':
        try: json.loads(p.read_text(encoding='utf-8'))
        except Exception as e: errors.append(f'JSON {p}: {e}')
    if p.suffix=='.md':
        text=p.read_text(encoding='utf-8')
        for m in re.finditer(r'(?<!!)\[[^\]]+\]\(([^)]+)\)',text):
            url=m.group(1).split('#')[0]
            if not url or url.startswith(('https://','http://','mailto:','data:')): continue
            if not (p.parent/url).resolve().exists(): errors.append(f'BROKEN LINK {p.relative_to(base)} -> {url}')

architecture=(base/'01-ARCHITECTURE-CONTRACT.md').read_text()
for i in range(1,17):
    if f'SCC-F02-{i:03d}' not in architecture: errors.append(f'missing normative SCC-F02-{i:03d}')

matrix=(base/'06-QUALIFICATION-MATRIX.md').read_text()
found=re.findall(r'F02-Q\d{2}',matrix)
expected=[f'F02-Q{i:02d}' for i in range(1,49)]
if found!=expected: errors.append(f'qualification matrix IDs not 1...48, found={len(found)}')

cases=(base/'05-USE-CASE-CROSSCHECK.md').read_text()
for i in range(1,14):
    if f'UC-{i:02d}' not in cases: errors.append(f'missing case UC-{i:02d}')

examples=(base/'09-COUNTEREXAMPLES.md').read_text()
for i in range(1,17):
    if f'CE-{i:02d}' not in examples: errors.append(f'missing counterexample CE-{i:02d}')

manifest=base/'MANIFEST.sha256'
if not manifest.exists(): errors.append('missing manifest')
else:
    lines=manifest.read_text().splitlines()
    recorded={}
    for row in lines:
        parts=row.split('  ',1)
        if len(parts)!=2: errors.append(f'bad manifest line: {row}');continue
        recorded[parts[1]]=parts[0]
    seen={str(p.relative_to(base)) for p in files}
    if set(recorded)!=seen:errors.append(f'manifest mismatch missing={sorted(seen-set(recorded))}, extras={sorted(set(recorded)-seen)}')
    for p in files:
        rel=str(p.relative_to(base))
        if rel in recorded and hashlib.sha256(p.read_bytes()).hexdigest()!=recorded[rel]:errors.append(f'digest mismatch {rel}')

count_tests=sum(len(re.findall(r'^    def test_',p.read_text(),re.M)) for p in (base/'proof').glob('test_*.py'))
if count_tests!=38:errors.append(f'expected 38 tests defined, got {count_tests}')

if errors:
    print('F-02 STATIC VALIDATION FAILED')
    for e in errors:print(' -',e)
    sys.exit(1)
print(f'F-02 STATIC VALIDATION PASS: {len(files)} payload files, {count_tests} model/CSV checks, 16 normative laws, 48 proposed scenarios, 13 cases, 16 counterexamples.')
