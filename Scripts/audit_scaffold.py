#!/usr/bin/env python3
"""Static repository topology, provenance-copy and work-map audit. No Swift claim."""
from pathlib import Path
import json, hashlib, re, collections, sys, os, argparse
from dependency_profiles import swift_candidates
ROOT=Path(__file__).resolve().parents[1]
def load(p):return json.loads((ROOT/p).read_text())
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
# Only these authored package locations have disposable SwiftPM metadata. An
# identically named directory in Documentation/Fixtures/Sources stays audited.
PACKAGE_ROOTS = ('', 'Tests/Portable', 'Tests/CoreImplementation', 'Tests/StorageImplementation', 'Tests/SchemaImplementation', 'Examples/PublicStorageCodecConsumer', 'Benchmarks',
 'Integrations/Swift-Content-Collections-Liquid',
 *(f'Examples/{name}' for name in ('PublicCoreConsumer','PublicReaderConsumer','PublicSchemaConsumer',
 'PublicFullLinkConsumer','PublicLiquidConsumer','PublicVaporConsumer')))
GENERATED_ROOTS = {'.git'} | {str(Path(p)/name) for p in PACKAGE_ROOTS for name in ('.build','.swiftpm')}
def authored_symlinks(root):
 result=[]
 for directory, dirs, files in os.walk(root, followlinks=False):
  parent=Path(directory)
  for name in list(dirs)+files:
   path=parent/name; relative=path.relative_to(root).as_posix()
   if relative in GENERATED_ROOTS:
    if name in dirs:dirs.remove(name)
    continue
   if path.is_symlink():result.append(relative)
 return result
def audit(profile='json19-selected'):
 g=load('Documentation/Implementation/module-graph.json')
 a=load('Documentation/Implementation/api-tasks-v1.json')['types']
 tasks=load('Documentation/Implementation/tasks-v1.json')['tasks']; tids={x['id'] for x in tasks}
 assert len(tids)==23 and len(tasks)==23
 by={x['id']:x for x in tasks};seen=set();active=set()
 def walk(i):
  assert i in by and i not in active,('invalid/cyclic task',i)
  if i in seen:return
  active.add(i)
  for d in by[i]['requires']:walk(d)
  active.remove(i);seen.add(i)
 for i in by:walk(i)
 assert len(g['nodes'])==27 and len(g['products'])==16
 manifest=(ROOT/'Package.swift').read_text()
 assert manifest.startswith('// swift-tools-version: 6.4')
 targets=re.findall(r'\.(?:target|executableTarget)\(name: "([^"]+)"',manifest)
 tests=re.findall(r'\.testTarget\(name: "([^"]+)"',manifest)
 assert set(targets)==set(g['nodes']) and len(targets)==27
 assert len(tests)==17 and len(set(tests))==17
 product_section=manifest.split('products: [',1)[1].split('    ],',1)[0]
 assert set(re.findall(r'name: "([^"]+)"',product_section))=={x['name'] for x in g['products']}
 for name,edges in g['nodes'].items():
  assert (ROOT/'Sources'/name).is_dir()
  line=next(x for x in manifest.splitlines() if re.search(r'\.(?:target|executableTarget)\(name: "'+re.escape(name)+'"',x))
  declared=line.split('dependencies: [',1)[1].split('], exclude:',1)[0].split('], publicHeadersPath:',1)[0].removesuffix('),').removesuffix(']')
  # Remove external product expressions before extracting internal dependency strings.
  internal=re.sub(r'\.product\(name: "[^"]+", package: "[^"]+"\)','',declared)
  assert re.findall(r'"([^"]+)"',internal)==edges,(name,'edge drift')
 assert 'ContentCollectionsCompiler' not in g['nodes']['ContentCollectionsStorage']
 for forbidden in ['Swift-Liquid.git','Swift-Liquid-Vapor.git','vapor/vapor.git']:
  assert forbidden not in manifest,('root dependency forbidden',forbidden)
 assert not re.search(r'\.product\(name: "JSONTransform"',manifest)
 deps=swift_candidates(ROOT,profile)
 assert len(re.findall(r'\.package\(url:',manifest))==5
 for d in deps:
  if d['kind']=='direct':
   assert d['url'] in manifest
   assert (d['version'] if d['selection']=='exactVersion' else d['commit']) in manifest
 assert len(a)==239 and len({x['type'] for x in a})==239
 assert collections.Counter(x['owner'] for x in a)['ContentCollectionsLiquid']==5
 original=load('Documentation/Implementation/api-ownership.json')['types']
 assert [(x['type'],x['owner'],x['facade_alias']) for x in a]==[(x['type'],x['owner'],x['facade_alias']) for x in original]
 for row in a:
  assert row['tasks'] and set(row['tasks'])<=tids and row['contractDocuments'],row['type']
  for p in row['contractDocuments']:assert (ROOT/p).is_file(),p
 obligations=load('Documentation/Implementation/obligations-v1.json')['rows']
 assert len(obligations)==1126 and len({x['key'] for x in obligations})==1126
 assert dict(collections.Counter(x['family'] for x in obligations))=={'scenario':470,'foundationalRule':218,'requirement':438}
 for row in obligations:
  assert row['tasks'] and set(row['tasks'])<=tids
  p=ROOT/row['source'];assert digest(p)==row['sourceSHA256'],row['key']
 caps=load('Documentation/Implementation/capabilities-v1.json')['capabilities']
 assert len(caps)==15 and all(c['tasks'] and set(c['tasks'])<=tids for c in caps)
 inv=load('Fixtures/fixture-inventory-v1.json')['files']
 assert inv
 for f in inv:
  p=ROOT/f['path'];q=ROOT/f['source']
  assert p.is_file() and p.read_bytes()==q.read_bytes() and digest(p)==f['sha256']
 src=load('Documentation/Implementation/specification-inventory-v1.json')['files']
 for f in src:
  p=ROOT/f['path'];assert p.is_file() and p.stat().st_size==f['bytes'] and digest(p)==f['sha256'],f['path']
 assert all((ROOT/'Tests'/t/'Scaffold.swift').is_file() or list((ROOT/'Tests'/t).glob('*.swift')) for t in tests)
 # SwiftPM creates build aliases and fetched upstream trees. Those are runtime
 # artifacts, not authored scaffold files (including on the first real resolve).
 assert not authored_symlinks(ROOT),('authored symlinks',authored_symlinks(ROOT))
 for f in ['AGENTS.md','CODEX_KICKOFF.md','LICENSE','Documentation/Implementation/RETURN-CONTRACT.md','Tests/Portable/Package.swift','Benchmarks/Package.swift','Integrations/Swift-Content-Collections-Liquid/Package.swift']:
  assert (ROOT/f).is_file(),f
 return {'scope':'static scaffold only','dependencyAuditProfile':profile,'products':16,'implementationTargets':27,'rootTestTargets':17,'publicOwnershipRows':239,'obligations':1126,'fixtureFiles':len(inv),'historicalFilesVerified':len(src),'SwiftRuntimeQualified':False}
if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('--profile',choices=['baseline','json19-candidate','json19-selected'],default='json19-selected');args=parser.parse_args()
 try:print(json.dumps(audit(args.profile),indent=2))
 except (AssertionError,KeyError,ValueError,StopIteration,OSError) as e:print('Scaffold audit failed: '+str(e),file=sys.stderr);sys.exit(1)
