"""Executable *logical* F05 acceptance and activation oracle (not the Swift runtime)."""
from __future__ import annotations
from dataclasses import replace
from decimal import Decimal
import copy, json, pathlib, sys, unittest
from jsonschema import Draft202012Validator, validators
HERE=pathlib.Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from f05_model import (SourceExpectation, SourceReceipt, BranchExpectation, BranchReceipt,
                       GenerationPolicy, GenerationPlan, ActivationStore,
                       GateError, check_receipts, valid_case, digest, Sealed)
ROOT=HERE.parent


def integer(checker,value):
    if isinstance(value,bool):return False
    return isinstance(value,int) or (isinstance(value,Decimal) and value.is_finite() and value==value.to_integral_value())
ExactValidator=validators.extend(Draft202012Validator,type_checker=Draft202012Validator.TYPE_CHECKER.redefine('integer',integer))

class F05CoreTests(unittest.TestCase):
    def good(self):
        p,s,b=valid_case()
        return p,s,b
    def failure(self, code, p, s, b):
        with self.assertRaises(GateError) as raised:
            check_receipts(p,s,b)
        self.assertEqual(raised.exception.code,code)
    def test_valid_bootstrap_and_seal(self):
        p,s,b=self.good()
        store=ActivationStore()
        e=store.seal(p,s,b)
        self.assertIsNone(store.active)
        self.assertEqual(e.generation_id,digest(e.manifest))
        self.assertEqual(store.activate(e,None),e.generation_id)
        self.assertEqual(store.active,e.generation_id)
    def test_atomic_multi_target_candidate(self):
        p,s,b=valid_case(two=True)
        store=ActivationStore();seal=store.seal(p,s,b)
        self.assertEqual(set(seal.manifest['branchIDs']),{'authors','articles'})
        store.activate(seal,None)
        self.assertEqual(store.pin().manifest['schemaMap'],{'authors':'schema1','articles':'schema2'})
    def test_failed_refresh_preserves_active(self):
        p,s,b=self.good();store=ActivationStore();g=store.seal(p,s,b);store.activate(g,None)
        old=store.active
        p2,s2,b2=valid_case(build='b2')
        b2=(replace(b2[0],references_valid=False),)
        with self.assertRaises(GateError):store.seal(p2,s2,b2)
        self.assertEqual(store.active,old)
    def test_fail_before_seal_preserves_active(self):
        p,s,b=self.good();store=ActivationStore();g=store.seal(p,s,b);store.activate(g,None)
        before=store.active
        p2,s2,b2=valid_case(build='b2')
        bad=(replace(s2[0],decoder_done=False),)
        with self.assertRaises(GateError):store.seal(p2,bad,b2)
        self.assertEqual(store.active,before)
    def test_seal_does_not_activate(self):
        p,s,b=self.good();store=ActivationStore();g=store.seal(p,s,b)
        self.assertIsNone(store.active)
        self.assertIn(g.generation_id,store.sealed)
    def test_stale_predecessor_conflict(self):
        p,s,b=self.good();store=ActivationStore();g1=store.seal(p,s,b)
        p2,s2,b2=valid_case(build='b2')
        g2=store.seal(p2,s2,b2)
        store.activate(g1,None)
        with self.assertRaises(GateError) as e:store.activate(g2,None)
        self.assertEqual(e.exception.code,'activation-cas-conflict')
        self.assertEqual(store.active,g1.generation_id)
    def test_unknown_seal_denied(self):
        store=ActivationStore()
        with self.assertRaises(GateError) as e: store.activate(Sealed('abc',{'hi':'no'}),None)
        self.assertEqual(e.exception.code,'seal-corrupted')
    def test_tampered_manifest_denied(self):
        p,s,b=self.good();store=ActivationStore();g=store.seal(p,s,b)
        g.manifest['branchIDs'].append('evil')
        with self.assertRaises(GateError) as e:store.activate(g,None)
        self.assertEqual(e.exception.code,'seal-corrupted')
        self.assertIsNone(store.active)
    def test_reader_pinning_no_generation_mixing(self):
        p,s,b=self.good();store=ActivationStore();g=store.seal(p,s,b);store.activate(g,None)
        reader=store.pin()
        p2,s2,b2=valid_case(build='b2')
        b2=(replace(b2[0],schema_authority='frozen',target_root_hash='new-content'),)
        p2=replace(p2,branches=(replace(p2.branches[0],schema_authority='frozen'),))
        g2=store.seal(p2,s2,b2);store.activate(g2,g.generation_id)
        self.assertEqual(reader.generation_id,g.generation_id)
        self.assertNotEqual(store.pin().generation_id,reader.generation_id)
        self.assertEqual(reader.manifest['targetRoots']['authors'],'root1')
        self.assertEqual(store.sealed[g2.generation_id].manifest['targetRoots']['authors'],'new-content')
        reader.release()
    def test_gc_respects_live_reader(self):
        p,s,b=self.good();store=ActivationStore();g=store.seal(p,s,b);store.activate(g,None)
        reader=store.pin()
        p2,s2,b2=valid_case(build='b2')
        p2=replace(p2,branches=(replace(p2.branches[0],schema_authority='frozen'),))
        b2=(replace(b2[0],schema_authority='frozen',target_root_hash='new'),)
        g2=store.seal(p2,s2,b2);store.activate(g2,g.generation_id)
        store.collect_garbage();self.assertIn(g.generation_id,store.sealed)
        reader.release();store.collect_garbage()
        self.assertNotIn(g.generation_id,store.sealed);self.assertIn(g2.generation_id,store.sealed)
    def test_retry_same_deterministic_seal(self):
        p,s,b=self.good();store=ActivationStore()
        a=store.seal(p,s,b);c=store.seal(p,s,b)
        self.assertEqual(a.generation_id,c.generation_id)
    def test_refresh_frozen_same_schema_passes(self):
        p,s,b=self.good();store=ActivationStore();old=store.seal(p,s,b);store.activate(old,None)
        p2,s2,b2=valid_case(build='b2')
        p2=replace(p2,branches=(replace(p2.branches[0],schema_authority='frozen'),))
        b2=(replace(b2[0],schema_authority='frozen',target_root_hash='updated'),)
        new=store.seal(p2,s2,b2)
        self.assertEqual(store.activate(new,old.generation_id),new.generation_id)
    def test_refresh_schema_change_rejected(self):
        p,s,b=self.good();store=ActivationStore();old=store.seal(p,s,b);store.activate(old,None)
        p2,s2,b2=valid_case(build='b2')
        p2=replace(p2,branches=(replace(p2.branches[0],schema_authority='frozen'),))
        b2=(replace(b2[0],schema_authority='frozen',schema_hash='not-schema1'),)
        with self.assertRaises(GateError) as e:store.seal(p2,s2,b2)
        self.assertEqual(e.exception.code,'schema-revision-not-pinned')
        self.assertEqual(store.active,old.generation_id)
    def test_explicit_schema_evolution_can_replace(self):
        p,s,b=self.good();store=ActivationStore();old=store.seal(p,s,b);store.activate(old,None)
        p2,s2,b2=valid_case(build='b2')
        p2=replace(p2,schema_evolution_explicit=True,branches=(replace(p2.branches[0],schema_authority='authored'),))
        b2=(replace(b2[0],schema_authority='authored',schema_hash='new-schema'),)
        new=store.seal(p2,s2,b2)
        store.activate(new,old.generation_id)
        self.assertEqual(store.pin().manifest['schemaMap']['authors'],'new-schema')
    def test_silent_rebootstrap_rejected(self):
        p,s,b=self.good();store=ActivationStore();old=store.seal(p,s,b);store.activate(old,None)
        p2,s2,b2=valid_case(build='b2')
        with self.assertRaises(GateError) as e:store.seal(p2,s2,b2)
        self.assertEqual(e.exception.code,'schema-rebootstrap-forbidden')
    def test_selected_scope_selected_policy_passes(self):
        p,s,b=self.good()
        p=replace(p,sources=(replace(p.sources[0],coverage='selected'),))
        s=(replace(s[0],observed_scope='selected',enumeration_closed=False),)
        self.assertEqual(len(check_receipts(p,s,b)[0]),1)
    def test_whole_scope_policy_with_selected_evidence_fails(self):
        p,s,b=self.good()
        self.failure('whole-source-unproved',p,(replace(s[0],observed_scope='selected'),),b)
    def test_selected_scope_may_accept_whole_evidence(self):
        p,s,b=self.good()
        p=replace(p,sources=(replace(p.sources[0],coverage='selected'),))
        self.assertEqual(len(check_receipts(p,s,b)[0]),1)
    def test_no_source_authored_schema_required(self):
        p,s,b=self.good()
        # Target schema authority and source projection are orthogonal.
        self.assertEqual(check_receipts(p,s,b)[1]['authors'].schema_authority,'bootstrap')
    def test_redacts_selection_from_manifest(self):
        p,s,b=self.good(); store=ActivationStore();g=store.seal(p,s,b)
        self.assertNotIn('/authors',str(g.manifest['sourceScopes']))
        self.assertIn('selectionFingerprint',g.manifest['sourceScopes']['s1'])
    def test_freshness_is_not_snapshot_consistency(self):
        p,s,b=valid_case(require_freshness_attestation=True)
        self.failure('freshness-attestation-unsupported',p,s,b)
    def test_two_sources_without_coordinated_policy_can_pass(self):
        p,s,b=valid_case(two=True)
        self.assertEqual(len(check_receipts(p,s,b)[0]),2)
    def test_same_token_no_coordinator_proof_rejected(self):
        p,s,b=valid_case(two=True,require_coordinated_snapshot=True,coordinator_witness='W')
        s=tuple(replace(t,snapshot=True,snapshot_witness='W') for t in s)
        self.failure('coordinator-witness-unverified',p,s,b)
    def test_coordinated_host_attestation_passes_in_model(self):
        p,s,b=valid_case(two=True,require_coordinated_snapshot=True,
                         coordinator_witness='W',coordinator_witness_verified=True)
        s=tuple(replace(t,snapshot=True,snapshot_witness='W') for t in s)
        self.assertEqual(len(check_receipts(p,s,b)[0]),2)
    def test_matching_revisions_do_not_auto_prove_coordinated_snapshot(self):
        p,s,b=valid_case(two=True,require_coordinated_snapshot=True,
                         coordinator_witness='W',coordinator_witness_verified=True)
        s=tuple(replace(t,revision_pinned=True,revision='same',snapshot=False) for t in s)
        self.failure('coordinated-snapshot-unproved',p,s,b)
    def test_no_partial_branch_activations(self):
        p,s,b=valid_case(two=True);store=ActivationStore()
        with self.assertRaises(GateError):store.seal(p,s,b[:1])
        self.assertIsNone(store.active)
    def test_complete_build_required_per_receipt(self):
        p,s,b=self.good()
        self.failure('branch-build-mismatch',p,s,(replace(b[0],build='unrelated'),))
    def test_different_selection_fingerprint_fails(self):
        p,s,b=self.good()
        self.failure('source-plan-mismatch',p,(replace(s[0],selection='/articles'),),b)
    def test_undeclared_source_rejected(self):
        p,s,b=self.good()
        self.failure('source-receipt-set',p,s+(replace(s[0],source_id='extra'),),b)
    def test_undeclared_branch_rejected(self):
        p,s,b=self.good()
        self.failure('branch-receipt-set',p,s,b+(replace(b[0],branch_id='extra'),))
    def test_double_source_receipt_rejected(self):
        p,s,b=self.good()
        self.failure('duplicate-receipt-key',p,s+s,b)
    def test_double_branch_receipt_rejected(self):
        p,s,b=self.good()
        self.failure('duplicate-receipt-key',p,s,b+b)
    def test_double_source_definition_rejected(self):
        p,s,b=self.good();p=replace(p,sources=p.sources+p.sources)
        self.failure('duplicate-plan-key',p,s,b)
    def test_empty_plan_rejected(self):
        p,s,b=self.good();p=replace(p,sources=(),branches=())
        self.failure('empty-plan',p,(),())

