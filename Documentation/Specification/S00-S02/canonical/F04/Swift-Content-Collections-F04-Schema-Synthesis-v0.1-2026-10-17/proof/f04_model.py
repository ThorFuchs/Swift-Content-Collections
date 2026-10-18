"""Small, independent F-04 architecture oracle. NOT a Swift implementation.

Exact JSON numerics are parsed as Decimal (and arbitrary Python integers). This is
an intentionally conservative, bounded model of structural inference, not a
complete SCC runtime or a JSON Schema implementation. Validation is delegated
in the test suite to Python jsonschema Draft202012Validator.
"""
from __future__ import annotations
from collections import defaultdict
from dataclasses import dataclass, field
from decimal import Decimal
import json
from pathlib import Path
from typing import Any

DIALECT = "https://json-schema.org/draft/2020-12/schema"
TYPE_ORDER = ("null", "boolean", "object", "array", "integer", "number", "string")


class InferenceError(ValueError):
    pass


@dataclass(frozen=True)
class Limits:
    max_nodes: int = 250_000
    max_depth: int = 80
    max_fields: int = 4_000
    max_schema_bytes: int = 512_000
    max_variants: int = 7
    max_records: int = 200_000


@dataclass
class Summary:
    seen: int = 0
    kinds: set[str] = field(default_factory=set)
    object_seen: int = 0
    fields: dict[str, 'Summary'] = field(default_factory=dict)
    field_seen: dict[str, int] = field(default_factory=lambda: defaultdict(int))
    arrays_seen: int = 0
    array_empty_count: int = 0
    array_item_count: int = 0
    items: 'Summary | None' = None


