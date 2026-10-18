"""F04 independent logical checks (unittest + Python jsonschema oracle)."""
from __future__ import annotations
from decimal import Decimal
import json
import random
import pathlib
import sys
import unittest
from jsonschema import Draft202012Validator, validators

HERE=pathlib.Path(__file__).resolve().parent
ROOT=HERE.parent
sys.path.insert(0,str(HERE))
from f04_model import SchemaSynthesizer, Limits, InferenceError, infer_target, load_exact, DIALECT


def exact_integer_type(checker, value):
    # Python jsonschema default excludes Decimal from its integer type checker.
    # JSON Schema integer is defined mathematically, not lexically.
    if isinstance(value, bool): return False
    if isinstance(value, int): return True
    if isinstance(value, Decimal): return value.is_finite() and value == value.to_integral_value()
    if isinstance(value, float): return value.is_integer()
    return False

ExactDraft202012Validator = validators.extend(
    Draft202012Validator,
    type_checker=Draft202012Validator.TYPE_CHECKER.redefine('integer', exact_integer_type),
)

def verdict(schema, value):
    Draft202012Validator.check_schema(schema)
    return ExactDraft202012Validator(schema).is_valid(value)


class CoreInferenceTests(unittest.TestCase):
    def test_records_empty(self):
        schema, report=infer_target([], 'records')
        self.assertEqual(schema, {'$schema':DIALECT,'type':'array','items':{'type':'object'}})
        self.assertIn('no-records-to-infer-field-structure',report['gaps'])
        self.assertTrue(verdict(schema,[]))
        self.assertTrue(verdict(schema,[{}]))
        self.assertTrue(verdict(schema,[{'future':'unknown'}]))
        self.assertFalse(verdict(schema,[42]))

    def test_empty_document_object(self):
        s,r=infer_target({},'document')
        self.assertEqual(s['type'],'object'); self.assertNotIn('properties',s)
        self.assertTrue(verdict(s,{'later':True}))
        self.assertIn('empty-document-object-no-field-evidence',r['gaps'])

    def test_document_scalar(self):
        for val,name in [(None,'null'),('hello','string'),(True,'boolean'),(17,'integer'),(Decimal('1.25'),'number')]:
            with self.subTest(name=name):
                s,_=infer_target(val,'document');self.assertEqual(s['type'],name)
                self.assertTrue(verdict(s,val))

    def test_missing_vs_null(self):
        target=[{'id':'a','x':None},{'id':'b'},{'id':'c','x':'y'}]
        s,r=infer_target(target,'records')
        x=s['items']['properties']['x']
        self.assertEqual(x['type'], ['null','string'])
        self.assertNotIn('required',s['items'])
        obs=next(v for v in r['nodes'] if v['pointer']=='/*')
        self.assertEqual(obs['fields']['x'],{'present':2,'absent':1,'observedNull':True})
        self.assertTrue(verdict(s,target))
        self.assertFalse(verdict(s,[{'x':42}]))

    def test_requiredness_opt_in(self):
        target=[{'id':'a','optional':True},{'id':'b'}]
        default,_=infer_target(target,'records')
        strict,_=infer_target(target,'records','observed-required-v1')
        self.assertNotIn('required',default['items'])
        self.assertEqual(strict['items']['required'],['id'])
        self.assertTrue(verdict(strict,target))
        self.assertFalse(verdict(strict,[{'optional':False}]))
        self.assertTrue(verdict(strict,[{'id':'z'}]))

    def test_exact_decimal_integer_semantics(self):
        target=[{'n':Decimal('1.0000')},{'n': 10**100}]
        s,_=infer_target(target,'records')
        self.assertEqual(s['items']['properties']['n']['type'],'integer')
        self.assertTrue(verdict(s,target))
        changed=[{'n':Decimal('1.000000000000001')}]
        self.assertFalse(verdict(s,changed))
        s2,_=infer_target(target+changed,'records')
        self.assertEqual(s2['items']['properties']['n']['type'],'number')
        self.assertTrue(verdict(s2,changed))

    def test_boolean_not_number(self):
        s,_=infer_target([{'n':True},{'n':2}], 'records')
        self.assertEqual(s['items']['properties']['n']['type'],['boolean','integer'])

    def test_empty_nested_array(self):
        s,r=infer_target([{'tags':[]}], 'records')
        self.assertEqual(s['items']['properties']['tags'],{'type':'array','items':True})
        self.assertTrue(any('one-or-more-array-item-types-unobserved'==g for g in r['gaps']))
        self.assertTrue(verdict(s,[{'tags':[1,{'wild':None}]}]))

    def test_array_union_and_mixed_records(self):
        target=[{'k':'a','v':1},{'k':'b','v':'two'},{'k':'c','v':None}]
        s,_=infer_target(target,'records')
        self.assertEqual(s['items']['properties']['v']['type'],['null','integer','string'])
        self.assertNotIn('oneOf',s['items'])
        self.assertTrue(verdict(s,target))
        self.assertFalse(verdict(s,[{'v':False}]))

    def test_nested_heterogeneous_elements(self):
        obj={'children':[{'text':'A'},'text',{'text':'B'},None]}
        s,_=infer_target(obj,'document')
        self.assertEqual(s['properties']['children']['items']['type'],['null','object','string'])
        self.assertTrue(verdict(s,obj))

    def test_document_array_is_not_records(self):
        target=[1,'a',{}]
        s,_=infer_target(target,'document')
        self.assertEqual(s['type'],'array')
        self.assertTrue(verdict(s,target))
        with self.assertRaises(InferenceError):infer_target(target,'records')

    def test_unsampled_property_type_is_open(self):
        s,_=infer_target([{'id':'a'}],'records')
        self.assertTrue(verdict(s,[{'id':'b','new':[1,2]}]))
        self.assertFalse(verdict(s,[{'id':9}]))

    def test_nonfinite_rejected(self):
        with self.assertRaises(InferenceError):infer_target({'x':Decimal('Infinity')},'document')
        with self.assertRaises(InferenceError):infer_target({'x':float('nan')},'document')

    def test_no_lexical_number_guess_from_csv(self):
        s,_=infer_target([{'member':'00123','active':'true','amount':'1.0'}],'records')
        props=s['items']['properties']
        for key in ['member','active','amount']:self.assertEqual(props[key]['type'],'string')

    def test_schema_synthesis_not_authored_format(self):
        s,_=infer_target([{'date':'2026-10-17','url':'https://example.org'}],'records')
        self.assertNotIn('format',s['items']['properties']['date'])
        self.assertNotIn('format',s['items']['properties']['url'])

    def test_no_auto_closed_fields_or_unique_items(self):
        s,_=infer_target([{'id':'a'},{'id':'b'}], 'records')
        self.assertNotIn('additionalProperties',s['items'])
        self.assertNotIn('uniqueItems',s)
        self.assertNotIn('minItems',s)
        self.assertNotIn('maxItems',s)

    def test_empty_no_source_record_sketch(self):
        m=SchemaSynthesizer('records')
        with self.assertRaises(InferenceError):m.finish(completed=False)
        m.accept_record({'x':True})
        s,_=m.finish(completed=True)
        self.assertTrue(verdict(s,[{'x':True}]))
        with self.assertRaises(InferenceError):m.accept_record({'x':False})

    def test_missing_document_fails(self):
        with self.assertRaises(InferenceError):SchemaSynthesizer('document').finish(completed=True)

    def test_multiple_document_fails(self):
        m=SchemaSynthesizer('document');m.accept_document({'x':True})
        with self.assertRaises(InferenceError):m.accept_document({'x':False})

    def test_field_count_limit(self):
        with self.assertRaisesRegex(InferenceError,'field cardinality'):
            infer_target({'a':1,'b':2},'document',limits=Limits(max_fields=1))

    def test_nested_depth_limit(self):
        with self.assertRaisesRegex(InferenceError,'depth'):
            infer_target({'a':{'b':1}},'document',limits=Limits(max_depth=1))

    def test_node_limit(self):
        with self.assertRaisesRegex(InferenceError,'node'):
            infer_target({'a':[1,2,3]},'document',limits=Limits(max_nodes=3))

    def test_record_limit(self):
        with self.assertRaisesRegex(InferenceError,'record quota'):
            infer_target([{},{}],'records',limits=Limits(max_records=1))

    def test_schema_size_limit(self):
        with self.assertRaisesRegex(InferenceError,'schema-byte'):
            infer_target({'a':'b'},'document',limits=Limits(max_schema_bytes=30))

    def test_inference_unknown_profile_fails(self):
        with self.assertRaises(InferenceError):SchemaSynthesizer('records','auto-guess-format')

    def test_promotion_does_not_widen_frozen_schema(self):
        first=[{'id':'a','value':1}]
        frozen,_=infer_target(first,'records')
        next_value=[{'id':'a','value':'wrong-type'}]
        self.assertFalse(verdict(frozen,next_value))
        newly_inferred,_=infer_target(next_value,'records')
        self.assertTrue(verdict(newly_inferred,next_value))
        self.assertNotEqual(frozen,newly_inferred)

    def test_promotion_explicit_change_of_policy(self):
        first=[{'id':'a'}]
        loose,_=infer_target(first,'records')
        strict,_=infer_target(first,'records','observed-required-v1')
        self.assertNotEqual(loose,strict)

    def test_open_world_risk(self):
        first=[{'id':'a'}]
        frozen,_=infer_target(first,'records')
        self.assertTrue(verdict(frozen,[{'id':'b','unexpected':[] }]))
        # Intentionally demonstrates that frozen != complete future drift detection.

    def test_unicode_pointer_escape(self):
        s,r=infer_target({'a/b':{'~':1}},'document')
        ptrs=[d['pointer'] for d in r['nodes']]
        self.assertIn('/a~1b',ptrs)
        self.assertIn('/a~1b/~0',ptrs)
        self.assertTrue(verdict(s,{'a/b':{'~':1}}))

    def test_typed_evidence_paths_distinguish_array_items_from_literal_star_key(self):
        src={'*': {'title':'literal'}, 'items': [{'title':'array-element'}]}
        _, evidence=infer_target(src,'document')
        nodes=evidence['nodes']
        literal=next(n for n in nodes if n['pathSegments']==[{'kind':'property','key':'*'}])
        array_item=next(n for n in nodes if n['pathSegments']==[
            {'kind':'property','key':'items'},{'kind':'arrayItems'}])
        self.assertEqual(literal['pointer'],'/*')
        self.assertEqual(array_item['pointer'],'/items/*')
        self.assertNotEqual(literal['pathSegments'],array_item['pathSegments'])
        # No model code must treat pointer '*' as literal JSON Pointer syntax.

    def test_determinism_on_object_property_order(self):
        a=[{'z':1,'a':False},{'z':2,'a':True}]
        b=[{'a':True,'z':2},{'a':False,'z':1}]
        sa,_=infer_target(a,'records'); sb,_=infer_target(b,'records')
        self.assertEqual(sa,sb)

    def test_we_reject_duplicate_json_source_keys(self):
        path=ROOT/'fixtures'/'adversarial'/'duplicate-keys.json'
        with self.assertRaisesRegex(InferenceError, 'Duplicate JSON key'):
            load_exact(path)

    def test_missing_unknown_json_field_keeps_weak_schema(self):
        s,_=infer_target([{}],'records')
        self.assertTrue(verdict(s,[{'a':42, 'b': {'c': []}}]))

    def test_exact_zero_fraction(self):
        target=[{'zero':Decimal('-0.000')}]
        s,_=infer_target(target,'records')
        self.assertEqual(s['items']['properties']['zero']['type'],'integer')
        self.assertTrue(verdict(s,target))

    def test_open_root_union_is_not_recursive_schema(self):
        arr=[{'a':[1,{'v':2}]},{'a':[{'v':'text'}]}]
        s,_=infer_target(arr,'records')
        self.assertTrue(verdict(s,arr))
        self.assertNotIn('$recursiveRef',json.dumps(s))

    def test_randomized_self_conformance(self):
        rng=random.Random(20261017)
        pool=[None,True,False,'hello','',0,100000000000000000000000,Decimal('0.000000000001'),Decimal('1.0')]
        def sample(depth):
            if depth < 3 and rng.random() < 0.20:
                return {f'p{i}':sample(depth+1) for i in range(rng.randrange(0,4))}
            if depth < 3 and rng.random() < 0.20:
                return [sample(depth+1) for _ in range(rng.randrange(0,4))]
            return rng.choice(pool)
        for _ in range(120):
            target=[{f'field{i}':sample(0) for i in range(rng.randrange(0,5))} for _ in range(rng.randrange(0,12))]
            schema,_=infer_target(target,'records')
            self.assertTrue(verdict(schema,target))

    def test_declarations_are_not_inferable(self):
        s,_=infer_target([{'authorId':'missing'}],'records')
        self.assertTrue(verdict(s,[{'authorId':'missing'}]))
        # A missing reference must fail separately in semantic qualification.


