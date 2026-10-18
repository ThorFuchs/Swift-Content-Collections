"""Deterministic static/corpus check of the F04 packet (not product qualification)."""
from __future__ import annotations
from collections import Counter
from decimal import Decimal
import hashlib,json,pathlib,re,sys
from jsonschema import Draft202012Validator, validators

R=pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0,str(R/'proof'))
from f04_model import load_exact,infer_target


def integral_decimal(checker,v):
    if isinstance(v,bool): return False
    if isinstance(v,int):return True
    if isinstance(v,Decimal):return v.is_finite() and v == v.to_integral_value()
    if isinstance(v,float):return v.is_integer()
    return False

Exact = validators.extend(Draft202012Validator,type_checker=Draft202012Validator.TYPE_CHECKER.redefine('integer',integral_decimal))

rule_text=(R/'09-DECISIONS-AND-OPEN-QUESTIONS.md').read_text()
rules=set(re.findall(r'SCC-F04-\d{3}',rule_text))
assert rules == {f'SCC-F04-{i:03d}' for i in range(1,23)},rules
qs=set(re.findall(r'F04-O\d{2}',rule_text))
assert qs=={f'F04-O{i:02d}' for i in range(1,17)},qs
qtext=(R/'08-QUALIFICATION-MATRIX.md').read_text()
qids=set(re.findall(r'\| (Q\d{2}) \|',qtext))
assert qids=={f'Q{i:02d}' for i in range(1,67)},qids
counter=(R/'12-COUNTEREXAMPLES.md').read_text()
ce=set(re.findall(r'\| (CE-\d{2}) \|',counter))
assert ce=={f'CE-{i:02d}' for i in range(1,29)},ce

cases=sorted((R/'fixtures/e2e').glob('UC-*-target.json'))
assert len(cases)==13
owning=0
for i,path in enumerate(cases,1):
    assert path.name==f'UC-{i:02d}-target.json'
    data=load_exact(path)
    for name,target in data.items():
        mode='records' if isinstance(target,list) and i!=13 else 'document'
        s,r=infer_target(target,mode)
        stem=f'UC-{i:02d}-{name}'
        p_s=R/'fixtures/generated'/f'{stem}-schema.json'
        p_r=R/'fixtures/generated'/f'{stem}-evidence.json'
        assert p_s.exists() and p_r.exists(),stem
        stored=load_exact(p_s);evidence=load_exact(p_r)
        assert stored==s and evidence==r,stem
        Draft202012Validator.check_schema(stored)
        assert Exact(stored).is_valid(target),stem
        owning += 1
assert owning==17
assert len(list((R/'fixtures/generated').glob('*-schema.json')))==17
assert len(list((R/'fixtures/generated').glob('*-evidence.json')))==17

# Exclude URL, literal code snippets and internal anchors; verify relative links.
for md in R.rglob('*.md'):
    raw=md.read_text(encoding='utf-8')
    for link in re.findall(r'(?<!!)\[[^\]]+\]\(([^)]+)\)',raw):
        link=link.split(' #',1)[0]
        if link.startswith(('https://','http://','#','mailto:')): continue
        path=(md.parent / link.split('#')[0]).resolve()
        assert path.exists(),f'broken link: {md.relative_to(R)} -> {link}'

count=0
for path in R.rglob('*.json'):
    if path.name=='duplicate-keys.json':continue  # intentional adversarial source
    load_exact(path);count+=1

manifest=R/'MANIFEST.sha256'
if manifest.exists():
    expected=set()
    for line in manifest.read_text().splitlines():
        h,name=line.split('  ',1)
        expected.add(name)
        got=hashlib.sha256((R/name).read_bytes()).hexdigest()
        assert got==h,f'digest mismatch: {name}'
    actual={str(p.relative_to(R)) for p in R.rglob('*') if p.is_file() and p != manifest and '__pycache__' not in p.parts and p.suffix != '.pyc'}
    assert expected==actual,f'manifest coverage: missing {actual-expected}, extra {expected-actual}'

print(f'PASS: 22 rules, 16 open questions, 66 scenarios, 28 counterexamples, 13 original cases, 17 owning targets, {count} JSON files, markdown links, manifest={manifest.exists()}')