# Separate methods, each checks a different bad receipt feature.
SOURCE_MUTATIONS=[
 ('source_provider_incomplete','provider_done',False,'source-terminal-incomplete'),
 ('source_decoder_late_failure','decoder_done',False,'source-terminal-incomplete'),
 ('source_extractor_incomplete','extractor_done',False,'source-terminal-incomplete'),
 ('source_transport_trailer_failure','transport_done',False,'source-terminal-incomplete'),
 ('source_selection_open','selection_closed',False,'source-coverage-open'),
 ('source_verification_open','verification_scope_closed',False,'source-coverage-open'),
 ('source_enumeration_open','enumeration_closed',False,'whole-source-unproved'),
 ('source_digest_missing','digest_observed',False,'source-digest-absent'),
 ('source_negative_count','selected_units',-1,'source-negative-count'),
 ('source_wrong_build','build','old-build','source-build-mismatch'),
 ('source_wrong_projection','projection','json-v2','source-plan-mismatch'),
]
BRANCH_MUTATIONS=[
 ('branch_missing_fanout','fanout_done',False,'branch-terminal-incomplete'),
 ('branch_missing_transform','transform_done',False,'branch-terminal-incomplete'),
 ('branch_missing_schema','schema_done',False,'branch-terminal-incomplete'),
 ('branch_missing_semantic','semantic_done',False,'branch-terminal-incomplete'),
 ('branch_missing_representation','representations_done',False,'branch-terminal-incomplete'),
 ('branch_missing_dependencies','dependencies_done',False,'branch-terminal-incomplete'),
 ('branch_dispatch_gap','dispatch_complete',False,'branch-terminal-incomplete'),
 ('branch_input_scope_gap','input_scope_complete',False,'branch-terminal-incomplete'),
 ('branch_duplicate_identity','identity_unique',False,'semantic-qualification-failed'),
 ('branch_broken_reference','references_valid',False,'semantic-qualification-failed'),
 ('branch_invalid_view','required_views_valid',False,'semantic-qualification-failed'),
 ('branch_negative_dependency_gap','derivative_source_closure',False,'semantic-qualification-failed'),
 ('branch_missing_asset','required_assets_verified',False,'required-asset-failed'),
 ('branch_missing_schema_hash','schema_hash','','target-hash-missing'),
 ('branch_missing_root_hash','target_root_hash','','target-hash-missing'),
 ('branch_failed_bootstrap_integrity','inference_integrity',False,'bootstrap-synthesis-invalid'),
 ('branch_missing_inference_report','weakness_report_present',False,'bootstrap-strength-report-absent'),
 ('branch_wrong_root','mode','document','branch-plan-mismatch'),
 ('branch_wrong_schema_authority','schema_authority','authored','branch-plan-mismatch'),
 ('branch_wrong_source_list','input_sources',('s9',),'branch-plan-mismatch'),
]

