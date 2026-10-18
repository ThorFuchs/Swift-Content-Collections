#!/usr/bin/env python3
"""Static packet QA only. Does not execute Swift, schema inference or HTML parsing."""
from pathlib import Path
from decimal import Decimal
import hashlib
import io
import json
import re
import zipfile

ROOT = Path(__file__).resolve().parent
errors = []
checks = []

def require(condition, message):
    if not condition:
        errors.append(message)

def read_json(path):
    return json.loads((ROOT / path).read_text(encoding='utf-8'), parse_float=Decimal)

for path in ROOT.rglob('*.json'):
    try:
        json.loads(path.read_text(encoding='utf-8'), parse_float=Decimal)
    except Exception as exc:
        errors.append(f'Invalid JSON: {path.relative_to(ROOT)}: {exc}')
checks.append('JSON documents parse')

requirements = read_json('registers/requirements.json')['requirements']
ids = {r['id'] for r in requirements}
require(len(ids) == len(requirements) == 48, 'Expected 48 unique requirement IDs')
for chapter in ['S03', 'S05', 'S07']:
    require(sum(r['chapter'] == chapter for r in requirements) == 16,
            f'Expected 16 requirements in {chapter}')
for row in requirements:
    require((ROOT / row['document']).is_file(), f'Missing requirement document: {row}')
scenarios = read_json('registers/qualification-scenarios.json')['scenarios']
require(len({s['id'] for s in scenarios}) == len(scenarios) == 48,
        'Expected 48 unique planned scenarios')
covered = set()
for scenario in scenarios:
    require(scenario['status'] == 'planned_not_executed', 'Scenario misrepresents execution status')
    for requirement in scenario['requirements']:
        require(requirement in ids, f'Unknown requirement: {requirement}')
        covered.add(requirement)
require(covered == ids, 'Some requirements lack planned qualification')
checks.append('48 requirements have 48 planned qualification scenarios')

sources = read_json('registers/sources.json')
archive = ROOT / sources['baseline']['file']
require(hashlib.sha256(archive.read_bytes()).hexdigest() == sources['baseline']['sha256'],
        'Preserved baseline archive hash mismatch')
with zipfile.ZipFile(archive) as baseline:
    require(baseline.testzip() is None, 'Baseline ZIP CRC mismatch')
    names = baseline.namelist()
    def baseline_item(suffix):
        matches = [n for n in names if n.endswith('/' + suffix)]
        require(len(matches) == 1, f'Ambiguous baseline item: {suffix}')
        return baseline.read(matches[0])
    old_api = json.loads(baseline_item('registers/api-ownership.json'))
    old_graph = baseline_item('registers/module-graph.json')
    require(old_graph == (ROOT / 'registers/module-graph.json').read_bytes(),
            'S02 product graph was changed without a declared decision')
checks.append('Baseline archive is byte-identical and CRC-valid')

api = read_json('registers/api-ownership.json')['types']
type_map = {row['type']:row for row in api}
require(len(type_map) == len(api), 'Duplicate public API type ownership')
require(len(old_api['types']) == 50, 'Unexpected baseline API count')
for row in old_api['types']:
    require(row['type'] in type_map and type_map[row['type']]['owner'] == row['owner'],
            f'Baseline API lost or moved: {row["type"]}')
graph = read_json('registers/module-graph.json')
require(len(graph['products']) == 16, 'Expected 16 unchanged root products')
visiting, visited = set(), set()
def visit(node):
    require(node not in visiting, f'Module dependency cycle: {node}')
    if node in visited or node in visiting:
        return
    visiting.add(node)
    for dependency in graph['nodes'][node]:
        require(dependency in graph['nodes'], f'Unknown module: {dependency}')
        if dependency in graph['nodes']:
            visit(dependency)
    visiting.remove(node)
    visited.add(node)
for node in graph['nodes']:
    visit(node)
for row in api:
    require(row['owner'] in graph['nodes'], f'Unknown API owner: {row}')
checks.append(f'{len(api)} unique API reservations; all 50 baseline owners retained; graph acyclic')