def authored_fixture_roots():
    # Do not infer root mode from the JSON value's shape: authorial contract is independent.
    return load_exact(ROOT/'fixtures'/'e2e'/'ROOT-MODES.json')['rootModes']


class ReplayPriorThirteenCases(unittest.TestCase):
    def test_root_mode_is_explicit_even_when_value_shape_is_same(self):
        # Exactly the same [] has two distinct declared target-root contracts.
        as_document, _ = infer_target([], 'document')
        as_records, _ = infer_target([], 'records')
        self.assertEqual(as_document['type'], 'array')
        self.assertEqual(as_document['items'], True)
        self.assertEqual(as_records['items'], {'type':'object'})
        self.assertTrue(verdict(as_document, [3]))
        self.assertFalse(verdict(as_records, [3]))

    def test_manifest_declares_all_and_only_fixture_roots(self):
        roots=authored_fixture_roots()
        self.assertEqual(set(roots), {f'UC-{i:02d}' for i in range(1,14)})
        self.assertEqual(sum(len(v) for v in roots.values()), 17)
        for case, targets in roots.items():
            self.assertEqual(set(targets), set(load_exact(ROOT/'fixtures'/'e2e'/f'{case}-target.json')))
            self.assertTrue(all(v in ('document', 'records') for v in targets.values()))

    def test_all_13_sources_from_previous_gate(self):
        base=ROOT/'fixtures'/'e2e'
        authorities=authored_fixture_roots()
        for i in range(1,14):
            fixture=load_exact(base/f'UC-{i:02d}-target.json')
            declared=authorities[f'UC-{i:02d}']
            self.assertEqual(set(fixture),set(declared))
            for collection,root in sorted(fixture.items()):
                mode=declared[collection]
                with self.subTest(UC=i,collection=collection):
                    schema,report=infer_target(root,mode)
                    self.assertTrue(verdict(schema,root))
                    self.assertEqual(schema['$schema'],DIALECT)
                    self.assertTrue(report['observationsComplete'])
                    self.assertEqual(report['rootMode'],mode)
                    generated=load_exact(ROOT/'fixtures'/'generated'/f'UC-{i:02d}-{collection}-schema.json')
                    self.assertEqual(schema,generated)
                    evidence=load_exact(ROOT/'fixtures'/'generated'/f'UC-{i:02d}-{collection}-evidence.json')
                    self.assertEqual(report, evidence)


