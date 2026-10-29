#!/usr/bin/env python3
"""Regression checks for authored audit boundaries and the actual private harness."""
import hashlib,json,tempfile,unittest,re,os
from pathlib import Path
from audit_scaffold import ROOT,authored_symlinks

class CoreScaffoldChecks(unittest.TestCase):
 def test_CC01_AUD_001_generated_exclusions_are_exact(self):
  with tempfile.TemporaryDirectory() as temporary:
   root=Path(temporary)
   for parent in ['.build','Tests/Portable/.build','Tests/CoreImplementation/.swiftpm',
                  'Documentation/.build','Sources/Example/.swiftpm','Fixtures/.git']:
    directory=root/parent;directory.mkdir(parents=True)
    (directory/'link').symlink_to('missing')
   self.assertEqual(sorted(authored_symlinks(root)),[
    'Documentation/.build/link','Fixtures/.git/link','Sources/Example/.swiftpm/link'])
 def test_CC01_AUD_002_private_harness_uses_real_root(self):
  manifest=(ROOT/'Tests/CoreImplementation/Package.swift').read_text()
  self.assertIn('.package(name: "Swift-Content-Collections", path: "../..")',manifest)
  self.assertIn('.product(name: "ContentCollectionsCore", package: "Swift-Content-Collections")',manifest)
  pairs=[('ContentCoreTests/SemanticTests.swift','SemanticTests.swift'),('ContentCoreTests/ResidentOwnershipTests.swift','ResidentOwnershipTests.swift'),('ContentCoreTests/DescriptorExposureTests.swift','DescriptorExposureTests.swift'),
         ('ContentCoreTests/CC01Tests.swift','CC01Tests.swift'),('ContentCoreTests/CC02CleanupTests.swift','CC02CleanupTests.swift'),('ContentBudgetContractTests/BudgetTests.swift','BudgetTests.swift'),('ContentBudgetContractTests/TopologyTests.swift','TopologyTests.swift'),('ContentBudgetContractTests/QuantumTests.swift','QuantumTests.swift')]
  for source,copy in pairs:
   self.assertEqual((ROOT/'Tests'/source).read_bytes(),(ROOT/'Tests/CoreImplementation/Tests/CoreImplementationChecks'/copy).read_bytes())
  self.assertFalse((ROOT/'Tests/CoreImplementation/Sources').exists())
 def test_CC01_AUD_003_manifest_dump_document_excludes(self):
  # This consumes the actual SwiftPM dump captured for the current source, not
  # a regex substitute for PackageDescription's parsed target configuration.
  dump=Path(os.environ.get('SCC_MANIFEST_DUMP', ROOT/'Evidence/runs/cc01/manifest-final/stdout.log'))
  if not dump.exists():self.fail('capture actual final dump-package before this check')
  targets=json.loads(dump.read_text())['targets']
  for target in targets:
   folder=ROOT/('Tests' if target['type']=='test' else 'Sources')/target['name']
   for document in ['IMPLEMENTATION.md','README.md']:
    if (folder/document).is_file():self.assertIn(document,target['exclude'])
 def test_CC01_AUD_004_complete_core_ownership_and_authority(self):
  canonical=json.loads((ROOT/'Documentation/Implementation/api-ownership.json').read_text())['types']
  expected={r['type'] for r in canonical if r['owner']=='ContentCollectionsCore'}
  status=json.loads((ROOT/'Documentation/Implementation/core-api-status-v1.json').read_text())
  self.assertEqual(len(expected),95);self.assertEqual({r['type'] for r in status['types']},expected)
  self.assertEqual(len(status['priorPendingNames']),31)
  for row in status['types']:
   self.assertRegex((ROOT/row['source']).read_text(),r'public (?:struct|enum|final class|protocol) '+re.escape(row['type'])+r'\b')
  authority=json.loads((ROOT/'Documentation/Implementation/core-authority-status-v1.json').read_text())['rows']
  self.assertEqual({r['type'] for r in authority},expected)
  for row in authority:
   if row['access'].startswith(('package/','internal','private')):self.assertTrue(row['negativeFixtures'],row['type'])

if __name__=='__main__':unittest.main(verbosity=2)
