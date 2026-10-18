#!/usr/bin/env python3
"""Static specification integrity only; no general schema or Swift/native execution."""
from pathlib import Path
import json,hashlib,zipfile,io,re
R=Path(__file__).resolve().parent
def need(v,why):
    if not v:raise AssertionError(why)
def pairs(items):
    out={}
    for k,v in items:need(k not in out,'duplicate JSON key '+k);out[k]=v
    return out
def decode(b):return json.loads(b,object_pairs_hook=pairs)
def get(n):return decode((R/n).read_bytes())
def unique(rows,k):need(len(rows)==len({r[k] for r in rows}),'duplicate '+k)
def zget(z,n):
    matches=[p for p in z.namelist() if p.endswith('/'+n)]
    need(len(matches)==1,'archive member '+n);return z.read(matches[0])

# Verify every active JSON, but do not mistake a Python parse for standards validation.
json_files=sorted(p for p in R.rglob('*.json') if 'evidence' not in p.relative_to(R).parts)
for p in json_files:decode(p.read_bytes())
sources=get('registers/sources.json');base=(R/sources['baseline']['file']).read_bytes()
need(hashlib.sha256(base).hexdigest()==sources['baseline']['sha256']=='80ab8c4592174b6e4c140dd7ff1ed871362301718c699b9ff1793ec612197fdb','inherited S13 changed')
with zipfile.ZipFile(io.BytesIO(base)) as z:
    prior_api=decode(zget(z,'registers/api-ownership.json'))['types'];prior_graph=decode(zget(z,'registers/module-graph.json'))
    prior_defaults=decode(zget(z,'contracts/inherited-defaults-snapshot.json'))['defaults']
    prior_s13=decode(zget(z,'contracts/authoring-cli-export-limits-v1.json'))
    prior_programme=decode(zget(z,'registers/programme-status.json'))
    for name in ['S13-AUTHORING.md','S13-CANONICAL-PLAN.md']:
        before=zget(z,'specification/'+name).decode();expected='\n'.join(line[1:] if line.startswith('+') else line for line in before.splitlines())+'\n'
        need((R/'reconciled'/name).read_text()==expected,'editorial copy has semantic delta')
    s12=zget(z,'evidence/Swift-Content-Collections-S12-Specification-v0.1-2026-10-18.zip')
need(hashlib.sha256(s12).hexdigest()=='a36f3e06717e430e9b58274e58b3bc5caf65ef58ed4026bcd3cab6eaf3bb9041','recursive S12 identity')

req=get('registers/requirements.json')['requirements'];qs=get('registers/qualification-scenarios.json')['scenarios'];cases=get('fixtures/behavior-cases.json')['cases']
need((len(req),len(qs),len(cases))==(64,64,144),'requirement/fixture counts')
for a in [req,qs,cases]:unique(a,'id')
rids={r['id'] for r in req};cids={c['id'] for c in cases}
for r in req:need((R/r['document']).is_file(),'missing requirement doc')
for c in cases:need(c['requirement'] in rids and c['input'] and c['expected'] and c['execution']=='expected_not_executed','invalid or falsely executed case')
for q in qs:need(q['requirement'] in rids and set(q['fixtures'])<=cids and q['fixtures'] and q['status']=='planned_not_executed','qualification reference/status')
need({c['requirement'] for c in cases}==rids=={q['requirement'] for q in qs},'uncovered requirement')
for row in get('registers/inherited-crosswalk.json')['obligations']:need((R/row['document']).is_file(),'missing crosswalk doc')

api=get('registers/api-ownership.json')['types'];unique(api,'type');byname={x['type']:x for x in api}
need(len(api)==239 and len(prior_api)==228,'API counts')
for row in prior_api:need(byname[row['type']]==row,'prior ownership row changed')
need(all(x['owner']=='ContentCollectionsCore' for x in api if x['type'] not in {a['type'] for a in prior_api}),'new owner outside Core')
graph=get('registers/module-graph.json');need(graph==prior_graph,'root module graph changed');need(len(graph['nodes'])==26 and len(graph['products'])==16,'root counts')
done=set();active=set()
def visit(n):
    need(n not in active,'dependency cycle')
    if n in done:return
    active.add(n)
    for d in graph['nodes'][n]:need(d in graph['nodes'],'unknown edge');visit(d)
    active.remove(n);done.add(n)
