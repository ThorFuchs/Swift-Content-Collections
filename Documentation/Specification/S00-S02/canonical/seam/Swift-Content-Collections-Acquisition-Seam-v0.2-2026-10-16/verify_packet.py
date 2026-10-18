#!/usr/bin/env python3
"""Static audit of the v0.2 acquisition seam packet; not an implementation test."""
from pathlib import Path
import hashlib,json,re,subprocess,sys
root=Path(__file__).resolve().parent
errors=[]
required=[
'README.md','01-SEAM-ARCHITECTURE.md','02-SWIFT-API-SURFACE.md',
'03-DECODER-TO-RECORD-HANDOFF.md','04-COMPLETION-AND-CONSISTENCY.md',
'05-QUALIFICATION-MATRIX.md','06-DECISION-REGISTER.md',
'07-SWIFT-PROOF-RESULTS.md','08-CONSTITUTION-AMENDMENT-DRAFT.md',
'SOURCE-BASIS.md','examples/README.md','examples/completed-envelope-illustrative.json',
'diagrams/acquisition-seam.mmd','diagrams/session-lifecycle.mmd',
'spike/SourceSeamProof.swift','spike/GenericCursor.swift',
'spike/NegativeDoubleFinish.swift']
for rel in required:
 if not (root/rel).is_file():errors.append('missing '+rel)
for md in root.glob('*.md'):
 s=md.read_text()
 for link in re.findall(r'\]\(([^)]+)\)',s):
  if not link.startswith(('http://','https://','#')) and not (md.parent/link.split('#')[0]).exists():errors.append(f'broken link {md.name}: {link}')
for x in root.glob('examples/*.json'):
 try:json.loads(x.read_text())
 except Exception as ex:errors.append(f'invalid JSON {x.name}: {ex}')
for x in root.glob('diagrams/*.mmd'):
 t=x.read_text()
 if not any(t.startswith(p) for p in ('flowchart','stateDiagram','graph ')):errors.append('invalid Mermaid header '+str(x))
scenario=(root/'05-QUALIFICATION-MATRIX.md').read_text()
decision=(root/'06-DECISION-REGISTER.md').read_text()
checks={
'acceptance_scenarios':len(re.findall(r'\| AS-\d\d \|',scenario)),
'decisions':len(re.findall(r'\| AS-D\d\d \|',decision)),
'open_issues':len(re.findall(r'\| AS-O\d\d \|',decision)),
'documents':len(list(root.glob('*.md'))),
'files':len([p for p in root.rglob('*') if p.is_file() and p.name!='MANIFEST.sha256']),
}
if checks['acceptance_scenarios']!=40:errors.append('wrong scenarios count')
if checks['decisions']!=14:errors.append('wrong decision count')
if checks['open_issues']!=12:errors.append('wrong open issues count')
if 'ContentSourceEnvelope' not in (root/'01-SEAM-ARCHITECTURE.md').read_text():errors.append('missing envelope')
if errors:print(json.dumps({'ok':False,'checks':checks,'errors':errors},indent=2));sys.exit(1)
print(json.dumps({'ok':True,'checks':checks},indent=2))
