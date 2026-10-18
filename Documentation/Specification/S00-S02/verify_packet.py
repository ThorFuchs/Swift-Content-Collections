#!/usr/bin/env python3
"""Static specification/packet checks; no Content Collections runtime is executed."""
from pathlib import Path
from decimal import Decimal
from urllib.parse import unquote
import collections,hashlib,json,re,sys
ROOT=Path(__file__).resolve().parent
def load(path):return json.loads((ROOT/path).read_text())
def reject_duplicates(pairs):
    result={}
    for key,value in pairs:
        if key in result:raise ValueError('duplicate decoded key')
        result[key]=value
    return result
def run(content_only=False):
    rules=load('registers/inherited-rules.json')
    assert rules['count']==len(rules['rules'])==218
    assert len({r['id'] for r in rules['rules']})==218
    expected={'foundation':22,'acquisition':80,'seam':14,'F01':14,'F02':12,'F03':18,'F04':22,'F05':36}
    assert dict(collections.Counter(r['family'] for r in rules['rules']))==expected
    baseline=(ROOT/'specification/S00-ARCHITECTURE.md').read_text()
    bl=set(re.findall(r'\| (BL-\d{2}) \|',baseline))
    assert bl=={f'BL-{i:02d}' for i in range(1,41)}
    for r in rules['rules']:
        assert r['retained_source_line'] in (ROOT/r['source']).read_text()
        assert r['consolidated_invariant'] in bl
    cross=load('registers/f05-summary-crosswalk.json')
    assert {r['compact_id'] for r in cross['compact_rules']}=={f'F05-{i:02d}' for i in range(1,29)}
    full={f'SCC-F05-{i:03d}' for i in range(1,37)}
    assert set(cross['detailed_rules_retained_directly'])==full
    for r in cross['compact_rules']:assert set(r['detailed_rules'])<=full
    graph=load('registers/module-graph.json')
    nodes=graph['nodes'];active=set();done=set()
    def visit(node):
        assert node not in active,('cycle',node)
        if node in done:return
        active.add(node)
        for dep in nodes[node]:assert dep in nodes;visit(dep)
        active.remove(node);done.add(node)
    for node in nodes:visit(node)
    edge=graph['optional_representation_edge']
    nodes[edge['from']]=nodes[edge['from']]+[edge['to']]
    active.clear();done.clear()
    for node in nodes:visit(node)
    assert len(graph['products'])==16
    assert len({p['name'] for p in graph['products']})==16
    assert all(p['target'] in nodes for p in graph['products'])
    assert not nodes['ContentCollectionsCore']
    api=load('registers/api-ownership.json')['types']
    assert len({r['type'] for r in api})==len(api)
    assert all(r['owner'] in nodes for r in api)
    status=load('registers/programme-status.json')
    assert status['full_repository_implementation_ready'] is False
    assert status['new_runtime_proofs']==0
    checks=load('registers/qualification-scenarios.json')
    assert {r['id'] for r in checks['scenarios']}=={f'Q-S{i:02d}' for i in range(1,33)}
    assert all(r['status']=='planned_implementation_check' for r in checks['scenarios'])
    fixtures=load('fixtures/semantic-cases.json')
    assert len(fixtures['cases'])==14
    for c in fixtures['cases']:
        value=json.loads(c['raw_json'],parse_float=Decimal,object_pairs_hook=reject_duplicates)
        valid=c['mode']=='document' or isinstance(value,list) and all(isinstance(x,dict) for x in value)
        assert valid==c['valid_root'],c['id']
    unicode_case=next(c for c in fixtures['cases'] if c['id']=='C09')
    value=json.loads(unicode_case['raw_json'])
    assert [[ord(ch) for ch in key] for key in value]==unicode_case['key_codepoints']
    numeric=next(c for c in fixtures['cases'] if c['id']=='C11')
    value=json.loads(numeric['raw_json'],parse_float=Decimal)
    assert value['big']==9007199254740993
    assert value['decimal']==Decimal('0.1000000000000000000000000001')
    try:json.loads(fixtures['decode_negative']['raw_json'],object_pairs_hook=reject_duplicates)
    except ValueError:pass
    else:raise AssertionError('negative duplicate fixture did not contain a duplicate')
    sources=load('registers/source-archives.json')
    for m in sources['canonical_members']:
        assert hashlib.sha256((ROOT/m['path']).read_bytes()).hexdigest()==m['sha256'],m['path']
    broken=[]
    for p in ROOT.rglob('*.md'):
        text=p.read_text()
        for target in re.findall(r'\[[^\]]*\]\(([^)]+)\)',text):
            target=target.split('#',1)[0]
            if not target or re.match(r'[A-Za-z][A-Za-z0-9+.-]*:',target):continue
            target=unquote(target.strip('<>'))
            if not (p.parent/target).exists():broken.append((str(p.relative_to(ROOT)),target))
    assert not broken,broken
    if not content_only:
        manifest=ROOT/'SHA256SUMS.txt'
        assert manifest.exists()
        tracked=set()
        for line in manifest.read_text().splitlines():
            digest,name=line.split('  ',1);tracked.add(name)
            assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest,name
        actual={p.relative_to(ROOT).as_posix() for p in ROOT.rglob('*') if p.is_file() and p.name!='SHA256SUMS.txt'}
        assert tracked==actual,('manifest coverage',sorted(actual-tracked),sorted(tracked-actual))
    return {'inherited_rules':218,'canonical_members':len(sources['canonical_members']),'root_products':16,'api_types':len(api),'semantic_fixture_examples':14,'planned_implementation_checks':32,'relative_links':'pass','mode':'content-only' if content_only else 'complete-manifest'}
if __name__=='__main__':print(json.dumps(run('--content-only' in sys.argv),indent=2))

