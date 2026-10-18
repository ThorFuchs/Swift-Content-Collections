"""Rebuild F04 golden schema/evidence fixtures from original UC target roots.

The authored root contract lives in fixtures/e2e/ROOT-MODES.json;
JSON value kind alone NEVER selects document vs records. No first-run schema
is automatically accepted/frozen by running this script.
"""
from __future__ import annotations
import json
from pathlib import Path
from f04_model import infer_target, load_exact

ROOT = Path(__file__).resolve().parent.parent

def write_json(file: Path, value):
    file.write_text(json.dumps(value, indent=2, ensure_ascii=False, sort_keys=True, allow_nan=False) + "\n", encoding='utf-8')

def main() -> int:
    manifest=load_exact(ROOT/'fixtures'/'e2e'/'ROOT-MODES.json')['rootModes']
    count=0
    for case, roots in sorted(manifest.items()):
        original=load_exact(ROOT/'fixtures'/'e2e'/f'{case}-target.json')
        if set(original) != set(roots): raise ValueError(f'root authority mismatch in {case}')
        for name, mode in sorted(roots.items()):
            schema, evidence=infer_target(original[name],mode)
            write_json(ROOT/'fixtures'/'generated'/f'{case}-{name}-schema.json',schema)
            write_json(ROOT/'fixtures'/'generated'/f'{case}-{name}-evidence.json',evidence)
            count+=1
    print(f'Generated {count} target schemas and {count} evidence reports from {len(manifest)} authored source-to-target use cases')
    return 0

if __name__ == '__main__': raise SystemExit(main())
