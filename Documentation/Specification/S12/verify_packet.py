#!/usr/bin/env python3
"""Static packet integrity only; does not qualify Swift or sibling runtime behavior."""
from pathlib import Path
import hashlib, json, re, zipfile

ROOT=Path(__file__).resolve().parent
def get(name):return json.loads((ROOT/name).read_text())
def need(ok,why):
    if not ok:raise AssertionError(why)
def unique(rows,key):
    values=[x[key] for x in rows];need(len(values)==len(set(values)),f'duplicate {key}')

sources=get('registers/sources.json')
base=sources['baseline'];previous=ROOT/base['file']
need(hashlib.sha256(previous.read_bytes()).hexdigest()==base['sha256'],'inherited S11 bytes changed')
with zipfile.ZipFile(previous) as z:
    name=next(n for n in z.namelist() if n.endswith('/registers/api-ownership.json'))
    prior_api=json.loads(z.read(name))['types']
    name=next(n for n in z.namelist() if n.endswith('/registers/module-graph.json'))
    prior_graph=json.loads(z.read(name))

requirements=get('registers/requirements.json')['requirements']
scenarios=get('registers/qualification-scenarios.json')['scenarios']
cases=get('fixtures/consumer-cases.json')['cases']
for rows in [requirements,scenarios,cases]:unique(rows,'id')
need(len(requirements)==42 and len(scenarios)==42 and len(cases)==102,'scenario cardinality')
req_ids={x['id'] for x in requirements};case_ids={x['id'] for x in cases}
for r in requirements:need((ROOT/r['document']).is_file(),r['document'])
for s in scenarios:
    need(s['requirement'] in req_ids and s['fixtures'],'orphan qualification scenario')
    need(set(s['fixtures'])<=case_ids,'unknown fixture')
    need(s['status']=='planned_not_executed','runtime claim in planned checks')
for c in cases:
    need(c['requirement'] in req_ids and c['input'] and c['expected'],'incomplete expected case')
    need(c['execution']=='expected_not_executed','runtime claim in fixture')
need({c['requirement'] for c in cases}==req_ids,'requirement without expected fixture')

api=get('registers/api-ownership.json')['types'];unique(api,'type')
owners={x['type']:x for x in api}
for old in prior_api:need(owners[old['type']]==old,'inherited API entry changed: '+old['type'])
need(len(prior_api)==193 and len(api)==213,'cumulative API cardinality')
need(owners['ContentPublicationPlanner']['owner']=='ContentCollectionsCompiler','publication stage owner')
need(owners['ContentPublicationPreparer']['owner']=='ContentCollectionsStorage','publication read owner')
graph=get('registers/module-graph.json')
need(graph['nodes']==prior_graph['nodes'],'root target dependency graph changed')
need(graph['products']==prior_graph['products'],'root products changed')
need(len(graph['nodes'])==26 and len(graph['products'])==16,'root graph cardinality')
need(set(graph['forbidden_root_dependencies'])=={'Swift-Liquid','Vapor','Swift-Liquid-Vapor'},'root dependency isolation')
done=set();active=set()
def visit(n):
    need(n not in active,'target cycle')
    if n in done:return
    active.add(n)
    for d in graph['nodes'][n]:
        need(d in graph['nodes'],'unresolved root node');visit(d)
    active.remove(n);done.add(n)
for n in graph['nodes']:visit(n)

unique(sources['github'],'file')
for s in sources['github']:
    b=(ROOT/s['file']).read_bytes()
    blob=hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
    need(blob==s['git_blob'],'source blob mismatch: '+s['file'])
    need('/blob/'+s['commit']+'/' in s['url'],'mutable source reference')
need(len(sources['github'])==34,'source cardinality')
source_paths={(s['repository'],s['path']) for s in sources['github']}
api_map=get('contracts/sibling-api-map.json')['entries']
for e in api_map:
    if e['status']=='actual_public_source_inspected':need((e['repository'],e['path']) in source_paths,'API source absent')
refs=get('evidence/observed-refs.json')
need(refs['vapor']['http_status']==404 and not refs['liquid_tree']['system_public_api_observed'],'sibling unavailable finding')
need(refs['read_only'] and not refs['release_dependency_lock'],'source inspection scope')

profiles=get('contracts/liquid-profiles-v1.json')['profiles']
need(len(profiles)==2,'profile inventory')
rich=next(x for x in profiles if x['id']=='closed-system-v1')
need(not rich['availableAtInspectedPin'] and rich['fallback'] is None and rich['requiredForFullScope'],'rich fallback/gate contradiction')
vis=get('contracts/descriptor-visibility-v1.json')
need(vis['default']=='none' and len(vis['allowedFields'])==7,'descriptor allowlist')
limits=get('contracts/exposure-limits-v1.json')
need(all(isinstance(x,int) and x>0 for x in limits['limits'].values()),'nonfinite default')
need(limits['numericPublicCallCaps']['conservativeOuterDebit']==8192,'unreported conversion debit')
template=get('contracts/template-host-v1.json')
need(not template['preflight']['inspectorIsContextProof'],'false context proof')
need(template['engine']['customFilters']==[] and template['engine']['strictFilters'],'host callback/filter policy')
pub=get('contracts/publication-map-v1.json')
need(pub['s09Evidence']['rowProfile']=='scc.evidence.v1' and pub['s09Evidence']['category']=='resource','S09 map binding')
need(pub['maximumEntries']==limits['limits']['resourceMapEntries'],'map limit mismatch')
route=get('contracts/resource-publication-v1.json')
need(route['planningOrder'].index('plan immutable publication map')<route['planningOrder'].index('qualify dependent representations')<route['planningOrder'].index('seal map/evidence/representation closure'),'map dependency cycle')
need(route['methods']==['GET','HEAD'] and len(route['media'])==7,'resource profile inventory')
for c in cases:
    if c['profile']=='html-text-v1' and 'sourceText' in c['input']:
        escaped=''.join({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}.get(x,x) for x in c['input']['sourceText'])
        need(c['expected']['qualifiedPayload']==escaped==c['expected']['emittedPayload'],'S07 exact-once vector transcription')
status=get('registers/programme-status.json')
need(not status['full_repository_implementation_ready'] and status['new_runtime_proofs']==0,'false implementation readiness')

# Verify manifests when present; the first packaging pass creates them after this check.
manifest=ROOT/'SHA256SUMS.txt'
if manifest.exists():
    listed=set()
    for line in manifest.read_text().splitlines():
        digest,name=line.split('  ',1);listed.add(name)
        need(hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest,'checksum mismatch '+name)
    actual={str(x.relative_to(ROOT)) for x in ROOT.rglob('*') if x.is_file() and x!=manifest}
    need(listed==actual,'checksum inventory mismatch')
print(json.dumps({'result':'passed','validationKind':'static_packet_consistency_only','requirements':len(requirements),'plannedQualifications':len(scenarios),'expectedCases':len(cases),'cumulativeAPITypes':len(api),'newAPITargets':20,'rootProducts':16,'rootTargets':26,'sourceSnapshots':len(sources['github']),'requiredRichLiquidProfile':'blocked_missing_public_contract','VaporSource':'unavailable_at_expected_remote','SwiftBuildOrRuntimeExecuted':False,'newRuntimeProofs':0},indent=2))