for source in sources['github']:
    payload = (ROOT / source['file']).read_bytes()
    blob = hashlib.sha1(b'blob ' + str(len(payload)).encode() + b'\0' + payload).hexdigest()
    require(blob == source['git_blob'], f'Git blob mismatch: {source["file"]}')
checks.append('Pinned source text matches all 5 Git blob IDs')

states = read_json('registers/source-states.json')
state_names = set(states['states'])
for transition in states['transitions']:
    require(transition['from'] in state_names and transition['to'] in state_names,
            f'Unknown state: {transition}')
    if transition['result'] == 'envelope':
        require(transition['from'] == 'finishing' and transition['to'] == 'finished',
                'Envelope has an invalid issuance transition')
require(sum(t['result'] == 'envelope' for t in states['transitions']) == 1,
        'Expected one envelope issuance transition')
checks.append('Source-state register is internally well-formed')

for path in ROOT.rglob('*.md'):
    content = path.read_text(encoding='utf-8')
    for target in re.findall(r'\[[^\]]*\]\(([^)]+)\)', content):
        if re.match(r'^(https?://|mailto:|#)', target):
            continue
        target = target.split('#', 1)[0]
        require((path.parent / target).is_file(),
                f'Broken local link: {path.relative_to(ROOT)} -> {target}')
checks.append('All local Markdown file links resolve')

fixture_ids = []
for name in ['acquisition-cases', 'inference-cases', 'schema-lifecycle-cases']:
    cases = read_json('fixtures/' + name + '.json')['cases']
    fixture_ids.extend(case['id'] for case in cases)
    if name == 'inference-cases':
        for case in cases:
            parsed = json.loads(case['input_json'], parse_float=Decimal)
            require(case['profile'] in ['structural-v1','observed-required-v1'], 'Unknown inference profile')
            require(case['root_mode'] in ['document','records'], 'Unknown root mode')
            if case['root_mode'] == 'records':
                require(isinstance(parsed, list) and all(isinstance(x, dict) for x in parsed),
                        'Records fixture does not contain objects')
rep = read_json('fixtures/representation-cases.json')
fixture_ids.extend(case['id'] for case in rep['availability_and_policy'])
escapes = {'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'}
for case in rep['html_text_v1_escaping']:
    fixture_ids.append(case['id'])
    literal_output = ''.join(escapes.get(c,c) for c in case['input'])
    require(literal_output == case['expected'], f'Escape literal mismatch: {case["id"]}')
require(len(fixture_ids) == len(set(fixture_ids)), 'Duplicate fixture IDs')
checks.append(f'{len(fixture_ids)} literal/expected-outcome fixtures are well-formed; 6 text-escape examples agree')

programme = read_json('registers/programme-status.json')
require(programme['full_repository_implementation_ready'] is False, 'Premature readiness claim')
require(programme['new_runtime_proofs'] == 0, 'Unexpected runtime proof claim')
checks.append('Readiness and proof limitations are explicit')

manifest = ROOT / 'SHA256SUMS.txt'
require(manifest.is_file(), 'Missing SHA256 manifest')
if manifest.is_file():
    listed = set()
    for line in manifest.read_text().splitlines():
        digest, name = line.split('  ',1)
        path = ROOT / name
        require(path.is_file(), f'Manifest file absent: {name}')
        if path.is_file():
            require(hashlib.sha256(path.read_bytes()).hexdigest() == digest, f'Hash mismatch: {name}')
        listed.add(name)
    actual = {str(p.relative_to(ROOT)) for p in ROOT.rglob('*') if p.is_file() and p != manifest}
    require(listed == actual, 'SHA256 manifest does not match packet file set')
checks.append('SHA256 manifest covers every packet file except itself')

print(json.dumps({'status':'PASS' if not errors else 'FAIL', 'checks':checks,
                  'errors':errors, 'executed_runtime_proofs':0,
                  'not_executed':['Swift compilation','production schema inference/validation',
                                  'actor race tests','HTML/URL backend qualification',
                                  'storage recovery/activation']}, indent=2))
raise SystemExit(1 if errors else 0)
