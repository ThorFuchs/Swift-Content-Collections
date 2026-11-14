#!/usr/bin/env python3
"""Static source/harness/access inventories, not runtime qualification."""
from pathlib import Path
import json,os,re,unittest,tempfile,hashlib
from audit_scaffold import authored_symlinks
ROOT=Path(__file__).resolve().parent.parent
class SchemaScaffoldChecks(unittest.TestCase):
 def test_SCH_AUD_001_fixed_graph_and_existing_owners(self):
  manifest=json.loads(Path(os.environ['SCC_MANIFEST_DUMP']).read_text())
  self.assertEqual(len(manifest['products']),16)
  self.assertEqual(len(manifest['targets']),44)
  self.assertEqual(sum(t['type']=='test' for t in manifest['targets']),17)
  core=next(t for t in manifest['targets'] if t['name']=='ContentCollectionsCore')
  self.assertNotIn('Schema',str(core['dependencies']))
  api=json.loads((ROOT/'Documentation/Implementation/api-tasks-v1.json').read_text())['types']
  self.assertEqual(len(api),239)
  declared=re.findall(r'^public (?:struct|final class) (\w+)',(ROOT/'Sources/ContentCollectionsSchema/AuthoredRoot.swift').read_text(),re.M)
  self.assertEqual(len(declared),5)
  self.assertTrue(all(any(t['type']==n and t['owner']=='ContentCollectionsSchema' for t in api) for n in declared))
 def test_SCH_AUD_002_actual_root_harness_source_parity(self):
  folder=ROOT/'Tests/SchemaImplementation'
  self.assertFalse((folder/'Sources').exists())
  self.assertIn('.product(name:"ContentCollectionsSchema",package:"Swift-Content-Collections")',re.sub(r'\s+','',(folder/'Package.swift').read_text()))
  original=ROOT/'Tests/ContentSchemaTests/AuthoredRootTests.swift'
  self.assertEqual(original.read_bytes(),(folder/'Tests/ContentSchemaImplementationChecks/AuthoredRootTests.swift').read_bytes())
  self.assertEqual(len(re.findall(r'@Test func SCH_',original.read_text())),11)
  second=ROOT/'Tests/ContentSchemaTests/SchemaIdentityEvidenceTests.swift'
  self.assertEqual(second.read_bytes(),(folder/'Tests/ContentSchemaImplementationChecks/SchemaIdentityEvidenceTests.swift').read_bytes())
  self.assertEqual(len(re.findall(r'@Test func SCH_ID_',second.read_text())),17)
  fixture=ROOT/'Fixtures/schema-identity-evidence-v1.json'
  self.assertEqual(fixture.read_bytes(),(ROOT/'Tests/ContentSchemaTests/Fixtures'/fixture.name).read_bytes())
  self.assertEqual(fixture.read_bytes(),(folder/'Tests/ContentSchemaImplementationChecks/Fixtures'/fixture.name).read_bytes())
  self.assertIn('Fixtures',next(t for t in json.loads(Path(os.environ['SCC_MANIFEST_DUMP']).read_text())['targets'] if t['name']=='ContentSchemaTests')['exclude'])
 def test_SCH_AUD_003_public_and_constructor_lanes_distinct(self):
  self.assertEqual(len(list((ROOT/'Examples/PublicSchemaConsumer/Negative').glob('*.swift'))),6)
  self.assertEqual(len(list((ROOT/'Tests/SchemaOwnerDriver/Negative').glob('*.swift'))),4)
  self.assertEqual(len(list((ROOT/'Examples/PublicCoreConsumer/Negative').glob('*.swift'))),75)
  source=(ROOT/'Sources/ContentCollectionsSchema/AuthoredRoot.swift').read_text()
  self.assertEqual(len(re.findall(r'fileprivate init\(',source)),2)
  for line in source.splitlines():
   if 'public func' in line:self.assertNotIn('JSONOperationReport',line)
 def test_SCH_AUD_004_generated_exclusions_are_exact(self):
  with tempfile.TemporaryDirectory() as tmp:
   root=Path(tmp)
   for parent in ['Tests/SchemaImplementation/.build','Tests/SchemaImplementation/.swiftpm','Documentation/SchemaImplementation/.build','Fixtures/.build']:
    p=root/parent;p.mkdir(parents=True);(p/'link').symlink_to('missing')
   self.assertEqual(sorted(authored_symlinks(root)),['Documentation/SchemaImplementation/.build/link','Fixtures/.build/link'])
 def test_SCH_ID_AUD_005_selected_engine_and_new_fixture_inventory(self):
  lock=json.loads((ROOT/'Package.resolved').read_text())
  selected=next(p for p in lock['pins'] if p['identity']=='swift-json')['state']['revision']
  self.assertEqual(selected,'f2a0d12da7028edfbcb0cb307f19a921a3a12d03')
  inventory=json.loads((ROOT/'Documentation/Implementation/schema-identity-fixtures-v1.json').read_text())
  for row in inventory['files']:
   p=ROOT/row['path']
   self.assertEqual(p.stat().st_size,row['bytes'])
   self.assertEqual(hashlib.sha256(p.read_bytes()).hexdigest(),row['sha256'])
  self.assertNotIn('import ContentCollectionsSchema',(ROOT/'Sources/ContentCollectionsStorage/SchemaCanonicalCodec.swift').read_text())
  self.assertNotIn('import ContentCollectionsStorage',(ROOT/'Sources/ContentCollectionsSchema/RootDescriptorEvidence.swift').read_text())
if __name__=='__main__':unittest.main(verbosity=2)
