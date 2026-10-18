"""Check artifact structure, rule/test trace counts, fixture origin and model seals."""
from __future__ import annotations
import re,json,hashlib,pathlib,sys
from jsonschema import Draft202012Validator
ROOT=pathlib.Path(__file__).resolve().parent.parent

def check():
    files=list(ROOT.rglob('*'))
    markdowns=sorted(p for p in files if p.is_file() and p.suffix.lower()=='.md')
    for md in markdowns:
        s=md.read_text()
        for dest in re.findall(r'(?<!!)\]\(([^)]+)\)',s):
            d=dest.split('#',1)[0]
            if not d or d.startswith(('http://','https://','mailto:','sandbox:')):continue
            target=(md.parent/d).resolve()
            assert target.exists(), (md.name,'broken relative link',dest)
        assert s.count('```')%2==0,(md.name,'unbalanced fenced code')
    decr=(ROOT/'13-DECISIONS-AND-OPEN-QUESTIONS.md').read_text()
    ids=re.findall(r'^\*\*SCC-F05-(\d{3}) —',decr,re.M)
    assert ids==[f'{i:03d}' for i in range(1,37)],('normative IDs',ids)
    openq=re.findall(r'^\| O(\d{2}) \|',decr,re.M)
    assert openq==[f'{i:02d}' for i in range(1,25)],('open IDs',openq)
    m=(ROOT/'10-QUALIFICATION-MATRIX.md').read_text()
    q=re.findall(r'\| F05-Q(\d{3}) \|',m)
    assert q==[f'{i:03d}' for i in range(1,103)],('qualification IDs',len(q))
    c=(ROOT/'11-COUNTEREXAMPLES-AND-THREAT-PROBES.md').read_text()
    ces=re.findall(r'\| CE-(\d{2}) \|',c)
    assert ces==[f'{i:02d}' for i in range(1,41)],('counterexample IDs',len(ces))
    assert len(list((ROOT/'fixtures/e2e').glob('UC-*-target.json')))==13
    ledger=json.loads((ROOT/'fixtures/e2e/ORIGIN-SHA256.json').read_text())['files']
    for i in range(1,14):
        name=f'UC-{i:02d}-target.json'
        p=ROOT/'fixtures/e2e'/name
        assert hashlib.sha256(p.read_bytes()).hexdigest()==ledger[name],('prior target fixture digest changed',name)
        json.loads(p.read_text())
    assert hashlib.sha256((ROOT/'fixtures/e2e/ROOT-MODES.json').read_bytes()).hexdigest()==ledger['ROOT-MODES.json']
    modes=json.loads((ROOT/'fixtures/e2e/ROOT-MODES.json').read_text())['rootModes']
    assert len(modes)==13
    schemas=list((ROOT/'fixtures/f04-illustrative-schemas').glob('*-schema.json'))
    assert len(schemas)==17,len(schemas)
    for p in schemas: Draft202012Validator.check_schema(json.loads(p.read_text()))
    samples=list((ROOT/'fixtures/model-evidence').glob('UC-*-model-seal.json'))
    assert len(samples)==13,len(samples)
    for p in samples:
        x=json.loads(p.read_text())
        assert x['warning'].startswith('SYNTHETIC'),p
        from f05_model import digest
        assert digest(x['modelManifest'])==x['generationModelID'],p
    logs=[(ROOT/'proof/f05-model-tests.txt').read_text(),(ROOT/'proof/f05-sqlite-tests.txt').read_text()]
    assert 'Ran 95 tests' in logs[0] and logs[0].strip().endswith('OK')
    assert 'Ran 9 tests' in logs[1] and logs[1].strip().endswith('OK')
    compiled=0
    for p in (ROOT/'proof').glob('*.py'):
        compile(p.read_text(),str(p),'exec');compiled+=1
    return {'markdownFiles':len(markdowns),'normativeRules':len(ids),'openQuestions':len(openq),
            'qualificationScenarios':len(q),'counterexamples':len(ces),'atlasCases':13,
            'copiedIllustrativeSchemas':len(schemas),'syntheticSeals':len(samples),
            'executedLogicalTests':95,'executedSQLiteTests':9,'pythonSourceFilesCompiled':compiled,
            'allRelativeMarkdownLinks':True}

if __name__=='__main__':
    try:print(json.dumps(check(),indent=2,sort_keys=True))
    except Exception as e:
        print('VERIFY FAILED:',repr(e),file=sys.stderr);raise
