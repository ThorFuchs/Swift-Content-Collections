"""Illustrative F-03 Python oracle; NOT a JSONTransform or Swift implementation.

Demonstrates logical rules: scoped inherited metadata, exact string joins,
reference-only views, negative/keyspace DAG dependencies, and atomic rollback.
It does not establish a correct streaming/resource-accounted production engine.
"""
from __future__ import annotations
from dataclasses import dataclass, field
from copy import deepcopy
from pathlib import PurePosixPath
from collections import defaultdict, deque
import json


class ModelFailure(Exception):
    """A modeled terminal compilation or qualification failure."""


def canonical_path(value: str) -> str:
    if not isinstance(value, str) or not value or value.startswith('/') or '\\' in value:
        raise ModelFailure('Invalid logical relative path')
    parts = value.split('/')
    if any(p in {'', '.', '..'} for p in parts):
        raise ModelFailure('Logical path has empty/dot/parent segments')
    return '/'.join(parts)


def ancestor_scope(metadata_path: str, page_path: str) -> bool:
    """Metadata file named .meta.yml applies to descendant pages in its parent directory."""
    meta = PurePosixPath(canonical_path(metadata_path))
    page = PurePosixPath(canonical_path(page_path))
    if meta.name != '.meta.yml':
        raise ModelFailure('Metadata filename must be explicitly qualified')
    return meta.parent in page.parents


def _merge_object(a: dict, b: dict, deep: bool) -> dict:
    out = deepcopy(a)
    for key, value in b.items():
        if deep and key in out and isinstance(out[key], dict) and isinstance(value, dict):
            out[key] = _merge_object(out[key], value, deep)
        else:
            out[key] = deepcopy(value)
    return out


def overlay(layers: list[tuple[int, dict]], *, deep_objects: bool = False) -> dict:
    """Explicit finite precedence; equal priority conflicting writes are errors."""
    out = {}
    last_written_priority = {}
    for priority, data in sorted(layers, key=lambda p: p[0]):
        if not isinstance(data, dict):
            raise ModelFailure('Metadata layer is not an object')
        for key, value in data.items():
            if (key in last_written_priority and last_written_priority[key] == priority
                    and out[key] != value):
                raise ModelFailure('Equal-priority metadata conflict')
            if deep_objects and key in out and isinstance(out[key], dict) and isinstance(value, dict):
                out[key] = _merge_object(out[key], value, True)
            else:
                out[key] = deepcopy(value)
            last_written_priority[key] = priority
    return out


def effective_metadata(page: dict, metadata: list[dict], *, deep_objects: bool = False) -> dict:
    path = canonical_path(page['path'])
    layers: list[tuple[int, dict]] = []
    seen_paths = set()
    for m in metadata:
        observed_path = canonical_path(m['path'])
        if observed_path in seen_paths:
            raise ModelFailure('Duplicate metadata source scope path')
        seen_paths.add(observed_path)
        if ancestor_scope(observed_path, path):
            depth = len(PurePosixPath(canonical_path(m['path'])).parts) - 1
            layers.append((depth, m['value']))
    layers.append((100000, page['frontMatter']))
    return overlay(layers, deep_objects=deep_objects)


def render_doc_record(page: dict, metadata: list[dict]) -> dict:
    meta = effective_metadata(page, metadata)
    return {'id': canonical_path(page['path']), **meta, 'body': page['body']}


def make_index(rows: list[dict], key: str = 'id') -> dict[str, dict]:
    idx = {}
    for row in rows:
        if not isinstance(row, dict) or key not in row:
            raise ModelFailure('Missing identity field')
        name = row[key]
        if not isinstance(name, str) or not name:
            raise ModelFailure('Expected nonempty exact string identity')
        if name in idx:
            raise ModelFailure('Duplicate identity')
        idx[name] = row
    return idx


def join_many_to_one(left: list[dict], right: list[dict], *, left_key: str,
                     right_key: str = 'id', right_field: str = 'name',
                     output_field: str = 'authorName', unmatched: str = 'error',
                     max_index_entries: int = 100000,
                     max_output_entries: int = 100000) -> list[dict]:
    if unmatched not in {'error', 'null', 'preserve', 'omit'}:
        raise ModelFailure('Unknown unmatched policy')
    if len(right) > max_index_entries or len(left) > max_output_entries:
        raise ModelFailure('Finite join resource quota exceeded')
    idx = make_index(right, right_key)
    out = []
    for row in left:
        if not isinstance(row, dict):
            raise ModelFailure('Left row not an object')
        value = row.get(left_key, None)
        # This narrow oracle intentionally only supports exact STRING join keys.
        # Numeric joins require a separately qualified exact JSON equality API.
        if left_key not in row or not isinstance(value, str):
            if unmatched == 'error':
                raise ModelFailure('Missing or non-string join key')
            match = None
        else:
            match = idx.get(value)
        if match is None:
            if unmatched == 'error':
                raise ModelFailure('Required right join record absent')
            if unmatched == 'omit':
                continue
            item = deepcopy(row)
            if unmatched == 'null':
                item[output_field] = None
            out.append(item)
            continue
        if right_field not in match:
            raise ModelFailure('Required right projection field absent')
        item = deepcopy(row)
        item[output_field] = deepcopy(match[right_field])
        out.append(item)
    return out