def make_negative_receipt_test(field,value,code,kind):
    def run(self):
        p,s,b=valid_case()
        if kind=='source': s=(replace(s[0],**{field:value}),)
        else: b=(replace(b[0],**{field:value}),)
        self.failure(code,p,s,b)
    return run
for name,field,value,code in SOURCE_MUTATIONS:
    setattr(F05CoreTests,'test_'+name,make_negative_receipt_test(field,value,code,'source'))
for name,field,value,code in BRANCH_MUTATIONS:
    setattr(F05CoreTests,'test_'+name,make_negative_receipt_test(field,value,code,'branch'))

class F05PolicyTests(unittest.TestCase):
    def assertFails(self,code,p,s,b):
        with self.assertRaises(GateError) as cm:check_receipts(p,s,b)
        self.assertEqual(cm.exception.code,code)
    def test_integrity_required_missing(self):
        p,s,b=valid_case();p=replace(p,sources=(replace(p.sources[0],require_integrity=True),))
        self.assertFails('source-integrity-unproved',p,s,b)
    def test_integrity_verified_passes(self):
        p,s,b=valid_case();p=replace(p,sources=(replace(p.sources[0],require_integrity=True),))
        check_receipts(p,(replace(s[0],integrity_verified=True),),b)
    def test_revision_requirement_rejects_weak_or_unknown(self):
        p,s,b=valid_case();p=replace(p,sources=(replace(p.sources[0],require_revision_pin=True),))
        self.assertFails('source-revision-unpinned',p,s,b)
    def test_revision_pin_requires_identifier(self):
        p,s,b=valid_case();p=replace(p,sources=(replace(p.sources[0],require_revision_pin=True),))
        self.assertFails('source-revision-unpinned',p,(replace(s[0],revision_pinned=True),),b)
    def test_revision_pin_passes_if_attested(self):
        p,s,b=valid_case();p=replace(p,sources=(replace(p.sources[0],require_revision_pin=True),))
        check_receipts(p,(replace(s[0],revision_pinned=True,revision='revA'),),b)
    def test_snapshot_requirement_does_not_follow_revision_pin(self):
        p,s,b=valid_case();p=replace(p,sources=(replace(p.sources[0],require_snapshot=True),))
        self.assertFails('source-snapshot-unproved',p,(replace(s[0],revision_pinned=True,revision='revA'),),b)
    def test_snapshot_requirement_passes(self):
        p,s,b=valid_case();p=replace(p,sources=(replace(p.sources[0],require_snapshot=True),))
        check_receipts(p,(replace(s[0],snapshot=True),),b)
    def test_coordinated_snapshot_wrong_group(self):
        p,s,b=valid_case(two=True,require_coordinated_snapshot=True,coordinator_witness='W',coordinator_witness_verified=True)
        s=(replace(s[0],snapshot=True,snapshot_witness='W'),replace(s[1],snapshot=True,snapshot_witness='other'))
        self.assertFails('coordinated-snapshot-unproved',p,s,b)
    def test_no_coordinator_token(self):
        p,s,b=valid_case(two=True,require_coordinated_snapshot=True,coordinator_witness_verified=True)
        self.assertFails('coordinator-witness-unset',p,s,b)
    def test_strict_bootstrap_weak_fails(self):
        p,s,b=valid_case(allow_weak_bootstrap=False)
        b=(replace(b[0],schema_is_weak=True),)
        self.assertFails('bootstrap-too-weak',p,s,b)
    def test_strict_bootstrap_strong_passes(self):
        p,s,b=valid_case(allow_weak_bootstrap=False)
        check_receipts(p,s,b)
    def test_default_allows_reported_weak_bootstrap(self):
        p,s,b=valid_case()
        check_receipts(p,s,(replace(b[0],schema_is_weak=True),))
    def test_required_asset_policy_disabled(self):
        p,s,b=valid_case(require_all_target_assets=False)
        check_receipts(p,s,(replace(b[0],required_assets_verified=False),))

