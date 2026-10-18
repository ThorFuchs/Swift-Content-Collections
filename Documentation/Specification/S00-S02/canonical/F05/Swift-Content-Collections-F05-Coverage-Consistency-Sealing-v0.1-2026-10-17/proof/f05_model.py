"""F05 deliberately small Python logical acceptance/seal oracle.

NOT production Swift; not authentication, cryptographic attestation, live I/O,
transaction coordinator, or power-loss proof. All receipts are trusted model inputs.
"""
from __future__ import annotations
from dataclasses import dataclass, replace
from hashlib import sha256
import copy
import json
from typing import Optional, Literal

class GateError(Exception):
    def __init__(self, code: str):
        self.code = code
        super().__init__(code)


def require(pred: bool, code: str) -> None:
    if not pred:
        raise GateError(code)


def digest(value: object) -> str:
    # Illustrative hash of JSON-like model data; NOT Swift-JSON canonical encoding.
    return sha256(json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(',', ':'),
                             allow_nan=False).encode('utf-8')).hexdigest()

@dataclass(frozen=True)
class SourceExpectation:
    source_id: str
    projection: str
    selection: str
    coverage: Literal['whole', 'selected'] = 'whole'
    require_integrity: bool = False
    require_revision_pin: bool = False
    require_snapshot: bool = False

@dataclass(frozen=True)
class SourceReceipt:
    build: str
    source_id: str
    projection: str
    selection: str
    observed_scope: Literal['whole', 'selected']
    provider_done: bool = True
    decoder_done: bool = True
    extractor_done: bool = True
    transport_done: bool = True
    verification_scope_closed: bool = True
    selection_closed: bool = True
    enumeration_closed: bool = True
    digest_observed: bool = True
    integrity_verified: bool = False
    revision_pinned: bool = False
    snapshot: bool = False
    snapshot_witness: Optional[str] = None
    verified_units: int = 0
    selected_units: int = 0
    revision: Optional[str] = None

@dataclass(frozen=True)
class BranchExpectation:
    branch_id: str
    mode: Literal['document','records']
    input_sources: tuple[str, ...]
    schema_authority: Literal['authored', 'declared', 'bootstrap', 'frozen'] = 'authored'

@dataclass(frozen=True)
class BranchReceipt:
    build: str
    branch_id: str
    mode: Literal['document','records']
    input_sources: tuple[str, ...]
    fanout_done: bool = True
    transform_done: bool = True
    schema_done: bool = True
    semantic_done: bool = True
    representations_done: bool = True
    dependencies_done: bool = True
    dispatch_complete: bool = True
    input_scope_complete: bool = True
    target_root_hash: str = ''
    schema_hash: str = ''
    schema_authority: Literal['authored','declared','bootstrap','frozen'] = 'authored'
    inference_integrity: bool = True
    schema_is_weak: bool = False
    weakness_report_present: bool = True
    identity_unique: bool = True
    references_valid: bool = True
    required_views_valid: bool = True
    required_assets_verified: bool = True
    derivative_source_closure: bool = True

@dataclass(frozen=True)
class GenerationPolicy:
    require_coordinated_snapshot: bool = False
    coordinator_witness: Optional[str] = None
    coordinator_witness_verified: bool = False
    require_all_target_assets: bool = True
    allow_weak_bootstrap: bool = True
    require_freshness_attestation: bool = False

@dataclass(frozen=True)
class GenerationPlan:
    plan_id: str
    build: str
    sources: tuple[SourceExpectation, ...]
    branches: tuple[BranchExpectation, ...]
    policy: GenerationPolicy = GenerationPolicy()
    schema_evolution_explicit: bool = False
    scope_change_explicit: bool = False
    nonsecret_plan_fingerprint: str = 'plan-v1'

@dataclass(frozen=True)
class Sealed:
    generation_id: str
    manifest: dict


