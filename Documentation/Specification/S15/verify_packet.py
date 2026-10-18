#!/usr/bin/env python3
"""Static packet/reference/arithmetic QA; never a Content runtime/schema validator."""
from pathlib import Path
from decimal import Decimal
import json,hashlib,zipfile,io,re,struct,zlib
R=Path(__file__).resolve().parent
def need(x,why):
 if not x:raise AssertionError(why)
def pairs(rows):
 d={}
 for k,v in rows:need(k not in d,'duplicate JSON key '+k);d[k]=v
 return d
def decode(b):return json.loads(b,object_pairs_hook=pairs,parse_float=Decimal)
def get(n):return decode((R/n).read_bytes())
def sha(b):return hashlib.sha256(b).hexdigest()
def unique(rows,key):need(len(rows)==len({r[key] for r in rows}),'duplicate '+key)
def zmember(z,n):
 matches=[x for x in z.namelist() if x.endswith('/'+n)];need(len(matches)==1,'inherited member '+n);return z.read(matches[0])

deliberately_invalid={'fixtures/atlas/UC-08/late-invalid.json'}
for p in R.rglob('*.json'):
 n=str(p.relative_to(R))
 if 'evidence' not in p.relative_to(R).parts and n not in deliberately_invalid:decode(p.read_bytes())
sources=get('registers/sources.json');base=(R/sources['baseline']['file']).read_bytes()
need(sha(base)==sources['baseline']['sha256']=='a9ca34b62cf8ee6399dec4e83faf7e8b0f8d41a02e7c2ef2042cd2c58667665e','S14 evidence changed')
stage_registers={};old_api=None;old_graph=None;archive=base
while archive:
 with zipfile.ZipFile(io.BytesIO(archive)) as z:
  root=z.namelist()[0].split('/')[0];stage=re.search(r'Collections-(.+)-Specification-v0.1',root).group(1)
  need(stage not in stage_registers,'archive chain cycle');stage_registers[stage]={}
  if stage=='S14':old_api=decode(zmember(z,'registers/api-ownership.json'));old_graph=decode(zmember(z,'registers/module-graph.json'))
  for n in ['requirements.json','qualification-scenarios.json','inherited-rules.json']:
   matches=[x for x in z.namelist() if x==root+'/registers/'+n]
   if matches:stage_registers[stage][n]=z.read(matches[0])
  prior=[x for x in z.namelist() if re.match(re.escape(root)+r'/evidence/Swift-Content-Collections-S\d\d(?:-S\d\d)*-Specification-v0\.1-2026-10-18\.zip$',x)]
  need(len(prior)<=1,'ambiguous inherited predecessor');archive=z.read(prior[0]) if prior else None
need(len(stage_registers)==9,'nine inherited milestones')
idx=get('registers/inherited-qualification-index.json');need(idx['counts']=={'requirements':390,'scenarios':422,'foundationalRules':218},'inherited counts')
for key,filename,array in [('requirements','requirements.json','requirements'),('scenarios','qualification-scenarios.json','scenarios'),('foundationalRules','inherited-rules.json','rules')]:
 rows=idx[key];unique(rows,'id');need(len(rows)==idx['counts'][key],'inherited index count')
 for row in rows:
  b=(R/row['register']).read_bytes();need(b==stage_registers[row['milestone']][filename] and sha(b)==row['registerSHA256'],'inherited register changed')
  need(row['id'] in {r['id'] for r in decode(b)[array]},'inherited ID lost');need(row['qualificationState']=='not_executed_by_S15','inherited qualification inflated')

api=get('registers/api-ownership.json');need(api==old_api and len(api['types'])==239,'public API ownership changed')
g=get('registers/module-graph.json');expected_nodes={k:list(v) for k,v in old_graph['nodes'].items()};expected_nodes['CContentMedia']=[];expected_nodes['ContentCollectionsCompiler'].append('CContentMedia')
need(g['nodes']==expected_nodes,'unexpected target graph delta');need(g['products']==old_graph['products'] and len(g['products'])==16 and len(g['nodes'])==27,'root graph count')
for k,v in old_graph.items():
 if k not in ['nodes']:need(g[k]==v,'unrelated graph metadata changed')
done=set();active=set()
def visit(n):
 need(n not in active,'module cycle')
 if n in done:return
 active.add(n)
 for d in g['nodes'][n]:need(d in g['nodes'],'unknown target edge');visit(d)
 active.remove(n);done.add(n)
for n in g['nodes']:visit(n)
need('CContentMedia' not in g['nodes']['ContentCollectionsCore'] and 'ContentCollectionsCompiler' not in g['nodes']['ContentCollectionsStorage'],'private graph isolation')

