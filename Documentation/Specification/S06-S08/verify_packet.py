#!/usr/bin/env python3
"""Static document/literal QA. No production codec, evaluator or storage model."""
from pathlib import Path
from decimal import Decimal
import hashlib
import io
import json
import re
import zipfile

ROOT=Path(__file__).resolve().parent
errors=[]
checks=[]
def require(condition,message):
    if not condition:errors.append(message)
def read(name):
    return json.loads((ROOT/name).read_text(encoding='utf-8'),parse_float=Decimal)

for p in ROOT.rglob('*.json'):
    try:json.loads(p.read_text(encoding='utf-8'),parse_float=Decimal)
    except Exception as e:errors.append(f'Invalid JSON {p.relative_to(ROOT)}: {e}')
checks.append('All JSON documents parse without binary-float conversion')

requirements=read('registers/requirements.json')['requirements']
reqids={x['id'] for x in requirements}
require(len(reqids)==len(requirements)==44,'Expected 44 unique requirements')
for chapter,count in [('S06',20),('S08',24)]:
    require(sum(r['chapter']==chapter for r in requirements)==count,f'Wrong {chapter} requirement count')
for r in requirements:require((ROOT/r['document']).is_file(),f'Missing requirement document {r}')
scenarios=read('registers/qualification-scenarios.json')['scenarios']
require(len({s['id'] for s in scenarios})==len(scenarios)==44,'Expected 44 unique planned scenarios')
covered=set()
for s in scenarios:
    require(s['status']=='planned_not_executed','Runtime status misrepresented')
    for r in s['requirements']:
        require(r in reqids,f'Unknown requirement {r}');covered.add(r)
require(covered==reqids,'Qualification does not cover every requirement')
checks.append('44 requirements have 44 explicitly unexecuted qualification scenarios')

sources=read('registers/sources.json')
prior=ROOT/sources['baseline']['file']
require(hashlib.sha256(prior.read_bytes()).hexdigest()==sources['baseline']['sha256'],'Previous archive hash mismatch')
def member(z,suffix):
    names=[n for n in z.namelist() if n.endswith('/'+suffix)]
    require(len(names)==1,f'Ambiguous archive member {suffix}')
    return z.read(names[0])
with zipfile.ZipFile(prior) as z:
    require(z.testzip() is None,'Previous ZIP CRC mismatch')
    old_api=json.loads(member(z,'registers/api-ownership.json'))
    old_graph=member(z,'registers/module-graph.json')
    nested_name='Swift-Content-Collections-S00-S02-Specification-v0.1-2026-10-18.zip'
    nested=member(z,'evidence/'+nested_name)
    require(hashlib.sha256(nested).hexdigest()=='0d72817abd413d9d10dd4324a9d53f57275e162739d7e9661c3e5ae49448c0a1','Nested baseline hash mismatch')
    with zipfile.ZipFile(io.BytesIO(nested)) as b:
        inherited=json.loads(member(b,'registers/inherited-rules.json'))
checks.append('Prior packet and nested S00-S02 baseline are byte-identical; prior ZIP CRC valid')

api=read('registers/api-ownership.json')['types']
types={r['type']:r for r in api}
require(len(types)==len(api)==135,'Expected 135 unique API reservations')
require(len(old_api['types'])==104,'Unexpected previous API count')
for r in old_api['types']:
    require(r['type'] in types and types[r['type']]['owner']==r['owner'],f'Changed/lost prior API owner {r}')
graph=read('registers/module-graph.json')
require(old_graph==(ROOT/'registers/module-graph.json').read_bytes(),'Package graph changed')
require(len(graph['products'])==16,'Expected 16 unchanged root products')
active,done=set(),set()
def visit(n):
    require(n not in active,f'Module cycle {n}')
    if n in active or n in done:return
    active.add(n)
    for d in graph['nodes'][n]:
        require(d in graph['nodes'],f'Unknown module {d}')
        if d in graph['nodes']:visit(d)
    active.remove(n);done.add(n)
for n in graph['nodes']:visit(n)
for r in api:require(r['owner'] in graph['nodes'],f'Unknown owner {r}')
checks.append('135 unique API owners retain all 104 prior reservations; 16-product graph unchanged and acyclic')

crosswalk=read('registers/F03-F05-crosswalk.json')['crosswalk']
expected={r['id'] for r in inherited['rules'] if r['family'] in ['F03','F05']}
require(inherited['count']==218,'Unexpected inherited rule count')
require({r['source_rule'] for r in crosswalk}==expected and len(crosswalk)==54,'F03/F05 rule coverage mismatch')
for row in crosswalk:
    for name in row['current_documents']:require((ROOT/name).is_file(),f'Missing crosswalk document {name}')
checks.append('All 18 F03 and 36 F05 rule IDs have retained-obligation crosswalks')

for s in sources['github']:
    payload=(ROOT/s['file']).read_bytes()
    git_hash=hashlib.sha1(b'blob '+str(len(payload)).encode()+b'\0'+payload).hexdigest()
    require(git_hash==s['git_blob'],f'Pinned source Git blob mismatch: {s["file"]}')
checks.append('All 5 public-source evidence files match their pinned Git blob IDs')

schema=read('contracts/manifest-v1.schema.json')
require(schema['$schema']=='https://json-schema.org/draft/2020-12/schema','Unexpected manifest dialect')
require(schema['additionalProperties'] is False,'Manifest must be strict')
require(set(schema['required'])==set(schema['properties']),'Manifest required-field declaration mismatch')
def schema_refs(v):
    if isinstance(v,dict):
        if '$ref' in v:
            r=v['$ref'];require(r.startswith('#/$defs/') and r[8:] in schema['$defs'],f'Unknown schema reference {r}')
        for x in v.values():schema_refs(x)
    elif isinstance(v,list):
        for x in v:schema_refs(x)
