#!/usr/bin/env python3
"""Static S11 specification QA; no provider, database, TLS or network execution."""
from pathlib import Path
from decimal import Decimal
import json, hashlib, re, zipfile, ipaddress, sys
ROOT=Path(__file__).resolve().parent
def check(x,m):
 if not x:raise AssertionError(m)
def pairs(a):
 d={}
 for k,v in a:
  check(k not in d,'duplicate exact JSON key '+k);d[k]=v
 return d
def constant(v):raise AssertionError('non-JSON constant '+v)
def parse(s):return json.loads(s,parse_float=Decimal,parse_constant=constant,object_pairs_hook=pairs)
def get(s):return parse((ROOT/s).read_text())
for p in ROOT.rglob('*.json'):parse(p.read_text())
requirements=get('registers/requirements.json')['requirements'];rids={x['id'] for x in requirements}
check(len(rids)==len(requirements)==50,'requirements')
for x in requirements:check((ROOT/x['document']).is_file(),'requirement document')
scenarios=get('registers/qualification-scenarios.json')['scenarios']
check(len({x['id'] for x in scenarios})==50,'scenarios')
check({r for x in scenarios for r in x['requirements']}==rids,'scenario requirement coverage')
check(all(x['status']=='planned_not_executed' for x in scenarios),'scenario status')
profiles=get('contracts/provider-profiles.json')['profiles'];pids={x['id'] for x in profiles}
check(len(pids)==len(profiles)==13,'provider profiles')
check(all(x['status']=='specified_source_inspected_runtime_qualification_pending' for x in profiles),'profile status')
cases=get('fixtures/provider-cases.json')['cases'];control=get('fixtures/lifetime-cases.json')['cases']
check(len({x['id'] for x in cases+control})==len(cases+control),'fixture IDs')
check({x['profile'] for x in cases}==pids,'profile fixture coverage')
for x in cases+control:
 check(x['status']=='expected_not_executed','case status')
 check(set(x['requirements'])<=rids,'case requirements')
for x in cases:check(x['outcome'] in ['accept','reject'],'case outcome')
def fixture_json(x,key=''):
 if isinstance(x,dict):
  for k,v in x.items():fixture_json(v,k)
 elif isinstance(x,list):
  for v in x:fixture_json(v,key)
 elif isinstance(x,str) and key in ['value_json','row_json']:parse(x)
 elif isinstance(x,str) and key in ['values_json','rows_json','page_records_json']:parse(x)
for x in cases:fixture_json(x)
network=get('contracts/network-policy-v1.json')
cidrcount=0
for k in ['IPv4_candidate_space','IPv4_default_deny','IPv6_candidate_space','IPv6_default_deny']:
 values=network[k];check(len(values)==len(set(values)),'network duplicate CIDR')
 for s in values:
  n=ipaddress.ip_network(s,strict=True);check(n.version==(4 if k.startswith('IPv4') else 6),'CIDR family');cidrcount+=1
for x in cases:
 s=x['source_fixture']
 if isinstance(s,dict) and 'resolved' in s:
  for a in s['resolved']:ipaddress.ip_address(a)
# Literal expected path ordering has an independent scalar-byte oracle.
for x in cases:
 s=x['source_fixture']
 if isinstance(s,dict) and 'readdir_paths' in s:
  check(sorted(s['readdir_paths'],key=lambda p:p.encode('utf-8'))==x['expected']['ordered_paths'],'expected UTF8 directory order')
limits=get('contracts/provider-limits.json')
def positive(v):
 if isinstance(v,dict):
  for a in v.values():positive(a)
 elif type(v) is int:check(0<v<=2**64-1,'positive bounded limit')
positive(limits)
facts=get('contracts/evidence-facts.json')['facts'];typed=get('contracts/source-fact-types.json');types=typed['types']
check(len({x['kind'] for x in facts})==len(facts)==14,'fact kinds')
check({x['kind'] for x in facts}==set(typed['payloads']),'typed fact coverage')
def field_type(t):
 if t.startswith('nullable(') or t.startswith('list('):
  check(t.endswith(')'),'type wrapper');return field_type(t[t.index('(')+1:-1])
 if t.startswith('enum('):
  check(t.endswith(')') and len(t)>6,'enum type');return
 check(t in types,'unknown wire-field type '+t)
for v in types.values():
 if isinstance(v,dict):
  for t in v.values():field_type(t)
for f in facts:
 check(set(f['required_payload_fields'])==set(typed['payloads'][f['kind']]),'fact payload fields')
 check(f['additional_payload_fields'] is False,'closed fact')
 for t in typed['payloads'][f['kind']].values():field_type(t)
check(typed['storage_binding']['row_profile']=='S09 scc.evidence.v1','S09 evidence binding')
check('peerAddressRevision' in typed['payloads']['networkPeer'],'redacted peer binding')
check('DNSHostnameRevision' in typed['payloads']['TLSValidation'],'redacted host binding')