class PreviousAtlasTests(unittest.TestCase):
    """The F04 copied fixtures represent outputs, NOT input/source integration."""
    def run_case(self,n:int):
        tag=f'UC-{n:02d}'
        root_modes=json.loads((ROOT/'fixtures/e2e/ROOT-MODES.json').read_text())['rootModes'][tag]
        target=json.loads((ROOT/f'fixtures/e2e/{tag}-target.json').read_text(),parse_float=Decimal)
        branches=[];expected=[]
        for name,mode in sorted(root_modes.items()):
            value=target[name]
            self.assertTrue(mode!='records' or (isinstance(value,list) and all(isinstance(r,dict) for r in value)))
            schema_file=(ROOT/'fixtures/adversarial/authored-catalog.schema.json' if n==10 else ROOT/f'fixtures/f04-illustrative-schemas/{tag}-{name}-schema.json')
            schema=json.loads(schema_file.read_text())
            Draft202012Validator.check_schema(schema)
            self.assertTrue(ExactValidator(schema).is_valid(value),(tag,name))
            # A source receipt in this model is *assumed*. This does not certify the actual input fixture source.
            authority='authored' if n==10 else 'bootstrap'
            expected.append(BranchExpectation(name,mode,('source',),authority))
            branches.append(BranchReceipt(tag,name,mode,('source',),target_root_hash=digest(json.loads(json.dumps(value,default=str))),
                                          schema_hash=digest(schema),schema_authority=authority,
                                          schema_is_weak=(n==12)))
        p=GenerationPlan(f'plan-{tag}',tag,(SourceExpectation('source','selected-profile','declared-selector','selected'),),tuple(expected))
        s=(SourceReceipt(tag,'source','selected-profile','declared-selector','selected',verified_units=1,selected_units=1,
                         enumeration_closed=False),)
        store=ActivationStore();g=store.seal(p,s,tuple(branches));store.activate(g,None)
        self.assertEqual(sorted(g.manifest['branchIDs']),sorted(root_modes))
        self.assertEqual(len(g.manifest['schemaMap']),len(root_modes))
        # UC10 uses the independently authored catalog schema included with the F04 adversarial fixtures.

