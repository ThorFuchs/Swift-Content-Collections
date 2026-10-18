#!/usr/bin/env python3
"""Static specification packet QA. Does not execute Swift or native parsers."""
from pathlib import Path
from decimal import Decimal
import json, hashlib, re, sys, zipfile

ROOT=Path(__file__).resolve().parent
def check(ok,message):
 if not ok:raise AssertionError(message)
def pairs(items):
 d={}
 for k,v in items:
  check(k not in d,'duplicate exact JSON key: '+k);d[k]=v
 return d
def invalid_constant(x):raise AssertionError('non-JSON constant: '+x)
def parse(s):return json.loads(s,parse_float=Decimal,object_pairs_hook=pairs,parse_constant=invalid_constant)
def get(n):return parse((ROOT/n).read_text())
for p in ROOT.rglob('*.json'):parse(p.read_text())
requirements=get('registers/requirements.json')['requirements'];rids={x['id'] for x in requirements}
check(len(rids)==42==len(requirements),'requirement identity/count')
for x in requirements:check((ROOT/x['document']).is_file(),x['document'])
scenarios=get('registers/qualification-scenarios.json')['scenarios']
check(len({x['id'] for x in scenarios})==42,'scenario IDs')
check(all(x['status']=='planned_not_executed' for x in scenarios),'unexecuted status')
check({r for x in scenarios for r in x['requirements']}==rids,'requirement/scenario coverage')
profiles=get('contracts/format-profiles.json')['profiles'];pids={p['id'] for p in profiles}
check(len(pids)==20==len(profiles),'profile identity/count')
limits=get('contracts/profile-limits.json')
for p in profiles:
 check(p['status']=='specified_not_runtime_qualified','profile status')
 check(all(g in limits for g in p['limit_groups']),'limit group')
def finite(x):
 if isinstance(x,dict):
  for v in x.values():finite(v)
 elif isinstance(x,(list,tuple)):
  for v in x:finite(v)
 elif type(x) is int:check(0<x<=2**64-1,'positive bounded profile limit')
finite(limits)
cases=get('fixtures/format-cases.json')['cases'];controls=get('fixtures/lifecycle-cases.json')['cases']
check(len({c['id'] for c in cases+controls})==len(cases+controls),'fixture IDs')
check({c['profile'] for c in cases}==pids,'all profiles have expected cases')
for c in cases+controls:
 check(c['status']=='expected_not_executed','fixture status')
 check(set(c['requirements'])<=rids,'fixture requirement reference')
for c in cases:
 check(c['outcome'] in ['accept','reject'],'outcome')
 check(c['profile'] in pids,'profile reference')
 if 'input_hex' in c:bytes.fromhex(c['input_hex'])
 if c['outcome']=='accept':
  e=c['expected']
  for k in ['json_output','metadata_json']:
   if k in e:parse(e[k])
  for k in ['element_json','record_json','document_json']:
   if k in e:
    for s in e[k]:parse(s)
 else:check(bool(c['error_category']),'rejection category')

# Validate the XML expected outputs with the schema keywords used in this packet.
schema=get('contracts/xml-tree-v1.schema.json')
def valid(value,s):
 if '$ref' in s:
  name=s['$ref'].removeprefix('#/$defs/');return valid(value,schema['$defs'][name])
 if 'oneOf' in s:
  n=0
  for a in s['oneOf']:
   try:valid(value,a);n+=1
   except AssertionError:pass
  check(n==1,'XML oneOf');return
 if 'const' in s:check(value==s['const'],'XML const')
 typ=s.get('type')
 if typ=='object':
  check(isinstance(value,dict),'XML object')
  check(set(s.get('required',[]))<=set(value),'XML required')
  if s.get('additionalProperties') is False:check(set(value)<=set(s['properties']),'XML closed fields')
  for k,v in value.items():valid(v,s['properties'][k])
 elif typ=='array':
  check(isinstance(value,list),'XML array')
  for x in value:valid(x,s['items'])
 elif typ=='string':check(isinstance(value,str) and len(value)>=s.get('minLength',0),'XML string')
def xml_semantics(v):
 if v['type']=='element':
  attrs=v['attributes'];keys=[(a['name']['uri'].encode(),a['name']['local'].encode()) for a in attrs]
  check(keys==sorted(set(keys)),'XML attribute order/uniqueness')
  ns=[x['prefix'].encode() for x in v['namespaces']]
  check(ns==sorted(set(ns)),'XML namespace order/uniqueness')
  lasttext=False
  for c in v['children']:
   check(not(lasttext and c['type']=='text'),'XML adjacent text coalescing')
   lasttext=c['type']=='text';xml_semantics(c)
xml_count=0
for c in cases:
 if c['profile']=='xml-tree-v1' and c['outcome']=='accept':
  v=parse(c['expected']['json_output']);valid(v,schema)
  check(sum(x['type']=='element' for x in v['children'])==1,'XML root count')
  check(all(x['type']!='text' for x in v['children']),'XML top-level text')
  for x in v['children']:xml_semantics(x)
  xml_count+=1