sources=get('registers/sources.json');baseline=ROOT/sources['baseline']['file']
check(hashlib.sha256(baseline.read_bytes()).hexdigest()==sources['baseline']['sha256'],'baseline hash')
check(sources['baseline']['sha256']=='a7df9c1631c89d4d79af4001831dd4e8165188ff4beb249fbc5a9e35940ab7d5','known S10 identity')
with zipfile.ZipFile(baseline) as z:
 check(z.testzip() is None,'baseline CRC')
 def prior(suffix):
  ns=[n for n in z.namelist() if n==suffix or n.endswith('/'+suffix)]
  check(len(ns)==1,'baseline register '+suffix);return parse(z.read(ns[0]).decode())
 pa=prior('registers/api-ownership.json')['types'];pg=prior('registers/module-graph.json')
api=get('registers/api-ownership.json')['types'];owners={x['type']:x['owner'] for x in api}
check(len(owners)==len(api)==193,'API count/uniqueness')
check(len(api)-len(pa)==29,'API addition count')
for x in pa:check(owners[x['type']]==x['owner'],'prior owner '+x['type'])
graph=get('registers/module-graph.json')
check(graph['products']==pg['products'] and len(graph['products'])==16,'root products')
check(graph['nodes']['ContentCollectionsCore']==pg['nodes']['ContentCollectionsCore'],'Core graph')
check(graph['external_products']['ContentCollectionsCore']==pg['external_products']['ContentCollectionsCore'],'Core JSON-only dependency')
visiting=set();done=set()
def visit(n):
 check(n in graph['nodes'],'unknown target '+n);check(n not in visiting,'dependency cycle')
 if n in done:return
 visiting.add(n)
 for d in graph['nodes'][n]:visit(d)
 visiting.remove(n);done.add(n)
for n in graph['nodes']:visit(n)
for x in api:check(x['owner'] in graph['nodes'],'owner module')
for p in profiles:check(p['owner'] in graph['nodes'],'provider owner')
check('_ContentDigestSupport' in graph['nodes']['ContentCollectionsAcquisition'],'Acquisition digest edge')
check('_ContentDigestSupport' in graph['nodes']['ContentCollectionsStorage'],'Storage digest edge')
check(len(graph['external_products']['ContentCollectionsHTTP'])==4,'HTTP product dependencies')
for x in sources['github']:
 b=(ROOT/x['file']).read_bytes()
 check(hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==x['git_blob'],'source Git blob')
 check(re.fullmatch('[a-f0-9]{40}',x['commit']) is not None and x['commit'] in x['url'],'immutable source commit URL')
backend=get('contracts/backends.json')
check(backend['release_pins_qualified'] is False,'unqualified pins')
for x in backend['backends']:
 check(any(s['repository']==x['repository'] and s['commit']==x['inspected_commit'] for s in sources['github']),'backend evidence '+x['id'])
cross=get('registers/S03-crosswalk.json')['rules']
check({x['prior_requirement'] for x in cross}=={f'S03-R{i:03}' for i in range(1,17)},'S03 crosswalk')
for x in cross:check(set(x['S11_requirements'])<=rids,'crosswalk target')
status=get('registers/programme-status.json')
check(status['full_repository_implementation_ready'] is False and status['new_runtime_proofs']==0,'programme evidence status')
check(next(x for x in status['chapters'] if x['id']=='S11')['status'].startswith('specified_'),'S11 programme status')
for p in ROOT.rglob('*.md'):
 for link in re.findall(r'\[[^\]]*\]\(([^)]+)\)',p.read_text()):
  if re.match(r'^[a-z]+:|^#',link):continue
  check((p.parent/link.split('#')[0]).exists(),'local link '+link)
summary={'status':'passed','date':'2026-10-18','validation_kind':'static_specification_packet_QA','requirements':len(requirements),'planned_unexecuted_scenarios':len(scenarios),'provider_profiles':len(profiles),'expected_unexecuted_provider_cases':len(cases),'expected_unexecuted_lifetime_cases':len(control),'cumulative_API_targets':len(api),'root_products':len(graph['products']),'graph_nodes':len(graph['nodes']),'source_snapshots':len(sources['github']),'typed_source_fact_kinds':len(facts),'canonical_CIDR_entries_checked':cidrcount,'new_runtime_proofs':0,'Swift_native_provider_or_database_tests_executed':False}
if '--write' in sys.argv:
 (ROOT/'validation-result.json').write_text(json.dumps(summary,indent=2)+'\n')
 lines=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(ROOT).as_posix() for p in sorted(ROOT.rglob('*')) if p.is_file() and p.name!='SHA256SUMS.txt']
 (ROOT/'SHA256SUMS.txt').write_text('\n'.join(lines)+'\n')
else:
 check(get('validation-result.json')==summary,'validation summary')
 actual={p.relative_to(ROOT).as_posix() for p in ROOT.rglob('*') if p.is_file() and p.name!='SHA256SUMS.txt'}
 seen=set()
 for line in (ROOT/'SHA256SUMS.txt').read_text().splitlines():
  h,n=line.split('  ',1);check(n not in seen,'duplicate checksum');seen.add(n)
  check(hashlib.sha256((ROOT/n).read_bytes()).hexdigest()==h,'checksum '+n)
 check(actual==seen,'checksum coverage')
print(json.dumps(summary))