for n in graph['nodes']:visit(n)
need('ContentCollectionsCompiler' not in graph['nodes']['ContentCollectionsStorage'],'Storage to Compiler edge')
programme=get('registers/programme-status.json');need(programme['full_repository_implementation_ready'] is False,'false full readiness')
for old in prior_programme['chapters']:
    new=next(c for c in programme['chapters'] if c['id']==old['id'])
    if old['id']!='S14':need(new==old,'unrelated programme chapter changed')

unique(sources['github'],'file');need(len(sources['github'])==22,'source count')
for s in sources['github']:
    b=(R/s['file']).read_bytes();need(hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==s['git_blob'],'Git blob mismatch')
    need('/'+s['commit']+'/' in s['url'],'mutable source URL')
    if s['path'].endswith(('JSONWorkMeter.swift','JSONOperationContext.swift')):need(s['visibility']=='internal_evidence_only_not_callable','package API misclassified')
need(sum(s['path']=='LICENSE' for s in sources['github'])==2,'licenses missing')

local=get('contracts/inherited-local-defaults-v1.json');need(local['S10_S11_S12']==prior_defaults and local['S13']==prior_s13,'local default numbers/semantics changed')
metrics=get('contracts/budget-metrics-v1.json')['metrics'];unique(metrics,'name')
cons={m['name'] for m in metrics if m['kind']=='cumulative'};live={m['name'] for m in metrics if m['kind']=='live'}
need(len(cons)==20 and len(live)==7,'metric roster')
limits=get('contracts/operational-defaults-v1.json');need(set(limits['roots'])=={'admit','build','read','hostRequest','export','maintenance','cleanup'},'root policy roster')
for name,p in limits['roots'].items():
    need(set(p['caps'])==cons|live,'missing finite root metric '+name)
    need(all(type(x) is int and 0<=x<2**64-1 for x in p['caps'].values()),'invalid root finite cap')
    need(0<p['deadlineMilliseconds']<=300000,'unbounded root deadline')
need(limits['store']['sqliteMinimumLimitLength']>=262144,'SQL native envelope shrunk')
need(limits['store']['coordinationRecordBytes']==65536 and limits['localCapacities']['physicalTableKeyBytes']==8192,'S09 physical ceiling changed')
need(limits['store']['busyRetries']==limits['store']['busyWaitMilliseconds']==0,'default busy profile drift')
need(limits['store']['requestJournalExpiry'] is False,'journal expiry introduced')
need(limits['service']['semanticLanes']==1 and limits['service']['activeNativeWorkers']==4 and limits['service']['queuedNativeOperations']==4,'scheduling drift')
need(limits['service']['cacheRetainedBytes']<=limits['service']['retainedBytes'],'cache exceeds service retention')
need(all(v is False for v in limits['guarantees'].values()),'unqualified hard guarantee')
for root in ['admit','read','hostRequest','export']:need(limits['roots'][root]['caps']['sources']==0,'source authority escaped root')
need(get('examples/effective-read-policy.json')['caps']==limits['roots']['read']['caps'],'example cap drift')

catalog=get('contracts/error-catalogue-v1.json');codes=catalog['codes'];unique(codes,'code');unique(codes,'messageReference');need(len(codes)==95,'error count')
eligible={c['code'] for c in codes if c['optionalRepresentationDataEligible']};need(eligible=={'representationDataRejected','representationQualificationRejected'},'overbroad optional failure policy')
for c in codes:need(c['defaultCategory'] in catalog['categories'] and c['messageReference']=='scc.error.'+c['code'],'unregistered code/category/message')
schema_files=sorted((R/'contracts').glob('*.schema.json'));need(len(schema_files)==3,'schema count')
def walk_schema(x,root):
    if isinstance(x,dict):
        if '$ref' in x:
            ref=x['$ref'];need(ref.startswith('#/'),'unregistered external schema ref');target=root
            for k in ref[2:].split('/'):
                k=k.replace('~1','/').replace('~0','~');need(k in target,'dangling schema ref');target=target[k]
        if x.get('type')=='object':need(x.get('additionalProperties') is False,'open controlled schema')
        for v in x.values():walk_schema(v,root)
    elif isinstance(x,list):
        for v in x:walk_schema(v,root)