src=get('registers/sources.json');baseline=ROOT/src['baseline']['file']
check(hashlib.sha256(baseline.read_bytes()).hexdigest()==src['baseline']['sha256'],'embedded S09 SHA')
check(src['baseline']['sha256']=='8a363c0ac69d9d56b9b5531ff57e2f010fe5b7bede6aee70d565dcc1235798df','known baseline')
with zipfile.ZipFile(baseline) as z:
 check(z.testzip() is None,'embedded baseline CRC')
 def old(suffix):
  names=[n for n in z.namelist() if n.endswith('/'+suffix) or n==suffix]
  check(len(names)==1,'baseline path '+suffix);return parse(z.read(names[0]).decode())
 priorapi=old('registers/api-ownership.json')['types'];priorgraph=old('registers/module-graph.json')
api=get('registers/api-ownership.json')['types'];apis={x['type']:x for x in api}
check(len(apis)==len(api)==164,'cumulative API identity/count')
for x in priorapi:check(apis[x['type']]['owner']==x['owner'],'prior API owner')
graph=get('registers/module-graph.json')
check(graph['products']==priorgraph['products'] and len(graph['products'])==16,'root products')
check(graph['nodes']['ContentCollectionsCore']==priorgraph['nodes']['ContentCollectionsCore'],'Core internal graph')
check(graph['external_products']['ContentCollectionsCore']==priorgraph['external_products']['ContentCollectionsCore'],'Core JSON-only')
visiting=set();done=set()
def visit(n):
 check(n in graph['nodes'],'unknown graph node '+n)
 check(n not in visiting,'graph cycle '+n)
 if n in done:return
 visiting.add(n)
 for x in graph['nodes'][n]:visit(x)
 visiting.remove(n);done.add(n)
for n in graph['nodes']:visit(n)
for p in graph['products']:check(p['target'] in graph['nodes'],'product target')
for x in api:check(x['owner'] in graph['nodes'],'API owner module')
check(graph['nodes']['_ContentHTMLSupport']==['ContentCollectionsCore','_ContentURLSupport','CContentHTML'],'HTML edge')
for x in src['github']:
 b=(ROOT/x['file']).read_bytes()
 check(hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==x['git_blob'],'Git blob '+x['file'])
 check(re.fullmatch('[a-f0-9]{40}',x['commit']) is not None,'source commit')
 check(x['commit'] in x['url'],'immutable source URL')
backends=get('contracts/backends.json')
check(len({x['id'] for x in backends['backends']})==7,'selected backends')
check(backends['release_pins_qualified'] is False,'pins not falsely qualified')
for x in backends['backends']:
 check(any(s['repository']==x['repository'] and s['commit']==x['inspected_commit'] for s in src['github']),'backend source evidence')
cross=get('registers/S07-crosswalk.json')['rules']
check({x['prior_requirement'] for x in cross}=={f'S07-R{i:03}' for i in range(1,17)},'S07 crosswalk complete')
for x in cross:check(set(x['S10_requirements'])<=rids,'crosswalk target')
status=get('registers/programme-status.json')
check(status['full_repository_implementation_ready'] is False and status['new_runtime_proofs']==0,'programme evidence status')
check(next(x for x in status['chapters'] if x['id']=='S10')['status'].startswith('specified_'),'S10 programme')
for p in ROOT.rglob('*.md'):
 for link in re.findall(r'\[[^\]]*\]\(([^)]+)\)',p.read_text()):
  if re.match(r'^[a-z]+:|^#',link):continue
  check((p.parent/link.split('#')[0]).exists(),'local link '+str(p)+': '+link)
summary={'status':'passed','date':'2026-10-18','validation_kind':'static_specification_packet_QA','requirements':len(requirements),'planned_unexecuted_scenarios':len(scenarios),'profiles':len(profiles),'expected_unexecuted_format_cases':len(cases),'expected_unexecuted_lifecycle_cases':len(controls),'cumulative_API_targets':len(api),'root_products':len(graph['products']),'graph_nodes':len(graph['nodes']),'source_snapshots':len(src['github']),'XML_expected_shapes_checked':xml_count,'new_runtime_proofs':0,'Swift_or_native_adapter_tests_executed':False}
if '--write' in sys.argv:
 (ROOT/'validation-result.json').write_text(json.dumps(summary,indent=2)+'\n')
 lines=[]
 for p in sorted(ROOT.rglob('*')):
  if p.is_file() and p.name!='SHA256SUMS.txt':lines.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(ROOT).as_posix())
 (ROOT/'SHA256SUMS.txt').write_text('\n'.join(lines)+'\n')
else:
 check(get('validation-result.json')==summary,'stored validation summary')
 found=set()
 for line in (ROOT/'SHA256SUMS.txt').read_text().splitlines():
  digest,name=line.split('  ',1);check(name not in found,'duplicate checksum');found.add(name)
  check(hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest,'checksum '+name)
 actual={p.relative_to(ROOT).as_posix() for p in ROOT.rglob('*') if p.is_file() and p.name!='SHA256SUMS.txt'}
 check(actual==found,'checksum coverage')
print(json.dumps(summary))

