#!/usr/bin/env python3
"""Static packet/literal QA and empty DDL parse; no native store model/proof."""
from pathlib import Path
import hashlib
import json
import re
import sqlite3
import zipfile
from decimal import Decimal

ROOT=Path(__file__).resolve().parent
errors=[]
checks=[]
def require(condition,message):
    if not condition:errors.append(message)
def read(path):return json.loads((ROOT/path).read_text(encoding='utf-8'),parse_float=Decimal)
def member(z,suffix):
    matches=[n for n in z.namelist() if n.endswith('/'+suffix)]
    require(len(matches)==1,f'Ambiguous archive member {suffix}')
    return z.read(matches[0])

for p in ROOT.rglob('*.json'):
    try:json.loads(p.read_text(encoding='utf-8'),parse_float=Decimal)
    except Exception as e:errors.append(f'Invalid JSON {p.relative_to(ROOT)}: {e}')
checks.append('All JSON documents parse without binary-float conversion')

requirements=read('registers/requirements.json')['requirements']
ids={r['id'] for r in requirements}
require(len(ids)==len(requirements)==40,'Expected 40 unique requirements')
for r in requirements:require((ROOT/r['document']).is_file(),f'Missing requirement document {r}')
scenarios=read('registers/qualification-scenarios.json')['scenarios']
require(len({s['id'] for s in scenarios})==len(scenarios)==40,'Expected 40 unique planned scenarios')
covered=set()
for s in scenarios:
    require(s['status']=='planned_not_executed','Unexpected runtime qualification claim')
    for r in s['requirements']:
        require(r in ids,f'Unknown requirement {r}');covered.add(r)
require(covered==ids,'Qualification coverage mismatch')
checks.append('40 requirements have 40 explicitly unexecuted qualification scenarios')

source=read('registers/sources.json')
archive=ROOT/source['baseline']['file']
require(hashlib.sha256(archive.read_bytes()).hexdigest()==source['baseline']['sha256'],'Previous archive hash mismatch')
with zipfile.ZipFile(archive) as z:
    require(z.testzip() is None,'Previous ZIP CRC mismatch')
    old_api=json.loads(member(z,'registers/api-ownership.json'))
    old_graph=json.loads(member(z,'registers/module-graph.json'))
    old_req=json.loads(member(z,'registers/requirements.json'))['requirements']
checks.append('Previous S06/S08 packet is byte-identical and CRC-valid')

api=read('registers/api-ownership.json')['types'];types={x['type']:x for x in api}
require(len(types)==len(api)==151,'Expected 151 unique API reservations')
require(len(old_api['types'])==135,'Unexpected previous API count')
for row in old_api['types']:
    require(row['type'] in types and types[row['type']]['owner']==row['owner'],f'Changed/lost prior type owner {row}')
graph=read('registers/module-graph.json')
require(graph['nodes']==old_graph['nodes'] and graph['products']==old_graph['products'],'Root product/node graph changed')
require(len(graph['products'])==16,'Expected 16 root products')
expected_external=dict(old_graph['external_products'])
expected_external['ContentCollectionsStorage']=['apple/swift-crypto/Crypto (private implementation dependency; pin S15)']
require(graph['external_products']==expected_external,'Undeclared external dependency delta')
require(graph['S09_external_delta']['decision']=='D-S09-11','Missing declared Crypto decision')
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
for row in api:require(row['owner'] in graph['nodes'],f'Unknown API owner {row}')
checks.append('151 API reservations retain 135 prior owners; 16-product graph unchanged; private Crypto delta declared')

cross=read('registers/S08-crosswalk.json')['crosswalk']
old_ids={r['id'] for r in old_req if r['chapter']=='S08'}
require(len(cross)==24 and {r['source_requirement'] for r in cross}==old_ids,'S08 crosswalk mismatch')
for row in cross:require((ROOT/row['current_document']).is_file(),f'Missing crosswalk document {row}')
checks.append('Every one of 24 S08 requirements has an S09 mechanism crosswalk')

