#!/usr/bin/env python3
"""Static contract packet QA only. Does not execute a standards validator or Swift."""
from pathlib import Path
import json,hashlib,zipfile,io,re,struct,base64
R=Path(__file__).resolve().parent
def need(x,why):
    if not x:raise AssertionError(why)
def pairs(p):
    d={}
    for k,v in p:
        need(k not in d,'duplicate exact key in packet JSON: '+k);d[k]=v
    return d
def get(n):return json.loads((R/n).read_text(),object_pairs_hook=pairs)
def unique(rows,key):need(len(rows)==len({r[key] for r in rows}),'duplicate '+key)
def zget(z,suffix):
    names=[n for n in z.namelist() if n.endswith('/'+suffix)];need(len(names)==1,'inherited archive lookup '+suffix);return z.read(names[0])
sources=get('registers/sources.json');old=R/sources['baseline']['file']
need(hashlib.sha256(old.read_bytes()).hexdigest()==sources['baseline']['sha256'],'S12 changed')
with zipfile.ZipFile(old) as z:
    prior_api=json.loads(zget(z,'registers/api-ownership.json'))['types']
    prior_graph=json.loads(zget(z,'registers/module-graph.json'))
    old_exposure=json.loads(zget(z,'contracts/exposure-limits-v1.json'))
    s11_bytes=z.read(next(n for n in z.namelist() if n.endswith('S11-Specification-v0.1-2026-10-18.zip')))
with zipfile.ZipFile(io.BytesIO(s11_bytes)) as z:
    providers=json.loads(zget(z,'contracts/provider-profiles.json'))['profiles']
    old_provider_limits=json.loads(zget(z,'contracts/provider-limits.json'))
    s10_bytes=z.read(next(n for n in z.namelist() if n.endswith('S10-Specification-v0.1-2026-10-18.zip')))
with zipfile.ZipFile(io.BytesIO(s10_bytes)) as z:old_format_limits=json.loads(zget(z,'contracts/profile-limits.json'))

requirements=get('registers/requirements.json')['requirements'];scenarios=get('registers/qualification-scenarios.json')['scenarios'];cases=get('fixtures/behavior-cases.json')['cases']
for rows in [requirements,scenarios,cases]:unique(rows,'id')
need(len(requirements)==60 and len(scenarios)==60 and len(cases)==150,'cardinalities')
ids={r['id'] for r in requirements};case_ids={c['id'] for c in cases}
for r in requirements:need((R/r['document']).is_file(),'missing requirement document')
for c in cases:
    need(c['requirement'] in ids and c['input'] and c['expected'],'invalid fixture')
    need(c['execution']=='expected_not_executed','fixture claims runtime')
for q in scenarios:
    need(q['requirement'] in ids and q['fixtures'] and set(q['fixtures'])<=case_ids,'orphan qualification')
    need(q['status']=='planned_not_executed','qualification claims runtime')
need({c['requirement'] for c in cases}==ids,'uncovered requirement')

# Schema-reference integrity, not a schema validation implementation.
schemafiles=sorted((R/'contracts').glob('*.schema.json'));need(len(schemafiles)==11,'schema inventory')
schema_ids=[]
def check_schema(v,root):
    if isinstance(v,dict):
        if '$ref' in v:
            ref=v['$ref'];need(ref.startswith('#/'),'unregistered external schema reference')
            target=root
            for token in ref[2:].split('/'):
                token=token.replace('~1','/').replace('~0','~');need(isinstance(target,dict) and token in target,'dangling schema reference '+ref);target=target[token]
        if v.get('type')=='object':need(v.get('additionalProperties') is False,'open controlled object schema')
        for child in v.values():check_schema(child,root)
    elif isinstance(v,list):
        for child in v:check_schema(child,root)
for f in schemafiles:
    v=get(str(f.relative_to(R)));need(v['$schema']=='https://json-schema.org/draft/2020-12/schema','schema dialect');schema_ids.append(v['$id']);check_schema(v,v)
need(len(schema_ids)==len(set(schema_ids)),'duplicate schema URI')
auth=get('contracts/authored-plan-v1.schema.json')
need(len(auth['$defs']['decoder']['oneOf'])==12,'decoder roster')
provider_profiles={b['properties']['profile']['const'] for b in auth['$defs']['provider']['oneOf']}
need(provider_profiles=={p['id'] for p in providers},'provider roster delta')
samples=get('fixtures/schema-samples.json')['samples'];need(len(samples)==20,'schema sample count')
for s in samples:
    need((R/s['schema']).is_file() and (R/s['file']).is_file(),'missing sample/schema')
    get(s['file']);need(s['execution']=='expected_not_executed','schema sample claims native conformance')

api=get('registers/api-ownership.json')['types'];unique(api,'type');byname={x['type']:x for x in api}
for row in prior_api:need(byname[row['type']]==row,'prior API entry changed')
need(len(prior_api)==213 and len(api)==228,'API counts')
need(byname['ContentExporter']['owner']=='ContentCollectionsStorage','export ownership')
graph=get('registers/module-graph.json')
need(graph['nodes']==prior_graph['nodes'] and graph['products']==prior_graph['products'],'root graph changed')
need(len(graph['nodes'])==26 and len(graph['products'])==16,'root cardinalities')
done=set();active=set()
def visit(n):
    need(n not in active,'dependency cycle')
    if n in done:return
    active.add(n)
    for d in graph['nodes'][n]:need(d in graph['nodes'],'unknown dependency');visit(d)
    active.remove(n);done.add(n)