def _unique_object_members(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise InferenceError(f'Duplicate JSON key: {key!r}')
        result[key] = value
    return result


def load_exact(path: str | Path) -> Any:
    return json.loads(Path(path).read_text(encoding='utf-8'), parse_float=Decimal,
                      parse_int=int, object_pairs_hook=_unique_object_members,
                      parse_constant=lambda x: (_ for _ in ()).throw(InferenceError(f'Non-JSON number: {x}')))


def kind_of(value: Any) -> str:
    if value is None: return 'null'
    if isinstance(value, bool): return 'boolean'
    if isinstance(value, str): return 'string'
    if isinstance(value, dict): return 'object'
    if isinstance(value, list): return 'array'
    if isinstance(value, (int, Decimal)):
        if isinstance(value, Decimal) and not value.is_finite():
            raise InferenceError('Non-finite number cannot be exact JSON')
        return 'integer' if (value == value.to_integral_value() if isinstance(value, Decimal) else True) else 'number'
    raise InferenceError(f'Value outside exact JSON model: {type(value)}')


class SchemaSynthesizer:
    """Accept a complete target *logically* record by record; no silent sampling."""
    def __init__(self, root: str, policy: str = 'structural-v1', limits: Limits = Limits()):
        if root not in ('document', 'records'): raise InferenceError('Must author document or records root')
        if policy not in ('structural-v1', 'observed-required-v1'):
            raise InferenceError('Unknown inference profile')
        self.root = root
        self.policy = policy
        self.limits = limits
        self.summary = Summary()
        self.count = 0
        self.node_count = 0
        self.unique_fields = 0
        self._document_seen = False
        self._finished = False

    def _check_live(self):
        if self._finished: raise InferenceError('Inference is already completed')

    def accept_record(self, record: Any):
        self._check_live()
        if self.root != 'records': raise InferenceError('Cannot accept records into document root')
        if not isinstance(record, dict): raise InferenceError('Records mode requires object entries')
        if self.count + 1 > self.limits.max_records: raise InferenceError('record quota')
        self._observe(self.summary, record, 0)
        self.count += 1

    def accept_document(self, document: Any):
        self._check_live()
        if self.root != 'document': raise InferenceError('Cannot accept document into records root')
        if self._document_seen: raise InferenceError('Document root was already supplied')
        self._observe(self.summary, document, 0)
        self._document_seen = True
        self.count = 1

    def _observe(self, summary: Summary, value: Any, depth: int):
        if depth > self.limits.max_depth: raise InferenceError('schema-depth quota')
        self.node_count += 1
        if self.node_count > self.limits.max_nodes: raise InferenceError('node/work quota')
        kind = kind_of(value)
        summary.seen += 1
        summary.kinds.add(kind)
        if len(summary.kinds) > self.limits.max_variants: raise InferenceError('variant quota')
        if kind == 'object':
            summary.object_seen += 1
            for k, child in value.items():
                if not isinstance(k, str): raise InferenceError('JSON objects have string keys')
                if k not in summary.fields:
                    self.unique_fields += 1
                    if self.unique_fields > self.limits.max_fields: raise InferenceError('field cardinality quota')
                    summary.fields[k] = Summary()
                summary.field_seen[k] += 1
                self._observe(summary.fields[k], child, depth + 1)
        elif kind == 'array':
            summary.arrays_seen += 1
            if not value: summary.array_empty_count += 1
            if summary.items is None: summary.items = Summary()
            for child in value:
                summary.array_item_count += 1
                self._observe(summary.items, child, depth + 1)

    def _schema(self, summary: Summary) -> dict | bool:
        if not summary.seen: return True
        kinds = set(summary.kinds)
        if 'number' in kinds: kinds.discard('integer')
        ordered = [t for t in TYPE_ORDER if t in kinds]
        result = {'type': ordered[0] if len(ordered) == 1 else ordered}
        if 'object' in kinds and summary.fields:
            result['properties'] = {k: self._schema(summary.fields[k]) for k in sorted(summary.fields)}
            if self.policy == 'observed-required-v1':
                req = [k for k in sorted(summary.fields) if summary.field_seen[k] == summary.object_seen]
                if req: result['required'] = req
        if 'array' in kinds:
            # Every array item is subject to the inferred union schema; the empty
            # array offers no evidence of the future item type.
            result['items'] = self._schema(summary.items) if summary.items else True
        return result

    def _observations(self, summary: Summary, pointer: str = '',
                      segments: tuple[tuple[str, str | None], ...] = ()) -> list[dict]:
        if not summary.seen: return []
        # The rendered pointer is a *display* path, not an RFC 6901 instance
        # pointer: an array-item wildcard would collide with a literal '*' key.
        # This typed path is the authoritative structural evidence identity.
        d = {'pointer': pointer or '',
             'pathSegments': [{'kind': kind, **({'key': key} if key is not None else {})}
                              for kind, key in segments],
             'observations': summary.seen,
             'types': sorted(summary.kinds), 'objectCount': summary.object_seen,
             'arrayCount': summary.arrays_seen,
             'emptyArraysObserved': summary.array_empty_count,
             'arrayItemObservations': summary.array_item_count}
        if summary.object_seen:
            d['fields'] = {k: {'present': summary.field_seen[k],
                                'absent': summary.object_seen - summary.field_seen[k],
                                'observedNull': 'null' in summary.fields[k].kinds}
                           for k in sorted(summary.fields)}
        if summary.arrays_seen and summary.array_item_count == 0:
            d['unknownItemType'] = True
        out = [d]
        for k in sorted(summary.fields):
            out += self._observations(
                summary.fields[k],
                pointer + '/' + k.replace('~','~0').replace('/','~1'),
                segments + (('property', k),))
        if summary.items and summary.items.seen:
            out += self._observations(summary.items, pointer + '/*',
                                      segments + (('arrayItems', None),))
        return out

    def finish(self, *, completed: bool):
        self._check_live()
        if not completed: raise InferenceError('Cannot freeze a provisional/failed target stream')
        if self.root == 'document' and not self._document_seen:
            raise InferenceError('Document root was never supplied')
        if self.root == 'records':
            # The authored materialization contract supplies the fact that all
            # records, if present, must be objects; zero observations do not.
            record_schema = self._schema(self.summary)
            if self.count == 0: record_schema = {'type': 'object'}
            schema = {'$schema': DIALECT, 'type': 'array', 'items': record_schema}
        else:
            schema = {'$schema': DIALECT, **self._schema(self.summary)}
        wire = json.dumps(schema, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
        if len(wire.encode('utf-8')) > self.limits.max_schema_bytes:
            raise InferenceError('schema-byte quota')
        self._finished = True
        gaps = []
        if self.root == 'records' and self.count == 0:
            gaps.append('no-records-to-infer-field-structure')
        if self.root == 'document' and self.summary.kinds == {'object'} and not self.summary.fields:
            gaps.append('empty-document-object-no-field-evidence')
        if any(s.get('unknownItemType') for s in self._observations(self.summary)):
            gaps.append('one-or-more-array-item-types-unobserved')
        return schema, {
            'rootMode': self.root,
            'strategy': 'inferred-bootstrap',
            'policy': self.policy,
            'observationsComplete': True,
            'recordCount': self.count if self.root == 'records' else None,
            'nodeObservations': self.node_count,
            'propertyNamesObserved': self.unique_fields,
            'constraints': 'observed requiredness asserted' if self.policy == 'observed-required-v1' else 'conservative structural assertions',
            'gaps': sorted(set(gaps)),
            'noIndependentSemanticValidation': True,
            'nodes': self._observations(self.summary, '/*' if self.root == 'records' else '',
                                         (('arrayItems', None),) if self.root == 'records' else ())
        }


def infer_target(target: Any, mode: str, policy='structural-v1', limits=Limits()):
    model = SchemaSynthesizer(root=mode, policy=policy, limits=limits)
    if mode == 'records':
        if not isinstance(target, list): raise InferenceError('Records root must be a JSON array')
        for row in target: model.accept_record(row)
    elif mode == 'document':
        model.accept_document(target)
    else:
        raise InferenceError('Invalid mode')
    return model.finish(completed=True)