for num in range(1,14):
    setattr(PreviousAtlasTests,f'test_uc_{num:02d}',lambda self,n=num:self.run_case(n))

if __name__=='__main__':unittest.main()

# Post-draft invariant additions (registered at module import before unittest discovery).
def test_frozen_first_build_rejected(self):
    from dataclasses import replace
    p,s,b=valid_case()
    p=replace(p,branches=(replace(p.branches[0],schema_authority='frozen'),))
    b=(replace(b[0],schema_authority='frozen'),)
    with self.assertRaises(GateError) as cm:ActivationStore().seal(p,s,b)
    self.assertEqual(cm.exception.code,'frozen-schema-not-established')

def test_change_schema_authority_requires_authorization(self):
    from dataclasses import replace
    p,s,b=valid_case();st=ActivationStore();old=st.seal(p,s,b);st.activate(old,None)
    p2,s2,b2=valid_case(build='b2')
    p2=replace(p2,branches=(replace(p2.branches[0],schema_authority='authored'),))
    b2=(replace(b2[0],schema_authority='authored'),)
    with self.assertRaises(GateError) as cm:st.seal(p2,s2,b2)
    self.assertEqual(cm.exception.code,'schema-authority-change-unapproved')

def test_atomic_scope_change_requires_authorization(self):
    from dataclasses import replace
    p,s,b=valid_case();st=ActivationStore();old=st.seal(p,s,b);st.activate(old,None)
    p2,s2,b2=valid_case(build='b2',two=True)
    p2=replace(p2,branches=(replace(p2.branches[0],schema_authority='frozen'),p2.branches[1]))
    b2=(replace(b2[0],schema_authority='frozen'),b2[1])
    with self.assertRaises(GateError) as cm:st.seal(p2,s2,b2)
    self.assertEqual(cm.exception.code,'atomic-scope-change-unapproved')

def test_explicit_scope_change_can_add_branch(self):
    from dataclasses import replace
    p,s,b=valid_case();st=ActivationStore();old=st.seal(p,s,b);st.activate(old,None)
    p2,s2,b2=valid_case(build='b2',two=True)
    p2=replace(p2,scope_change_explicit=True,branches=(replace(p2.branches[0],schema_authority='frozen'),p2.branches[1]))
    b2=(replace(b2[0],schema_authority='frozen'),b2[1])
    new=st.seal(p2,s2,b2);st.activate(new,old.generation_id)
    self.assertEqual(set(st.pin().manifest['branchIDs']),{'authors','articles'})

F05CoreTests.test_frozen_first_build_rejected=test_frozen_first_build_rejected
F05CoreTests.test_change_schema_authority_requires_authorization=test_change_schema_authority_requires_authorization
F05CoreTests.test_atomic_scope_change_requires_authorization=test_atomic_scope_change_requires_authorization
F05CoreTests.test_explicit_scope_change_can_add_branch=test_explicit_scope_change_can_add_branch