for s in source['github']:
    payload=(ROOT/s['file']).read_bytes()
    digest=hashlib.sha1(b'blob '+str(len(payload)).encode()+b'\0'+payload).hexdigest()
    require(digest==s['git_blob'],'Pinned source Git blob mismatch')
checks.append('Pinned package-access source evidence matches its Git blob ID')

schema=read('contracts/storage-envelope-v1.schema.json')
require(schema['$schema']=='https://json-schema.org/draft/2020-12/schema','Unexpected envelope schema dialect')
require(schema['additionalProperties'] is False,'Envelope schema must reject unknown fields')
example=read('fixtures/storage-envelope-example.json')
require(set(example)==set(schema['required'])==set(schema['properties']),'Envelope illustrative field alignment mismatch')
for key in ['manifestLayout','readCatalogLayout','expectedActive','proposedAuthority']:
    require(set(example[key])==set(schema['properties'][key]['required']),f'Envelope nested illustrative fields {key}')
profiles=read('contracts/row-profiles.json')['row_profiles']
require(len({p['id'] for p in profiles})==len(profiles)==14,'Expected 14 unique row profiles')
require(all(p['required_fields'] for p in profiles),'Empty required row profile')
commands=read('contracts/backend-commands.json')['commands']
require(len({c['case'] for c in commands})==len(commands)==22,'Expected 22 unique backend command cases')
required_atomic={'ensureScope','captureActive','captureActiveAndPin','pinExplicit','freezeGeneration','registerActivation','commitActivation','activationStatus'}
require(all(c['requires_atomic_backend_transition'] for c in commands if c['case'] in required_atomic),'Missing required atomic command capability')
checks.append('Envelope illustrative fields, 14 row profiles and 22 backend command cases align (no schema engine executed)')

native=read('contracts/native-profile.json')
require(native['connection_pragmas']['journal_mode']=='DELETE' and native['connection_pragmas']['synchronous']=='EXTRA','Native profile journal mismatch')
require(native['database_files']['authority_databases']==1 and native['database_files']['authoritative_external_blobs'] is False,'Native authority storage mismatch')
require(native['GC']=='exclusive_quiescent_only','GC profile changed')
require(native['format_limits']['minimum_SQLITE_LIMIT_LENGTH']>=262144,'Native row format floor mismatch')
connection=sqlite3.connect(':memory:')
try:
    connection.execute('PRAGMA foreign_keys=ON')
    connection.executescript((ROOT/'contracts/sqlite-schema-v1.sql').read_text())
    tables=connection.execute("SELECT name FROM sqlite_schema WHERE type='table'").fetchall()
    triggers=connection.execute("SELECT name FROM sqlite_schema WHERE type='trigger'").fetchall()
    require(len(tables)==20 and len(triggers)==4,'Unexpected empty-DDL table/trigger count')
    require(connection.execute('PRAGMA foreign_key_check').fetchall()==[],'Empty DDL foreign-key check failed')
finally:connection.close()
checks.append(f'Empty DDL parses: 20 tables, 4 immutable-update triggers, foreign keys; checker SQLite {sqlite3.sqlite_version}')

def u64(n):return n.to_bytes(8,'big')
def bb(x):return u64(len(x))+x
def domain(label,parts):return b'SCCD\x00\x01'+bb(label.encode())+u64(len(parts))+b''.join(bb(p) for p in parts)
fixture_ids=[]
for name in ['profile','byte-tree','table','read','transaction','lifetime-maintenance']:
    fixture=read('fixtures/'+name+'-cases.json')
    require(fixture['status']=='expected_behaviors_not_executed','Fixture behavior execution misrepresented')
    fixture_ids.extend(c['id'] for c in fixture['cases'])