src=sources['github'];unique(src,'file');need(len(src)==64,'source snapshot count')
for s in src:
 b=(R/s['file']).read_bytes();need(hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==s['git_blob'],'source Git blob mismatch')
 need('/'+s['commit']+'/' in s['url'] and re.fullmatch('[0-9a-f]{40}',s['commit']),'source mutable identity')
 need(s['status']=='source_inspected_not_built','source evidence inflated')
pins=get('contracts/dependency-candidates-v1.json');need(pins['state']=='source_inspected_candidate_set_not_resolved_release_lock','false lock state')
need(len(pins['swift'])==11 and len(pins['native'])==13,'candidate counts');unique(pins['swift'],'repository');unique(pins['native'],'repository')
need(sum(s['kind']=='direct' for s in pins['swift'])==5,'direct package count')
for p in pins['swift']:
 need(p['qualified'] is False,'false Swift pin qualification')
 need(any(s['repository']==p['repository'] and s['commit']==p['commit'] and s['path']=='Package.swift' for s in src),'candidate manifest missing')
for p in pins['native']:
 need(p['qualified'] is False and p['generatedSourceHashes'] is None,'invented generated native qualification')
 need(any(s['repository']==p['repository'] and s['commit']==p['commit'] for s in src),'native source inspection missing')
need(pins['wuffsGeneratedSource']['sha']=='342cb1882a415d25c24779710d89582b2189d3c7' and pins['wuffsGeneratedSource']['size']==3694730,'Wuffs generated leaf identity')
need(pins['SQLiteSourceIdentity']['VERSION']=='3.55.0' and pins['SQLiteSourceIdentity']['generatedAmalgamationSHA256'] is None,'SQLite source/generated conflation')
sqlite_fossil=next(s for s in src if s['repository']=='sqlite/sqlite' and s['path']=='manifest.uuid')
need((R/sqlite_fossil['file']).read_text().strip()==pins['SQLiteSourceIdentity']['FossilManifestUUID'],'SQLite Fossil identity')
version_by={p['repository']:p['version'] for p in pins['swift']}
def semver(x):return tuple(int(i) for i in x.split('.'))
edges=get('contracts/declared-version-constraints-v1.json')['edges'];need(len(edges)==10,'declared constraint roster')
for e in edges:
 need(version_by[e['to']]==e['selectedCandidateVersion'],'constraint candidate drift');v=semver(e['selectedCandidateVersion']);c=e['declaration']
 if '..<' in c:
  lo,hi=c.split('..<');need(semver(lo)<=v<semver(hi),'bounded declared constraint not met')
 else:
  lo=semver(c.split(':')[1]);need(lo<=v and v[0]==lo[0],'minimum/major declared constraint not met')
recon=get('contracts/sibling-reconciliation-v1.json');need(recon['LiquidVapor']['sourceNowAccessible'] is True and recon['LiquidVapor']['compatibleWithNewLiquidCandidateEstablished'] is False,'Vapor gate lost')
need(recon['Liquid']['candidateInspection']!=recon['LiquidVapor']['manifestLiquidPin'],'incompatible distinct Liquid graph collapsed')
jsonmanifest=next(s for s in src if s['repository']=='ThorFuchs/Swift-JSON' and s['path']=='Package.swift')
need(not re.search(r'\.library\s*\(\s*name:\s*"JSONTransform"',(R/jsonmanifest['file']).read_text()),'transform public surface changed:review S04')
need(recon['JSON']['publicTransformProduct'] is False and recon['Liquid']['publicClosedSystemSurface'] is False,'required sibling gate hidden')

req=get('registers/requirements.json')['requirements'];qs=get('registers/qualification-scenarios.json')['scenarios'];cases=get('fixtures/behavior-cases.json')['cases']
need((len(req),len(qs),len(cases))==(48,48,96),'new counts')
for rows in [req,qs,cases]:unique(rows,'id')
rids={r['id'] for r in req};cids={c['id'] for c in cases}
for r in req:need((R/r['document']).is_file(),'missing new chapter')
for c in cases:need(c['requirement'] in rids and c['input'] and c['expected'] and c['execution']=='expected_not_executed','fixture/state wrong')
for q in qs:need(q['requirement'] in rids and set(q['fixtures'])<=cids and q['fixtures'] and q['status']=='planned_not_executed','qualification/state link')
need({c['requirement'] for c in cases}==rids,'uncovered requirement')