class AuthoredAndDescriptorSemantics(unittest.TestCase):
    def test_authored_schema_failure_not_inference(self):
        schema=load_exact(ROOT/'fixtures'/'adversarial'/'authored-catalog.schema.json')
        valid=load_exact(ROOT/'fixtures'/'adversarial'/'authored-catalog-valid.json')
        invalid=load_exact(ROOT/'fixtures'/'adversarial'/'authored-catalog-invalid.json')
        self.assertTrue(verdict(schema,valid))
        self.assertFalse(verdict(schema,invalid))
        inferred,_=infer_target(invalid,'document')
        self.assertTrue(verdict(inferred,invalid))

    def test_format_annotation_does_not_assert_by_default(self):
        schema={'$schema':DIALECT,'type':'string','format':'date'}
        self.assertTrue(verdict(schema,'not-an-iso-date'))

    def test_oneof_overlap_not_automatically_inferred(self):
        s={'$schema':DIALECT,'oneOf':[{'type':'object'}, {'properties':{'kind':{'type':'string'}}}]}
        self.assertFalse(verdict(s,{'kind':'article'}))

    def test_authored_variant_with_tag(self):
        schema=load_exact(ROOT/'fixtures'/'adversarial'/'discriminated-records.schema.json')
        good=[{'kind':'article','title':'News'},{'kind':'tutorial','steps':3}]
        bad=[{'kind':'article','steps':2}]
        self.assertTrue(verdict(schema,good))
        self.assertFalse(verdict(schema,bad))

    def test_identity_validation_is_orthogonal(self):
        s,_=infer_target([{'id':'same'},{'id':'same'}],'records')
        self.assertTrue(verdict(s,[{'id':'same'},{'id':'same'}]))
        self.assertEqual(len(set(['same','same'])),1) # uniqueness requires SCC rule, not structural inference

    def test_prior_frozen_schema_does_not_change_on_failed_refresh(self):
        first=[{'id':'a','date':'2026-10-17'}]
        frozen,_=infer_target(first,'records','observed-required-v1')
        self.assertFalse(verdict(frozen,[{'id':'a','date':123}]))
        self.assertEqual(frozen,infer_target(first,'records','observed-required-v1')[0])