def check_receipts(plan: GenerationPlan, sources: tuple[SourceReceipt,...], branches: tuple[BranchReceipt,...]):
    src_exp = {s.source_id:s for s in plan.sources}
    br_exp = {b.branch_id:b for b in plan.branches}
    require(len(src_exp)==len(plan.sources) and len(br_exp)==len(plan.branches), 'duplicate-plan-key')
    src = {s.source_id:s for s in sources}
    br = {b.branch_id:b for b in branches}
    require(len(src)==len(sources) and len(br)==len(branches), 'duplicate-receipt-key')
    require(src.keys()==src_exp.keys(), 'source-receipt-set')
    require(br.keys()==br_exp.keys(), 'branch-receipt-set')
    require(bool(plan.sources) and bool(plan.branches), 'empty-plan')
    for name,s in src.items():
        ex=src_exp[name]
        require(s.build==plan.build, 'source-build-mismatch')
        require((s.projection,s.selection)==(ex.projection,ex.selection),'source-plan-mismatch')
        require(s.provider_done and s.decoder_done and s.extractor_done and s.transport_done, 'source-terminal-incomplete')
        require(s.selection_closed and s.verification_scope_closed, 'source-coverage-open')
        require(s.selected_units>=0 and s.verified_units>=0, 'source-negative-count')
        require(s.digest_observed,'source-digest-absent')
        # A whole-source claim is separately proved by closed enumeration plus whole-scope validation.
        if ex.coverage=='whole':
            require(s.observed_scope=='whole' and s.enumeration_closed,'whole-source-unproved')
        if ex.require_integrity: require(s.integrity_verified,'source-integrity-unproved')
        if ex.require_revision_pin: require(s.revision_pinned and bool(s.revision),'source-revision-unpinned')
        if ex.require_snapshot: require(s.snapshot,'source-snapshot-unproved')
    for name,b in br.items():
        ex=br_exp[name]
        require(b.build==plan.build, 'branch-build-mismatch')
        require((b.mode,b.input_sources,b.schema_authority)==(ex.mode,ex.input_sources,ex.schema_authority),'branch-plan-mismatch')
        require(set(b.input_sources)<=src.keys(),'branch-input-missing')
        require(all([b.fanout_done,b.transform_done,b.schema_done,b.semantic_done,
                     b.representations_done,b.dependencies_done,b.dispatch_complete,
                     b.input_scope_complete]),'branch-terminal-incomplete')
        require(all([b.identity_unique,b.references_valid,b.required_views_valid,
                     b.derivative_source_closure]),'semantic-qualification-failed')
        if plan.policy.require_all_target_assets:
            require(b.required_assets_verified,'required-asset-failed')
        require(bool(b.target_root_hash) and bool(b.schema_hash),'target-hash-missing')
        if b.schema_authority=='bootstrap':
            require(b.inference_integrity, 'bootstrap-synthesis-invalid')
            require(b.weakness_report_present, 'bootstrap-strength-report-absent')
            if not plan.policy.allow_weak_bootstrap:
                require(not b.schema_is_weak,'bootstrap-too-weak')
    if plan.policy.require_coordinated_snapshot:
        expected=plan.policy.coordinator_witness
        require(bool(expected),'coordinator-witness-unset')
        require(plan.policy.coordinator_witness_verified,'coordinator-witness-unverified')
        require(all(s.snapshot and s.snapshot_witness==expected for s in sources),'coordinated-snapshot-unproved')
    if plan.policy.require_freshness_attestation:
        # Deliberately unsupported in v0.1 model, to prevent freshness from being inferred.
        raise GateError('freshness-attestation-unsupported')
    return src,br