atlas=get('fixtures/source-to-seal-atlas.json')['cases'];need(len(atlas)==13,'atlas count');unique(atlas,'id')
# Compare atlas target bytes against the preserved recursive S00 archive, not a mutable reading copy.
archive=base;legacy_targets=None;s10_profiles=None
while archive:
 with zipfile.ZipFile(io.BytesIO(archive)) as z:
  root=z.namelist()[0].split('/')[0]
  if '-S10-Specification-' in root:s10_profiles={p['id'] for p in decode(zmember(z,'contracts/format-profiles.json'))['profiles']}
  if '-S00-S02-Specification-' in root:
   legacy_targets={f'UC-{i:02}':z.read(next(n for n in z.namelist() if '/canonical/F05/' in n and n.endswith(f'/fixtures/e2e/UC-{i:02}-target.json'))) for i in range(1,14)}
  prev=[n for n in z.namelist() if re.match(re.escape(root)+r'/evidence/Swift-Content-Collections-S\d\d(?:-S\d\d)*-Specification-v0\.1-2026-10-18\.zip$',n)];archive=z.read(prev[0]) if prev else None
need(legacy_targets is not None and s10_profiles is not None,'atlas/profile archive lineage')
for c in atlas:
 b=(R/c['expectedTarget']).read_bytes();need(b==legacy_targets[c['id']] and sha(b)==c['expectedTargetSHA256'],'legacy target rewritten')
 need(c['sourceFiles'] and all((R/n).is_file() for n in c['sourceFiles']),'missing atlas original input')
 need((R/c['counterexample']['input']).is_file() and c['counterexample']['trigger'] and c['counterexample']['expected'],'counterexample missing')
 need(set(c['formatProfiles'])<=s10_profiles,'invented source format name')
 need(c['execution']=='planned_not_executed' and c['positiveEvidence'] and c['rootModes'],'atlas execution/authority missing')
 if c['requiresPublicS04ForCompleteCase']:need(c['gate']=='JSONTransform/S04','required atlas S04 gate hidden')
for row in get('fixtures/atlas-inventory.json')['files']:
 b=(R/row['file']).read_bytes();need(len(b)==row['bytes'] and sha(b)==row['sha256'],'atlas source/expected inventory mismatch')
xml=get('fixtures/atlas/UC-13/native-projection.expected.json');need(xml['type']=='document' and xml['children'][0]['name']['local']=='article','native XML projection confused with final target')
need(list(get('fixtures/atlas/UC-04/toml-projection.expected.json'))==['publishedLocalAt','site'],'TOML native order changed')

media=get('contracts/media-qualification-v1.json');need(len(media['media'])==5 and media['qualified'] is False and media['fullOuterDebitOnSuccessOrFailure'] is True,'media profile/gate')
need(media['caps']['width']*media['caps']['height']>media['caps']['pixels'],'distinct width/pixel ceilings lost')
mi=get('fixtures/media/inventory.json');need(len(mi['files'])==18 and mi['PillowVersion']=='12.3.0','binary fixture input count')
need(sha((R/'fixtures/media/generate.py').read_bytes())==mi['generatorSHA256'],'fixture generation provenance')
for x in mi['files']:
 b=(R/'fixtures/media'/x['file']).read_bytes();need(len(b)==x['bytes'] and sha(b)==x['sha256'],'binary fixture bytes changed');need(x['decoderExecution']=='planned_not_executed','fixture encoding misrepresented as decoder test')
png=(R/'fixtures/media/oversize-IHDR.png').read_bytes();need(struct.unpack('>I',png[16:20])[0]==4097 and struct.unpack('>I',png[29:33])[0]==zlib.crc32(png[12:29])&0xffffffff,'oversize PNG fixture construction')

lanes=get('contracts/platform-lanes-v1.json')['lanes'];need(len(lanes)==9,'lane count');unique(lanes,'id');need(all(l['status'] in ['notRun','blocked'] for l in lanes),'unexecuted lane pass')
hooks=get('contracts/fault-hooks-v1.json')['hooks'];need(len(hooks)==32,'hook count');unique(hooks,'id');unique(hooks,'point');need(all(h['mustRecordReachedMarker'] and h['status']=='planned_not_executed' for h in hooks),'unreached/falsely executed hook')
bench=get('contracts/benchmark-workloads-v1.json');need(len(bench['workloads'])==8,'workload count');need(bench['repetition']['independentNativeProcesses']*bench['repetition']['measuredIterationsPerProcess']==35,'benchmark repetition arithmetic')
need(bench['baselineState']=='baselinePending' and bench['syntheticMeasurementsAllowed'] is False,'invented baseline')
need(all(w['sourceByteDigest'] is None and w['generatorRevision'] is None and w['state']=='notRun' and w['variants'] for w in bench['workloads']),'invented workload run identity')
cmd=get('contracts/command-plan-v1.json')['commands'];unique(cmd,'id');need(all(c['argv'] and c['state']=='materialize_in_S16_then_execute_during_implementation' for c in cmd),'commands falsely executed')
need(get('contracts/evidence-limits-v1.json')['argvUTF8Bytes']==65536,'argument evidence bound')