for f in schema_files:
    v=decode(f.read_bytes());need(v['$schema']=='https://json-schema.org/draft/2020-12/schema','schema dialect');walk_schema(v,v)
diag=get('contracts/diagnostic-v1.schema.json');need(set(diag['properties']['code']['enum'])=={c['code'] for c in codes},'diagnostic code roster')
disp=get('contracts/disposition-v1.json')['fields']
for k,vals in disp.items():need(diag['properties']['disposition']['properties'][k]['enum']==vals,'disposition schema drift')
mandatory={'format','phase','code','category','operation','disposition','messageReference'};need(mandatory<=set(diag['required']),'S13 diagnostic members removed')
resource_registry=get('contracts/diagnostic-resource-domains-v1.json')['domains'];unique(resource_registry,'domain')
resource_schema=diag['properties']['resource']['anyOf'][0]['properties']
need(set(resource_schema['domain']['enum'])=={x['domain'] for x in resource_registry},'resource domain schema drift')
need(set(resource_schema['metric']['enum'])=={m for x in resource_registry for m in x['metrics']},'resource metric schema drift')
need(resource_schema['attemptedUsage']['anyOf'][0]['maximum']==2**64-1,'attempted usage UInt64 range lost')
policy=get('contracts/effective-operational-policy-v1.schema.json');need(set(policy['properties']['caps']['required'])==cons|live,'policy schema metric drift')
bridge=get('contracts/sibling-accounting-v1.json');rows=bridge['JSON']['metricMapping'];need(len(rows)==49,'JSON metric map count');unique(rows,'metric')
jsonsrc=next(s for s in sources['github'] if s['path'].endswith('/JSONLimits.swift'));text=(R/jsonsrc['file']).read_text();body=text[text.index('public enum JSONResourceMetric'):text.index('public enum JSONResourceProfile')]
need({x['metric'] for x in rows}==set(re.findall(r'^\s*case\s+(\w+)',body,re.M)),'public metric map incomplete')
need(bridge['numericLegacy']['outerConservativeWorkDebit']==8192,'S12 numeric debit changed')
need(bridge['JSON']['livePeakIsCurrentOutputFootprint'] is False and bridge['JSON']['failureConsumesFullAllowance'] is True,'unsafe report inference')
calls=get('contracts/sibling-call-allowances-v1.json');need(len(calls['profiles'])==7,'call allowance roster')
actual_balanced=[int(x.strip()) for x in re.search(r'case \.balanced: maxima = \[([^]]+)\]',text).group(1).split(',')]
need(list(calls['JSONBaseLimits'])==[x['metric'] for x in rows] and list(calls['JSONBaseLimits'].values())==actual_balanced,'JSON balanced baseline not exact')
need(all(0<x['outerWorkAllowance']<2**64-1 and 0<x['nominalLiveReservationBytes']<2**63-1 for x in calls['profiles']),'unbounded call allowances')
need(bridge['JSON']['publicSchemaReportRoutes']==['JSONSchemaCompiler.compileWithReport','JSONSchemaValidator.validateWithReport'],'actual schema report routes lost')