class ActivationStore:
    """Single-process model: immutable copy and compare-and-swap pointer.
    Not a crash-safe storage implementation. Concurrency is tested by stale-pointer CAS.
    """
    def __init__(self):
        self.active: Optional[str]=None
        self.sealed: dict[str,Sealed]={}
        self.pins: dict[str,int]={}
        self.failure: Optional[str]=None

    def seal(self, plan: GenerationPlan, sources: tuple[SourceReceipt,...],
             branches: tuple[BranchReceipt,...]) -> Sealed:
        check_receipts(plan,sources,branches)
        if self.active is not None:
            old=self.sealed[self.active].manifest
            old_schema=old['schemaMap']
            old_authority=old['schemaOrigins']
            new_schema={b.branch_id:b.schema_hash for b in branches}
            if not plan.scope_change_explicit:
                require(set(old['branchIDs'])==set(new_schema),'atomic-scope-change-unapproved')
            if not plan.schema_evolution_explicit:
                for b in branches:
                    if b.branch_id in old_schema:
                        require(b.schema_authority!='bootstrap','schema-rebootstrap-forbidden')
                        expected={'bootstrap':{'frozen'},'frozen':{'frozen'},
                                  'authored':{'authored'},'declared':{'declared'}}[old_authority[b.branch_id]]
                        require(b.schema_authority in expected,'schema-authority-change-unapproved')
                for k,v in old_schema.items():
                    if k in new_schema: require(new_schema[k]==v,'schema-revision-not-pinned')
        else:
            require(all(b.schema_authority!='frozen' for b in branches), 'frozen-schema-not-established')
        manifest={
            'version':1,'plan':plan.plan_id,'build':plan.build,
            'fingerprint':plan.nonsecret_plan_fingerprint,
            'sourceIDs':sorted(s.source_id for s in sources),
            'sourceScopes':{s.source_id: {'selectionFingerprint':digest(s.selection),
                        'coverage':s.observed_scope,
                        'revisionEvidenceFingerprint':digest(s.revision) if s.revision else None,
                        'verifiedUnits':s.verified_units} for s in sources},
            'branchIDs':sorted(b.branch_id for b in branches),
            'targetRoots':{b.branch_id:b.target_root_hash for b in branches},
            'schemaMap':{b.branch_id:b.schema_hash for b in branches},
            'schemaOrigins':{b.branch_id:b.schema_authority for b in branches},
            'provenanceProof':digest([repr(s) for s in sorted(sources,key=lambda x:x.source_id)]),
            'qualificationProof':digest([repr(b) for b in sorted(branches,key=lambda x:x.branch_id)]),
            'policy':repr(plan.policy),
        }
        # Model manifest bytes are deterministic; no claim of cross-platform canonical JSON.
        value=digest(manifest)
        sealed=Sealed(value,copy.deepcopy(manifest))
        self.sealed[value]=Sealed(value,copy.deepcopy(manifest))
        return sealed

    def activate(self, sealed: Sealed, expected_previous: Optional[str]) -> str:
        require(self.active==expected_previous,'activation-cas-conflict')
        existing=self.sealed.get(sealed.generation_id)
        require(digest(sealed.manifest)==sealed.generation_id, 'seal-corrupted')
        require(existing is not None and existing==sealed,'unknown-or-modified-seal')
        self.active=sealed.generation_id
        return sealed.generation_id

    def pin(self) -> 'Pinned':
        require(self.active is not None,'no-active-generation')
        generation=self.active
        self.pins[generation]=self.pins.get(generation,0)+1
        return Pinned(self,generation,copy.deepcopy(self.sealed[generation].manifest))

    def collect_garbage(self):
        for g in list(self.sealed):
            if g!=self.active and not self.pins.get(g,0):
                del self.sealed[g]

class Pinned:
    def __init__(self,store:ActivationStore,generation_id:str,manifest:dict):
        self.store=store;self.generation_id=generation_id;self.manifest=manifest;self.released=False
    def release(self):
        if not self.released:
            self.store.pins[self.generation_id]-=1
            self.released=True

def valid_case(build='b1',two=False,**policy_kw):
    sources=(SourceExpectation('s1','json-v1','/authors','whole'),)
    receipts=(SourceReceipt(build,'s1','json-v1','/authors','whole',
                            verified_units=100,selected_units=2),)
    branches=(BranchExpectation('authors','records',('s1',),'bootstrap'),)
    br=(BranchReceipt(build,'authors','records',('s1',),target_root_hash='root1',
                      schema_hash='schema1',schema_authority='bootstrap'),)
    if two:
        sources+=(SourceExpectation('s2','csv-v1','rows[*]','whole'),)
        receipts+=(SourceReceipt(build,'s2','csv-v1','rows[*]','whole',
                                verified_units=500,selected_units=3),)
        branches+=(BranchExpectation('articles','records',('s1','s2'),'authored'),)
        br+=(BranchReceipt(build,'articles','records',('s1','s2'),target_root_hash='root2',
                           schema_hash='schema2',schema_authority='authored'),)
    return GenerationPlan('plan1',build,sources,branches,GenerationPolicy(**policy_kw)),receipts,br