def reference_view(records: list[dict], *, collection: str, predicate,
                   order_field: str, descending: bool = True) -> list[dict]:
    """Reference-only model: stable id ascending tie break, selected field sort."""
    _ = make_index(records)
    selected = [r for r in records if predicate(r)]
    if any(order_field not in r for r in selected):
        raise ModelFailure('Missing declared sort key')
    selected.sort(key=lambda r: r['id'])
    selected.sort(key=lambda r: r[order_field], reverse=descending)
    return [{'collection': collection, 'id': row['id']} for row in selected]


def topological_order(nodes: dict[str, set[str]]) -> list[str]:
    for name, deps in nodes.items():
        if name in deps:
            raise ModelFailure('Self cycle')
        if any(d not in nodes for d in deps):
            raise ModelFailure('Missing declared stage dependency')
    degree = {n: len(deps) for n, deps in nodes.items()}
    reverse = defaultdict(set)
    for out, deps in nodes.items():
        for dep in deps:
            reverse[dep].add(out)
    queue = deque(sorted(n for n, deg in degree.items() if deg == 0))
    result = []
    while queue:
        n = queue.popleft()
        result.append(n)
        for consumer in sorted(reverse[n]):
            degree[consumer] -= 1
            if degree[consumer] == 0:
                queue.append(consumer)
    if len(result) != len(nodes):
        raise ModelFailure('Compilation-stage dependency cycle')
    return result


@dataclass
class DependencyLedger:
    """Reverse invalidation over explicit dependencies; absence watchers are named nodes."""
    deps: dict[str, set[str]] = field(default_factory=dict)

    def add(self, artifact: str, reads: set[str]) -> None:
        self.deps[artifact] = set(reads)

    def invalidate(self, changed: set[str]) -> set[str]:
        dirty = set(changed)
        while True:
            growth = {artifact for artifact, inputs in self.deps.items()
                      if artifact not in dirty and inputs.intersection(dirty)}
            if not growth:
                return dirty
            dirty |= growth


@dataclass
class GenerationStore:
    active: dict

    def try_publish(self, builder):
        """Publication is modeled as a single assignment after complete builder success."""
        candidate = builder()  # may fail; must have no writes to self.active
        if not isinstance(candidate, dict) or not candidate.get('complete'):
            raise ModelFailure('Candidate lacks completed qualification receipts')
        self.active = deepcopy(candidate)
        return self.active


def derive_blog_fixture(fixture: dict) -> dict:
    articles = join_many_to_one(fixture['posts'], fixture['authors'], left_key='authorId')
    return {
        'articles': articles,
        'latest': reference_view(articles, collection='articles',
                                 predicate=lambda r: r['published'] is True,
                                 order_field='date', descending=True),
        'research': reference_view(articles, collection='articles',
                                   predicate=lambda r: 'research' in r.get('tags', []),
                                   order_field='date', descending=True)
    }


def refresh_blog_conservatively(old_source: dict, old_output: dict,
                                new_source: dict) -> tuple[dict, dict]:
    """Small fixture-specific incremental reuse ORACLE, not a generic engine.

    Requires complete, trustworthy source-value snapshots from both inputs;
    cannot stand in for acquisition/consistency qualification. Rebuilds view
    memberships conservatively when any owning source changes. Authors keyspace
    uniqueness is checked globally even if only one author is joined.
    """
    old_posts = make_index(old_source['posts'])
    old_authors = make_index(old_source['authors'])
    new_authors = make_index(new_source['authors'])
    old_joined = make_index(old_output['articles'])
    output = []
    reused_ids = []
    recomputed_ids = []
    _ = make_index(new_source['posts'])
    for post in new_source['posts']:
        author_id = post.get('authorId')
        if not isinstance(author_id, str) or author_id not in new_authors:
            raise ModelFailure('Required author missing in refreshed source')
        key = post['id']
        if (key in old_posts and key in old_joined and
            old_posts[key] == post and old_authors.get(author_id) == new_authors[author_id]):
            output.append(deepcopy(old_joined[key]))
            reused_ids.append(key)
        else:
            output.extend(join_many_to_one([post], new_source['authors'], left_key='authorId'))
            recomputed_ids.append(key)
    source_changed = old_source['posts'] != new_source['posts'] or old_source['authors'] != new_source['authors']
    if source_changed:
        latest = reference_view(output, collection='articles',
                                predicate=lambda r: r['published'] is True,
                                order_field='date', descending=True)
        research = reference_view(output, collection='articles',
                                  predicate=lambda r: 'research' in r.get('tags', []),
                                  order_field='date', descending=True)
    else:
        latest = deepcopy(old_output['latest'])
        research = deepcopy(old_output['research'])
    return {'articles': output, 'latest': latest, 'research': research}, {
        'reusedIDs': reused_ids,
        'recomputedIDs': recomputed_ids,
        'viewRebuilt': source_changed,
    }


def to_json(value) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
