#!/usr/bin/env python3
"""Package-only validation; does not compile or test any Swift libraries."""
from pathlib import Path
import json
import re
import sys

ROOT = Path(__file__).resolve().parent
failures = []
for p in ROOT.rglob('*.md'):
    text=p.read_text(encoding='utf-8')
    fences=[s for s in text.splitlines() if s.lstrip().startswith('```')]
    if len(fences)%2:
        failures.append(f'{p.relative_to(ROOT)}: unbalanced fenced code blocks ({len(fences)})')
    for target in re.findall(r'(?<!!)\]\(([^)]+)\)',text):
        if target.startswith(('http://','https://','#','mailto:')):
            continue
        local=target.partition('#')[0]
        if local and not (p.parent/local).exists():
            failures.append(f'{p.relative_to(ROOT)}: broken local link {target}')
    if not text.endswith('\n'):
        failures.append(f'{p.relative_to(ROOT)}: no final newline')

parsed=[]
for p in ROOT.rglob('*.json'):
    try:
        json.loads(p.read_text('utf-8'))
        parsed.append(str(p.relative_to(ROOT)))
    except Exception as e:
        failures.append(f'{p.relative_to(ROOT)}: invalid JSON {e}')

try:
    from jsonschema import Draft202012Validator
    import jsonschema
    ex = ROOT/'examples'
    for name in ('author','article'):
        schema=json.loads((ex/f'{name}.schema.json').read_text())
        Draft202012Validator.check_schema(schema)
        file=ex / ('author-ada.json' if name=='author' else 'article-introduction.json')
        row=json.loads(file.read_text())
        Draft202012Validator(schema).validate(row)
    print('Python jsonschema fixture check: PASS (standard assertions only; x-content NOT executed)')
except ImportError:
    print('Python jsonschema fixture check: SKIPPED (not installed); JSON syntax checked')
except Exception as e:
    failures.append(f'Standard JSON Schema example check failed: {e}')

core=(ROOT/'ARCHITECTURE.md').read_text()
required=['.$descriptor', '.$htmlText', 'ValueView', 'ObjectView', 'Draft 2020-12', 'sealed generation', 'no implicit', 'ContentValue', 'Source']
for name in required:
    if name.casefold() not in core.casefold():
        failures.append(f'Architecture lacks required term: {name}')

print(f'Checked {len(list(ROOT.rglob("*.md")))} Markdown files, {len(parsed)} JSON examples')
if failures:
    print('FAILED:')
    for f in failures:print('  -',f)
    sys.exit(1)
print('Package-document validation: PASS (no Swift compilation claimed)')