schemas=list((R/'contracts').glob('*.schema.json'));need(len(schemas)==2,'controlled schema roster')
def walk(v,root):
 if isinstance(v,dict):
  if '$ref' in v:
   ref=v['$ref'];need(ref.startswith('#/'),'unregistered external schema ref');target=root
   for k in ref[2:].split('/'):
    k=k.replace('~1','/').replace('~0','~');need(k in target,'dangling schema ref');target=target[k]
  if v.get('type')=='object':need(v.get('additionalProperties') is False,'open controlled evidence object')
  for x in v.values():walk(x,root)
 elif isinstance(v,list):
  for x in v:walk(x,root)
for f in schemas:
 v=decode(f.read_bytes());need(v['$schema']=='https://json-schema.org/draft/2020-12/schema','schema dialect');walk(v,v)
checkschema=get('contracts/check-record-v1.schema.json');need(set(checkschema['properties']['lane']['enum'])=={l['id'] for l in lanes},'schema/lane mismatch')
blocked=get('examples/blocked-check-record.json');invalid=get('fixtures/invalid-passed-record.json')
need(set(blocked)==set(checkschema['required']) and blocked['status']=='blocked' and blocked['exitCode'] is None and blocked['blocker'],'blocked example malformed')
need(invalid['status']=='passed' and invalid['exitCode'] is None and not invalid['artifacts'],'negative semantic record no longer negative')
obs=get('contracts/benchmark-observation-v1.schema.json');need(set(obs['properties']['workload']['enum'])=={w['id'] for w in bench['workloads']},'benchmark schema workload mismatch')
need(set(obs['properties']['variant']['enum'])=={v for w in bench['workloads'] for v in w['variants']},'benchmark variant schema mismatch')
cap=get('registers/capability-delivery-map.json')['capabilities'];need({c['id'] for c in cap}=={f'CAP-{i:02}' for i in range(1,16)},'CAP delivery map missing')
ready=get('registers/scaffold-readiness.json');need(ready['unrestrictedFullRepositoryReady'] is False and ready['conditionalS16ScaffoldCanProceed'] is True,'readiness inflated')
need({g['id'] for g in ready['gates']}=={f'READY-{i:02}' for i in range(1,11)},'READY gate map')
prog=get('registers/programme-status.json');need(prog['full_repository_implementation_ready'] is False and prog['new_runtime_proofs']==0,'false full/runtime readiness')
for p in (R/'specification').glob('*.md'):
 need(not any(l.startswith('+') for l in p.read_text().splitlines()),'accidental leading plus in new prose')
report={'milestone':'S15','status':'static_packet_checks_passed','baseline_sha256':sha(base),'new_requirements':48,'new_planned_scenarios':48,'new_expected_behavior_cases':96,'inherited_requirements':390,'inherited_scenarios':422,'foundational_rules':218,'cumulative_component_requirements':438,'cumulative_planned_scenarios':470,'source_to_seal_atlas_cases':13,'media_binary_inputs':18,'platform_lanes':9,'fault_hooks':32,'benchmark_workloads':8,'controlled_evidence_schemas':2,'source_snapshots':64,'Swift_package_candidates':11,'native_source_candidates':13,'cumulative_public_API_types':239,'root_products':16,'root_targets':27,'fixture_input_encoding_executed':True,'Content_Swift_build_or_runtime_qualification_executed':False,'standards_schema_validator_executed':False,'benchmark_measurements_executed':False,'actual_root_resolver_lock_generated':False,'actual_Native_lock_generated':False,'full_repository_implementation_ready':False}
(R/'validation-result.json').write_text(json.dumps(report,indent=2)+'\n')
manifest=R/'SHA256SUMS.txt'
if manifest.exists():
 listed={}
 for l in manifest.read_text().splitlines():
  h,n=l.split('  ',1);need(n not in listed,'duplicate manifest member');listed[n]=h;need((R/n).is_file() and sha((R/n).read_bytes())==h,'SHA256 inventory mismatch '+n)
 need(set(listed)=={str(p.relative_to(R)) for p in R.rglob('*') if p.is_file() and p!=manifest},'SHA256 inventory coverage')
print(json.dumps(report,indent=2))