# Expected arithmetic examples only, deliberately not a shared-ledger implementation.
av=get('fixtures/accounting-vectors.json')['vectors'];need(len(av)==8,'accounting vector count')
for v in av:
    a=v['action']
    if a=='admitAllowance':
        accepted=v['spent']+v['pending']+v['requested']<=v['cap'];need(v['expected']=={'accepted':accepted,'spent':v['spent'],'pending':v['pending']+(v['requested'] if accepted else 0)},'allowance example arithmetic')
    elif a=='settleMeasured':need(v['expected']=={'spent':v['spent']+v['actual'],'pending':v['pending']-v['allowance'],'unusedEscrow':v['allowance']-v['actual']},'settlement example arithmetic')
    elif a=='consumeUnreported':need(v['expected']=={'spent':v['spent']+v['allowance'],'pending':v['pending']-v['allowance']},'full allowance example')
    elif a=='JSONAggregate':need(v['expectedOuterWork']==v['workUnits'],'aggregate example double count')
    elif a=='JSONStreamDelta':need(v['expectedOuterWork']==v['totalWork']-v['previousTotalWork'],'stream example double count')
    elif a=='legacyNumericAttempts':need(v['expectedOuterWork']==v['attempts']*(v['perCallWork']+v['perCallNumeric']),'legacy example')
    elif a=='sameRegionTwoHandles':need(v['expectedLiveBytes']==v['afterOneRelease']==v['regionBytes'] and v['afterLastRelease']==0,'region example')
    else:raise AssertionError('unknown arithmetic example')
ev=get('fixtures/exit-vectors.json')['vectors'];need(len(ev)==8,'exit vector count')
category_exit={'usage':2,'configuration':3,'dependency':3,'authorization':4,'capability':4,'data':5,'resource':6,'cancellation':10,'conflict':9,'integrity':7,'io':7,'internalFailure':7}
for v in ev:
    if 'unknown' in [v['activation'],v['candidate'],v['output']]:actual=8
    elif v['deliveryFailure']:actual=7
    elif v['primaryCategory']=='cancellation' and v['firstCancellationSignal'] in ['SIGINT','SIGTERM']:actual={'SIGINT':130,'SIGTERM':143}[v['firstCancellationSignal']]
    elif v['primaryCategory'] is None:actual=0
    else:actual=category_exit[v['primaryCategory']]
    need(actual==v['expectedExit'],'exit expected-vector inconsistency')
pv=get('fixtures/privacy-vectors.json')['vectors'];need(len(pv)==3,'privacy vector count');code_by={c['code']:c for c in codes}
for v in pv:
    b=(R/v['expectedFile']).read_bytes();need(v['forbiddenCanary'].encode() not in b,'canary in expected safe diagnostic');d=decode(b)
    need(set(d)==set(diag['required']),'expected safe diagnostic field set')
    need(d['messageReference']==code_by[d['code']]['messageReference'] and d['category']==code_by[d['code']]['defaultCategory'],'unsafe expected code/message pairing')
for p in (R/'specification').glob('*.md'):need(not any(line.startswith('+') for line in p.read_text().splitlines()),'editorial plus marker in new prose')
report={'milestone':'S14','status':'static_packet_checks_passed','baseline_sha256':hashlib.sha256(base).hexdigest(),'requirements':64,'planned_qualification_scenarios':64,'expected_behavior_cases':144,'accounting_vectors':8,'exit_vectors':8,'privacy_output_vectors':3,'structural_schemas':3,'exact_GitHub_snapshots':22,'cumulative_API_types':239,'root_products':16,'root_targets':26,'shared_metrics':35,'public_JSON_metrics_mapped':49,'error_codes':95,'runtime_tests_executed':False,'Swift_compilation_executed':False,'standards_schema_validation_executed':False,'full_repository_implementation_ready':False}
(R/'validation-result.json').write_text(json.dumps(report,indent=2)+'\n')
manifest=R/'SHA256SUMS.txt'
if manifest.exists():
    listed={}
    for line in manifest.read_text().splitlines():
        h,n=line.split('  ',1);need(n not in listed,'duplicate manifest file');listed[n]=h
        need((R/n).is_file() and hashlib.sha256((R/n).read_bytes()).hexdigest()==h,'manifest mismatch '+n)
    actual={str(p.relative_to(R)) for p in R.rglob('*') if p.is_file() and p!=manifest}
    need(set(listed)==actual,'manifest does not cover packet')
print(json.dumps(report,indent=2))
