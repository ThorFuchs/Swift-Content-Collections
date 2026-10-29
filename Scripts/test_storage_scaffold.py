#!/usr/bin/env python3
"""Current private harness, graph, fixture and authored audit boundaries."""
from pathlib import Path
import json,os,re,unittest,tempfile
from audit_scaffold import ROOT,authored_symlinks
class StorageScaffoldChecks(unittest.TestCase):
 def test_CC03_AUD_001_actual_manifest_fixed_graph_and_test_edges(self):
  dump=Path(os.environ.get('SCC_MANIFEST_DUMP',ROOT/'Evidence/runs/cc03/manifest-final/stdout.log'))
  d=json.loads(dump.read_text());targets={r['name']:r for r in d['targets']}
  self.assertEqual(len(d['products']),16);self.assertEqual(len(targets),44)
  self.assertEqual(sum(t['type']=='test' for t in targets.values()),17)
  codec=targets['ContentArtifactCodecTests'];self.assertIn('Fixtures',codec['exclude'])
  manifest=(ROOT/'Package.swift').read_text()
  self.assertIn('.testTarget(name: "ContentArtifactCodecTests", dependencies: ["ContentCollectionsStorage", "ContentCollectionsCore", .product(name: "JSON", package: "Swift-JSON"), .product(name: "JSONSchema", package: "Swift-JSON")]',manifest)
  for name in ['_ContentDigestSupport','ContentCollectionsStorage','ContentCollectionsCore']:self.assertNotIn('Compiler',str(targets[name]['dependencies']))
 def test_CC03_AUD_002_actual_root_harness_and_assertion_fixture_parity(self):
  folder=ROOT/'Tests/StorageImplementation';manifest=(folder/'Package.swift').read_text()
  self.assertIn('.package(name: "Swift-Content-Collections", path: "../..")',manifest)
  self.assertIn('.product(name: "ContentCollectionsStorage", package: "Swift-Content-Collections")',manifest)
  self.assertFalse((folder/'Sources').exists())
  source=ROOT/'Tests/ContentArtifactCodecTests';copy=folder/'Tests/StorageImplementationChecks'
  for name in [p.name for p in source.glob('*.swift')]:
   self.assertEqual((source/name).read_bytes(),(copy/name).read_bytes())
   self.assertIn('@testable import ContentCollectionsStorage',(copy/name).read_text())
  for p in (source/'Fixtures').iterdir():self.assertEqual(p.read_bytes(),(copy/'Fixtures'/p.name).read_bytes())
 def test_CC03_AUD_003_generated_exclusions_are_exact(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=Path(tmp)
   for parent in ['Tests/StorageImplementation/.build','Examples/PublicStorageCodecConsumer/.swiftpm','Documentation/StorageImplementation/.build','Fixtures/.build']:
    p=root/parent;p.mkdir(parents=True);(p/'link').symlink_to('missing')
   self.assertEqual(sorted(authored_symlinks(root)),['Documentation/StorageImplementation/.build/link','Fixtures/.build/link'])
 def test_CC03_AUD_004_no_public_codec_or_constructor(self):
  files=list((ROOT/'Sources/ContentCollectionsStorage').glob('*.swift'));self.assertEqual(len(files),11)
  for p in files:
   if p.name=='ExposureRequest.swift':
    self.assertEqual(re.findall(r'(?m)^public (?:struct|enum) (\w+)',p.read_text()),['ContentExposureSelection','ContentExposureBindingRequest','ContentExposurePlan'])
   else:self.assertNotRegex(p.read_text(),r'(?m)^\s*public\s+(?:struct|class|enum|func|protocol)\b')
   self.assertNotIn('import ContentCollectionsCompiler',p.read_text())
  self.assertEqual(len(list((ROOT/'Examples/PublicStorageCodecConsumer/Negative').glob('*.swift'))),70)
if __name__=='__main__':unittest.main(verbosity=2)