vectors=read('fixtures/wire-vectors.json')
require(len(vectors['vectors'])==9,'Expected 9 literal wire vectors')
wire={}
for v in vectors['vectors']:
    fixture_ids.append(v['id']);payload=(ROOT/v['file']).read_bytes();wire[v['id']]=payload
    require(len(payload)==v['frame_length'],'Literal frame length mismatch')
    if 'domain' in v:
        digest=hashlib.sha256(domain(v['domain'],[payload])).hexdigest()
        require('o1-'+digest==v['object_id'],'Literal physical object hash mismatch')
    else:require(hashlib.sha256(payload).hexdigest()==v['raw_sha256'],'Literal descriptor raw hash mismatch')
    if v['kind']=='byte-node':require(payload[:6]==b'SCCK\x00\x01' and len(payload)<=65600,'Bad literal byte-node framing')
    if v['kind']=='table-page':require(payload[:6]==b'SCCP\x00\x01' and len(payload)<=65536,'Bad literal table-page framing')
require(len(wire['K-large'])==65559 and wire['K-last'][7:15]==u64(65536),'Chunk boundary literal mismatch')
require(hashlib.sha256(b'a'*65536+b'z').hexdigest()==vectors['two_leaf_blob_raw_sha256'],'Two-leaf raw literal hash mismatch')
for v in read('fixtures/continuation-vectors.json')['vectors']:
    fixture_ids.append(v['id']);token=bytes.fromhex(v['token_hex'])
    require(token.startswith(b'SCCC\x00\x01'),'Bad literal continuation header')
    require(hashlib.sha256(domain('scc.continuation.v1',[token[:-32]])).digest()==token[-32:],'Literal continuation checksum mismatch')
require(len(fixture_ids)==len(set(fixture_ids))==67,'Expected 67 unique behavior/literal cases')
checks.append('67 expected-behavior/literal cases align; 9 wire and 2 continuation literal hashes agree')

text=''
for p in ROOT.rglob('*.md'):
    content=p.read_text(encoding='utf-8');text+=content+'\n'
    for target in re.findall(r'\[[^\]]*\]\(([^)]+)\)',content):
        if re.match(r'^(https?://|mailto:|#)',target):continue
        require((p.parent/target.split('#',1)[0]).is_file(),f'Broken local link {p.relative_to(ROOT)} -> {target}')
mentioned=set(re.findall(r'\b(?:Content[A-Z][A-Za-z0-9]*|PreparedContent[A-Z][A-Za-z0-9]*|SealedContent[A-Z][A-Za-z0-9]*)\b',text))
require(not (mentioned-set(types)-set(graph['nodes'])),f'Unregistered API names {sorted(mentioned-set(types)-set(graph["nodes"]))}')
checks.append('All local Markdown links and intended API-name reservations resolve')
programme=read('registers/programme-status.json')
require(programme['full_repository_implementation_ready'] is False and programme['new_runtime_proofs']==0,'Premature readiness/proof claim')
checks.append('Programme keeps full readiness false and native/integration qualification pending')

manifest=ROOT/'SHA256SUMS.txt';require(manifest.is_file(),'Missing SHA256 manifest')
if manifest.is_file():
    listed=set()
    for line in manifest.read_text().splitlines():
        digest,name=line.split('  ',1);listed.add(name);p=ROOT/name
        require(p.is_file(),f'Missing manifest file {name}')
        if p.is_file():require(hashlib.sha256(p.read_bytes()).hexdigest()==digest,f'Packet hash mismatch {name}')
    actual={str(p.relative_to(ROOT)) for p in ROOT.rglob('*') if p.is_file() and p!=manifest}
    require(listed==actual,'SHA256 file-set mismatch')
checks.append('SHA256 manifest covers every packet file except itself')

print(json.dumps({'status':'PASS' if not errors else 'FAIL','checks':checks,'errors':errors,'executed_architecture_proofs':0,
'executed_static_SQL_check':{'database':':memory:','sqlite_checker_version':sqlite3.sqlite_version,'user_data_rows':0},
'not_executed':['Swift/external-consumer compilation','production SCCV/SCCK/SCCP/SCCT codecs',
'JSON Schema engine/metaschema validation','native read/pin/activation behavior','OS-lock and process/crash/power-loss tests','native garbage collection/recovery']},indent=2))
raise SystemExit(1 if errors else 0)
