"""Audit F04 architecture packet: hashes, references, schema fixtures and rule IDs.

Only confirms static integrity and the exact independent Python oracle; it does
NOT validate Swift implementation, true streaming or F05 generation activation.
"""
from __future__ import annotations
import hashlib
import json
from pathlib import Path
import re
import sys
from urllib.parse import unquote

BASE=Path(__file__).resolve().parent.parent


def require(condition, message):
    if not condition: raise AssertionError(message)


def audit() -> dict:
    sys.path.insert(0,str(BASE/'proof'))
    from f04_model import load_exact, infer_target, InferenceError
    from test_f04_model import verdict
    findings={}
    manifest=BASE/'MANIFEST.sha256'
    require(manifest.is_file(),'Missing MANIFEST.sha256')
    expected={}
    for line in manifest.read_text(encoding='utf-8').splitlines():
        digest, sep, name=line.partition('  ')
        require(sep=='  ' and bool(re.fullmatch(r'[a-f0-9]{64}',digest)),f'Bad manifest: {line}')
        require(name not in expected,f'Duplicate manifest member: {name}')
        expected[name]=digest
    current={str(p.relative_to(BASE)): hashlib.sha256(p.read_bytes()).hexdigest()
             for p in BASE.rglob('*') if p.is_file() and p.name != 'MANIFEST.sha256'
             and '__pycache__' not in p.parts}
    require(current==expected,'Manifest file inventory/hash mismatch')
    findings['hashedFiles']=len(current)
    md=list(BASE.rglob('*.md'))
    broken=[]
    for file in md:
        for url in re.findall(r'\]\(([^)]+)\)',file.read_text(encoding='utf-8')):
            if url.startswith(('https://','http://','mailto:','#','data:')):continue
            url=unquote(url.partition('#')[0].strip('<>'))
            if url and not (file.parent/url).exists():broken.append((str(file.relative_to(BASE)),url))
    require(not broken,'Broken local Markdown links: '+str(broken[:5]))
    findings['markdownFiles']=len(md)
    decisions=(BASE/'09-DECISIONS-AND-OPEN-QUESTIONS.md').read_text(encoding='utf-8')
    rules=re.findall(r'\*\*SCC-F04-(\d{3})\s+—',decisions)
    require(rules==[f'{x:03d}' for x in range(1,23)],'Not 22 ordered constitutional rules')
    questions=re.findall(r'\*\*F04-O(\d{2}):',decisions)
    require(questions==[f'{x:02d}' for x in range(1,17)],'Not 16 ordered open questions')
    findings['constitutionalRules']=len(rules)
    findings['openQuestions']=len(questions)
    matrix=(BASE/'08-QUALIFICATION-MATRIX.md').read_text(encoding='utf-8')
    scenarios=re.findall(r'^\| Q(\d{2}) \|',matrix,re.M)
    require(scenarios==[f'{x:02d}' for x in range(1,67)],'Not 66 unique ordered qualification scenarios')
    findings['proposedQualificationScenarios']=len(scenarios)
    root_modes=load_exact(BASE/'fixtures'/'e2e'/'ROOT-MODES.json')['rootModes']
    require(set(root_modes)=={f'UC-{x:02d}' for x in range(1,14)},'13 case root authority manifest')
    count=0
    for case, cols in root_modes.items():
        target=load_exact(BASE/'fixtures'/'e2e'/f'{case}-target.json')
        require(set(target)==set(cols),f'{case} target / authored authority mismatch')
        for name,mode in cols.items():
            require(mode in ('document','records'),f'Non-authorized mode: {mode}')
            schema,evidence=infer_target(target[name],mode)
            g_s=load_exact(BASE/'fixtures'/'generated'/f'{case}-{name}-schema.json')
            g_e=load_exact(BASE/'fixtures'/'generated'/f'{case}-{name}-evidence.json')
            require(schema==g_s and evidence==g_e,f'Golden mismatch: {case}-{name}')
            require(verdict(schema,target[name]),f'Schema does not accept target: {case}-{name}')
            count+=1
    require(count==17,'17 independent owning targets expected')
    findings['priorUseCases']=len(root_modes)
    findings['independentMaterializedTargetRoots']=count
    intentionally_invalid={BASE/'fixtures'/'adversarial'/'duplicate-keys.json'}
    for path in BASE.rglob('*.json'):
        if path in intentionally_invalid:
            try:
                load_exact(path)
            except InferenceError:
                continue
            raise AssertionError(f'Adversarial duplicate-key fixture unexpectedly accepted: {path}')
        load_exact(path)
    findings['jsonFixtures']=len(list(BASE.rglob('*.json')))
    findings['intentionalInvalidFixturesCorrectlyRejected']=len(intentionally_invalid)
    return findings

if __name__=='__main__':
    result=audit()
    print(json.dumps({'status':'PASS','scope':'static packet audit + independent schema fixtures',**result},indent=2))