class EveryMaterializedTargetReplay(unittest.TestCase):
    """Each original owning root is an independent logical qualification test."""
    pass

class EveryMaterializedTargetNegativeRoot(unittest.TestCase):
    """Every inferred schema rejects an incompatible root topology/type."""
    pass


def _register_prior_cases():
    base=ROOT/'fixtures'/'e2e'
    root_authorities=authored_fixture_roots()
    for i in range(1,14):
        original=load_exact(base/f'UC-{i:02d}-target.json')
        declared=root_authorities[f'UC-{i:02d}']
        assert set(original)==set(declared)
        for collection,instance in original.items():
            mode=declared[collection]
            tid=f'UC{i:02d}_{collection}'
            def replay(self, value=instance, root_mode=mode):
                generated,report=infer_target(value,root_mode)
                self.assertTrue(verdict(generated,value))
                self.assertTrue(report['observationsComplete'])
            def negative(self, value=instance, root_mode=mode):
                generated,_=infer_target(value,root_mode)
                self.assertFalse(verdict(generated,[False] if root_mode=='records' else False))
            setattr(EveryMaterializedTargetReplay,'test_'+tid,replay)
            setattr(EveryMaterializedTargetNegativeRoot,'test_'+tid,negative)

_register_prior_cases()

if __name__=='__main__': unittest.main(verbosity=2)
