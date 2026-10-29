#!/usr/bin/env python3
"""Compare actual Git blobs with the unchanged specification/fixture inventories.

Unlike audit_scaffold.py, this detects normalization hidden by a clean working
tree. A fresh checkout audit is still required: this checks stored object bytes,
not platform-specific checkout filters or Swift/runtime behavior.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
INVENTORIES = (
    'Documentation/Implementation/specification-inventory-v1.json',
    'Fixtures/fixture-inventory-v1.json',
)


def expected_files():
    expected = {}
    inventories = []
    for name in INVENTORIES:
        raw = (ROOT / name).read_bytes()
        inventories.append({'path': name, 'sha256': hashlib.sha256(raw).hexdigest()})
        for row in json.loads(raw)['files']:
            path = row['path']
            parts = PurePosixPath(path).parts
            if (not parts or path.startswith('/') or any(p in ('.', '..') for p in parts)
                    or any(c in path for c in '\x00\r\n\\:')):
                raise ValueError('unsafe inventory path')
            value = (row['bytes'], row['sha256'])
            if not 0 <= value[0] <= 64 * 1024 * 1024:
                raise ValueError('inventory file exceeds audit bound')
            if path in expected and expected[path] != value:
                raise ValueError('conflicting inventory entries')
            expected[path] = value
    if not expected or len(expected) > 4096:
        raise ValueError('empty or excessive inventory')
    return expected, inventories


def audit(*, revision='HEAD', index=False):
    expected, inventories = expected_files()
    resolved = None
    if not index:
        resolved = subprocess.run(
            ['git', 'rev-parse', '--verify', '--end-of-options', revision + '^{commit}'],
            cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
    mismatches = []
    matched = 0
    with subprocess.Popen(['git', 'cat-file', '--batch'], cwd=ROOT,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE) as proc:
        for path, (expected_bytes, expected_sha) in sorted(expected.items()):
            spec = ':' + path if index else resolved + ':' + path
            proc.stdin.write((spec + '\n').encode('utf-8'))
            proc.stdin.flush()
            header = proc.stdout.readline(4096).rstrip(b'\n').split()
            if len(header) >= 2 and header[-1] == b'missing':
                mismatches.append({'path': path, 'error': 'missingBlob'})
                continue
            if len(header) != 3 or header[1] != b'blob':
                raise ValueError('invalid git blob response')
            size = int(header[2])
            if not 0 <= size <= 64 * 1024 * 1024:
                raise ValueError('git blob exceeds audit bound')
            raw = proc.stdout.read(size)
            if len(raw) != size or proc.stdout.read(1) != b'\n':
                raise ValueError('incomplete git blob response')
            actual_sha = hashlib.sha256(raw).hexdigest()
            if size != expected_bytes or actual_sha != expected_sha:
                mismatches.append({'path': path, 'gitBlob': header[0].decode('ascii'),
                                   'expectedBytes': expected_bytes, 'actualBytes': size,
                                   'expectedSHA256': expected_sha, 'actualSHA256': actual_sha})
            else:
                matched += 1
        proc.stdin.close()
        error = proc.stderr.read(16384)
        if proc.wait(timeout=30) != 0 or error:
            raise ValueError('git blob reader failed')
    return {'format': 'scc-git-byte-audit-v1', 'scope': 'stored Git bytes only',
            'source': 'index' if index else 'commit', 'revision': resolved,
            'inventories': inventories, 'expectedFiles': len(expected),
            'matchedFiles': matched, 'mismatches': mismatches,
            'passed': not mismatches, 'SwiftRuntimeQualified': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument('--revision', default='HEAD')
    group.add_argument('--index', action='store_true')
    args = parser.parse_args()
    result = audit(revision=args.revision, index=args.index)
    print(json.dumps(result, indent=2))
    return 0 if result['passed'] else 1


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print('Git byte audit failed: ' + str(error), file=sys.stderr)
        sys.exit(1)