for n in graph['nodes']:visit(n)
need('ContentCollectionsCompiler' not in graph['nodes']['ContentCollectionsStorage'],'export depends on compiler')
need(graph['forbidden_root_dependencies']==prior_graph['forbidden_root_dependencies'],'renderer root isolation')

unique(sources['github'],'file');need(len(sources['github'])==13,'snapshot count')
for s in sources['github']:
    b=(R/s['file']).read_bytes();need(hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==s['git_blob'],'source blob mismatch')
    need('/blob/'+s['commit']+'/' in s['url'],'mutable source reference')
    need(s['commit']=='1a0306d076a08c8c43281f91412a11cd744ff3f6','incoherent current source pin')
pkg=(R/'evidence/github/ThorFuchs--Swift-JSON/Package.swift').read_text()
need('.library(name: "JSONTransform"' not in pkg,'refresh transform gate')
for file,symbols in {
 'Sources/JSON/Codec/JSONWriter.swift':['public struct JSONWriter','public func writeWithReport'],
 'Sources/JSON/Value/JSONEntryPoints.swift':['public static func parse'],
 'Sources/JSONSchema/Compilation/CompiledJSONSchema.swift':['public func validate'],
}.items():
    s=(R/'evidence/github/ThorFuchs--Swift-JSON'/file).read_text()
    need(all(x in s for x in symbols),'actual public route absent')

sections=get('contracts/canonical-sections-v1.json');need(len(sections['sections'])==11,'logical sections')
unique(sections['sections'],'name')
ad=get('contracts/admitted-plan-v1.schema.json')
branches=ad['properties']['sections']['items']['oneOf'];need(len(branches)==11,'admitted payload branches')
for branch in branches:
    need(branch['properties']['payload'] is not True,'untyped required section payload')
need('originBindings' in ad['$defs']['source']['required'],'canonical defaults not expanded')
need('dependencies' in ad['$defs']['materialization']['required'],'canonical dependency defaults')
need(sections['s09']['policyFamilies']==['generation','activation','retention','budgets'],'S09 policy enum changed')
defaults=get('contracts/inherited-defaults-snapshot.json')['defaults']
need(defaults['formats']==old_format_limits and defaults['providers']==old_provider_limits and defaults['exposure']==old_exposure,'inherited defaults changed')
limits=get('contracts/authoring-cli-export-limits-v1.json')['limits'];need(all(isinstance(v,int) and v>0 for v in limits.values()),'nonfinite local defaults')
semchecks=get('contracts/semantic-admission-checks-v1.json')['checks'];unique(semchecks,'id');need(len(semchecks)==40,'semantic-check inventory')

commands=get('contracts/cli-commands-v1.json')['commandOptions'];unique(commands,'command');need(len(commands)==11,'command count')
for c in commands:need(not set(c['requiredOptions']) & set(c['optionalOptions']),'option conflict')
prepare=next(c for c in commands if c['command']=='prepare');need('operation-file' in prepare['requiredOptions'],'prepare missing mutation identity')
codes=get('contracts/cli-exit-codes-v1.json')['codes'];unique(codes,'code');need({x['code'] for x in codes}=={0,2,3,4,5,6,7,8,9,10,130,143},'exit inventory')
vectors=get('fixtures/byte-vectors.json')['vectors'];need(len(vectors)==8,'byte vector inventory')
for v in vectors:
    raw=(R/v['file']).read_bytes();need(raw==v['utf8'].encode()==bytes.fromhex(v['hex']),'byte vector transcription')
    need(hashlib.sha256(raw).hexdigest()==v['sha256'],'byte vector checksum')
wire=get('fixtures/canonical-order-vectors.json')['vectors'];need(len(wire)==2,'canonical vector inventory')
for v in wire:
    b=bytes.fromhex(v['SCCVHex']);frame=bytes.fromhex(v['domainFrameHex']);need(b.startswith(b'SCCV\0\1') and frame.startswith(b'SCCD\0\1'),'S08 vector framing')
    need(v['hash']=='r1-'+hashlib.sha256(frame).hexdigest(),'domain vector digest')
need(wire[0]['SCCVHex']!=wire[1]['SCCVHex'],'metadata/content distinction lost')
need(base64.urlsafe_b64encode(b'\xff').decode().rstrip('=')=='_w','base64url transcription')
status=get('registers/programme-status.json');need(not status['full_repository_implementation_ready'] and status['new_runtime_proofs']==0,'false readiness/runtime claim')
for f in R.glob('contracts/*.json'):get(str(f.relative_to(R)))

manifest=R/'SHA256SUMS.txt'
if manifest.exists():
    names=set()
    for line in manifest.read_text().splitlines():
        digest,name=line.split('  ',1);names.add(name);need(hashlib.sha256((R/name).read_bytes()).hexdigest()==digest,'checksum mismatch '+name)
    actual={str(f.relative_to(R)) for f in R.rglob('*') if f.is_file() and f!=manifest};need(names==actual,'checksum inventory mismatch')
print(json.dumps({'result':'passed','validationKind':'static_packet_integrity_and_reference_checks','requirements':60,'plannedQualifications':60,'expectedBehaviorCases':150,'schemaSamplesExpectedOnly':20,'byteVectors':8,'envelopeAndCanonicalNodeSchemas':11,'semanticAdmissionRules':40,'currentGitSourceSnapshots':13,'cumulativeAPITypes':228,'newAPITargets':15,'rootProducts':16,'rootTargets':26,'CLICommands':11,'standardsValidatorExecuted':False,'SwiftOrNativeRuntimeExecuted':False,'newArchitectureRuntimeProofs':0,'fullRepositoryImplementationReady':False},indent=2))