schema_refs(schema)
example=read('fixtures/manifest-example.json')
require(set(example)==set(schema['required']),'Example top-level key alignment mismatch')
for kind,key in [('target','targets'),('view','views'),('profile','engineProfiles'),('artifact','artifacts')]:
    for row in example[key]:
        require(set(row)==set(schema['$defs'][kind]['required']),f'Example {kind} key mismatch')
checks.append('Manifest schema local references and illustrative required-key alignment resolve (no schema engine executed)')

states=read('registers/candidate-states.json')
for t in states['transitions']:
    require(t['from'] in states['states'] and t['to'] in states['states'],'Unknown candidate state')
require(not any(t['from']=='sealed' for t in states['transitions']),'Sealed candidate has mutation transition')
require(states['activation_is_separate'] is True,'Activation conflated with candidate mutation')
require(states['active_selection_fields']==['storeID','scopeID','selectionEpoch','generationID','authorityRevision'],'Active token field mismatch')
checks.append('Candidate-state register is well-formed and keeps activation separate')

text=''
for p in ROOT.rglob('*.md'):
    content=p.read_text(encoding='utf-8');text+=content+'\n'
    for target in re.findall(r'\[[^\]]*\]\(([^)]+)\)',content):
        if re.match(r'^(https?://|mailto:|#)',target):continue
        require((p.parent/target.split('#',1)[0]).is_file(),f'Broken local link: {p.relative_to(ROOT)} -> {target}')
mentioned=set(re.findall(r'\b(?:Content[A-Z][A-Za-z0-9]*|PreparedContent[A-Z][A-Za-z0-9]*|SealedContent[A-Z][A-Za-z0-9]*)\b',text))
unregistered=mentioned-set(types)-set(graph['nodes'])-{'ContentGenerationHandle'}
require(not unregistered,f'Unregistered mentioned API names {sorted(unregistered)}')
checks.append('All local Markdown links and intended API-name reservations resolve')

fixture_ids=[]
for filename in ['identity-cases','reference-cases','view-cases','activation-cases','seal-cases','manifest-negative-cases']:
    for c in read('fixtures/'+filename+'.json')['cases']:
        fixture_ids.append(c['id'])
        if filename=='identity-cases':json.loads(c['input']['records_json'],parse_float=Decimal)
vectors=read('fixtures/encoding-vectors.json')['vectors']
vector_map={v['id']:v for v in vectors}
for v in vectors:
    fixture_ids.append(v['id'])
    value=json.loads(v['input_json'],parse_float=Decimal)
    payload=bytes.fromhex(v['sccv_hex'])
    require(payload.startswith(b'SCCV\x00\x01'),'Bad literal SCCV header')
    require(hashlib.sha256(payload).hexdigest()==v['blob_sha256'],'Wire literal hash mismatch')
    if payload[6]==3:
        size=int.from_bytes(payload[7:15],'big');token=payload[15:]
        require(size==len(token),'Number literal text length mismatch')
        require(Decimal(token.decode('ascii'))==Decimal(v['input_json']),'Number literal loses exact value')
for relation in read('fixtures/encoding-vectors.json')['required_relationships']:
    left=vector_map[relation['left']]['sccv_hex'];right=vector_map[relation['right']]['sccv_hex']
    require((left==right) if relation['expect']=='identical_wire' else (left!=right),'Wire relationship literal mismatch')
def u64(n):return n.to_bytes(8,'big')
def bounded_bytes(b):return u64(len(b))+b
for frame in read('fixtures/digest-frames.json')['frames']:
    fixture_ids.append(frame['id']);parts=[bytes.fromhex(x) for x in frame['parts_hex']]
    literal=b'SCCD\x00\x01'+bounded_bytes(frame['label'].encode())+u64(len(parts))+b''.join(bounded_bytes(p) for p in parts)
    require(literal.hex()==frame['frame_hex'],'Domain-frame literal mismatch')
    require(hashlib.sha256(literal).hexdigest()==frame['sha256'],'Domain-frame hash mismatch')
require(len(fixture_ids)==len(set(fixture_ids))==83,'Expected 83 unique fixture/vector cases')
checks.append('83 expected-outcome/literal cases are well-formed; 16 wire and 2 domain-frame literal hashes agree')

programme=read('registers/programme-status.json')
require(programme['full_repository_implementation_ready'] is False,'Premature full readiness claim')
require(programme['new_runtime_proofs']==0,'Unexpected runtime proof claim')
checks.append('Programme retains pending integration/physical-store work and zero new runtime proofs')

manifest=ROOT/'SHA256SUMS.txt'
require(manifest.is_file(),'Missing hash manifest')
if manifest.is_file():
    listed=set()
    for line in manifest.read_text().splitlines():
        digest,name=line.split('  ',1);p=ROOT/name;listed.add(name)
        require(p.is_file(),f'Missing hashed file {name}')
        if p.is_file():require(hashlib.sha256(p.read_bytes()).hexdigest()==digest,f'Packet hash mismatch {name}')
    actual={str(p.relative_to(ROOT)) for p in ROOT.rglob('*') if p.is_file() and p!=manifest}
    require(actual==listed,'Hash manifest file-set mismatch')
checks.append('SHA256 manifest covers every packet file except itself')

print(json.dumps({'status':'PASS' if not errors else 'FAIL','checks':checks,'errors':errors,'executed_runtime_proofs':0,
'not_executed':['Swift compilation/external consumer','production SCCV codec/reference/view evaluation',
                'JSON Schema engine validation of manifest examples','actual JSONTransform membership binding',
                'native activation/cancellation/crash/lease/GC qualification']},indent=2))
raise SystemExit(1 if errors else 0)
