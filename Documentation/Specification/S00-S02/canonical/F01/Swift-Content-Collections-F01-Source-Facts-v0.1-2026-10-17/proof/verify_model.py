#!/usr/bin/env python3
"""Illustrative F-01 model oracle, NOT a SwiftJSON/JSONTransform runtime test."""
import json
from pathlib import Path

F = Path(__file__).resolve().parents[1] / "fixtures"
def j(name): return json.loads((F / name).read_text())
checks = []
def check(name, pred):
    assert pred, f"F01 model probe failed: {name}"
    checks.append(name)

src=j('UC05-source.json')
origin=j('UC05-origin.json')
frame=j('UC05-transform-input.json')
out=j('UC05-target.json')
identity=j('UC05-identity.json')
collision=j('F01-colliding-stems.json')
unavailable=j('F01-unavailable-origin.json')
collision_input=j('F01-collision-input.json')
keys=j('UC03-keyed-source.json')
authors=j('UC03-target.json')

check('P01 source-is-unmodified',frame['data']==src)
check('P01 no-synthesized-slug', 'slug' not in src)
check('P02 allowlisted-origin-input',frame['origin']==origin)
check('P03 no-inline-origin-injection','origin' not in frame['data'])
check('P04 external-path-identity',identity['entryID']==origin['logicalRelativePath'])
check('P04 identity-not-forced-into-content', 'id' not in out)
check('P05 two-paths-distinct', collision[0]['logicalRelativePath']!=collision[1]['logicalRelativePath'])
check('P05 stems-not-globally-unique',collision[0]['fileStem']==collision[1]['fileStem'])
check('P06 namespaces-not-shadowed',collision_input['data']['origin']=='AUTHORED_SOURCE_FIELD' and collision_input['origin']==origin)
check('P06 wrapper-has-exact-namespaces',set(collision_input)=={'data','origin'})
check('P07 missing-path-is-not-available', 'logicalRelativePath' not in unavailable['availableFacts'])
check('P07 missing-fact-request-must-fail',set(unavailable['requestedFacts']) - set(unavailable['availableFacts'])=={'logicalRelativePath'})
check('P08 authors-from-object-keys', [e['id'] for e in authors]==list(keys))
check('P08 author-values-match', all(e['name']==keys[e['id']]['name'] for e in authors))
check('target-slug-from-explicit-origin',out['slug']==origin['fileStem'])
check('target-title-from-data',out['title']==src['frontMatter']['title'])
check('target-body-from-data',out['body']==src['body'])

print('PASS: %d illustrative F-01 model assertions; no Swift implementation invoked.' % len(checks))
for c in checks: print('  OK',c)
