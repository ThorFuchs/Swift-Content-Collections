import json
import pathlib
import sys
import unittest
from copy import deepcopy

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from f03_model import (
    ModelFailure, canonical_path, ancestor_scope, overlay, effective_metadata,
    render_doc_record, make_index, join_many_to_one, reference_view,
    DependencyLedger, GenerationStore, topological_order, derive_blog_fixture,
    refresh_blog_conservatively, to_json
)
ROOT = pathlib.Path(__file__).resolve().parent.parent


def fixture(name):
    return json.loads((ROOT / 'fixtures' / name).read_text())


class PathScopeTests(unittest.TestCase):
    def test_valid_path(self):
        self.assertEqual(canonical_path('docs/guide/start.md'), 'docs/guide/start.md')
    def test_absolute_rejected(self):
        with self.assertRaises(ModelFailure): canonical_path('/secrets/a')
    def test_parent_rejected(self):
        with self.assertRaises(ModelFailure): canonical_path('docs/../secrets')
    def test_duplicate_separator_rejected(self):
        with self.assertRaises(ModelFailure): canonical_path('docs//a')
    def test_backslash_rejected(self):
        with self.assertRaises(ModelFailure): canonical_path('docs\\a')
    def test_dot_segment_rejected(self):
        with self.assertRaises(ModelFailure): canonical_path('docs/./a')
    def test_scope_ancestor(self):
        self.assertTrue(ancestor_scope('docs/guide/.meta.yml', 'docs/guide/a.md'))
    def test_scope_nested(self):
        self.assertTrue(ancestor_scope('docs/guide/.meta.yml', 'docs/guide/nested/a.md'))
    def test_scope_collision(self):
        self.assertFalse(ancestor_scope('docs/guide/.meta.yml', 'docs/guidelines/a.md'))
    def test_sibling_scope(self):
        self.assertFalse(ancestor_scope('docs/guide/.meta.yml', 'docs/reference/a.md'))
    def test_metadata_name(self):
        with self.assertRaises(ModelFailure): ancestor_scope('docs/guide/other.yml','docs/guide/a.md')


class InheritanceTests(unittest.TestCase):
    def test_root_inherited(self):
        x = fixture('docs-metadata-input.json')
        out=effective_metadata(x['pages'][0],x['metadata'])
        self.assertEqual(out['language'], 'en')
    def test_nearer_ancestor_wins(self):
        x = fixture('docs-metadata-input.json')
        out=effective_metadata(x['pages'][0],x['metadata'])
        self.assertEqual(out['audience'], 'developer')
    def test_page_overrides(self):
        x = fixture('docs-metadata-input.json')
        self.assertEqual(effective_metadata(x['pages'][0],x['metadata'])['layout'],'special')
    def test_sibling_does_not_inherit(self):
        x = fixture('docs-metadata-input.json')
        self.assertNotIn('audience', effective_metadata(x['pages'][1],x['metadata']))
    def test_exact_expected_documents(self):
        x = fixture('docs-metadata-input.json')
        rows=[render_doc_record(p,x['metadata']) for p in x['pages']]
        self.assertEqual(rows, fixture('expected-docs-target.json'))
    def test_explicit_null_overrides(self):
        self.assertIsNone(overlay([(0,{'x':'old'}),(1,{'x':None})])['x'])
    def test_missing_does_not_override(self):
        self.assertEqual(overlay([(0,{'x':'old'}),(1,{})])['x'],'old')
    def test_arrays_replace(self):
        self.assertEqual(overlay([(0,{'a':[1,2]}),(1,{'a':[3]})])['a'],[3])
    def test_nested_default_replace(self):
        self.assertEqual(overlay([(0,{'a':{'x':1}}),(1,{'a':{'y':2}})])['a'],{'y':2})
    def test_nested_opt_in_deep_merge(self):
        self.assertEqual(overlay([(0,{'a':{'x':1}}),(1,{'a':{'y':2}})],deep_objects=True)['a'],{'x':1,'y':2})
    def test_equal_priority_conflict(self):
        with self.assertRaises(ModelFailure): overlay([(5,{'x':1}),(5,{'x':2})])
    def test_equal_priority_same_value(self):
        self.assertEqual(overlay([(5,{'x':1}),(5,{'x':1})])['x'],1)
    def test_invalid_layer_type(self):
        with self.assertRaises(ModelFailure): overlay([(0,[1,2])])
    def test_duplicate_metadata_path_fails(self):
        x=fixture('docs-metadata-input.json'); page=x['pages'][0]
        y=deepcopy(x['metadata']); y.append({'path':'docs/guide/.meta.yml','value':{'tags':['new']}})
        with self.assertRaises(ModelFailure): effective_metadata(page,y)
    def test_new_closer_metadata_changes_output(self):
        x=fixture('docs-metadata-input.json'); page=deepcopy(x['pages'][0])
        page['path']='docs/guide/nested/start.md'
        before=effective_metadata(page,x['metadata'])
        y=deepcopy(x['metadata']); y.append({'path':'docs/guide/nested/.meta.yml','value':{'tags':['new']}})
        after=effective_metadata(page,y)
        self.assertEqual(before['tags'], ['general'])
        self.assertEqual(after['tags'], ['new'])
    def test_source_path_change_changes_entry_id(self):
        x=fixture('docs-metadata-input.json'); p=deepcopy(x['pages'][0]); old=render_doc_record(p,x['metadata'])['id']
        p['path']='docs/guide/renamed.md'
        self.assertNotEqual(old, render_doc_record(p,x['metadata'])['id'])
    def test_content_bytes_not_modified_by_metadata(self):
        x=fixture('docs-metadata-input.json'); p=deepcopy(x['pages'][0])
        render_doc_record(p,x['metadata'])
        self.assertEqual(p['frontMatter'], {'title':'Start','layout':'special'})


class JoinTests(unittest.TestCase):
    def test_valid_many_to_one(self):
        x=fixture('blog-join-input.json')
        actual=join_many_to_one(x['posts'],x['authors'],left_key='authorId')
        self.assertEqual(actual, fixture('expected-articles-target.json'))
    def test_multiple_left_one_author(self):
        x=fixture('blog-join-input.json'); out=join_many_to_one(x['posts'],x['authors'],left_key='authorId')
        self.assertEqual([r['authorName'] for r in out][:2], ['Ada','Ada'])
    def test_duplicate_right_key(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':'ada'}],[{'id':'ada','name':'A'},{'id':'ada','name':'B'}],left_key='authorId')
    def test_missing_required_join(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':'absent'}],[{'id':'ada','name':'Ada'}],left_key='authorId')
    def test_optional_missing_null(self):
        out=join_many_to_one([{'authorId':'absent'}],[],left_key='authorId',unmatched='null')
        self.assertIsNone(out[0]['authorName'])
    def test_optional_missing_preserve(self):
        out=join_many_to_one([{'authorId':'absent'}],[],left_key='authorId',unmatched='preserve')
        self.assertNotIn('authorName',out[0])
    def test_optional_missing_omit(self):
        self.assertEqual(join_many_to_one([{'authorId':'absent'}],[],left_key='authorId',unmatched='omit'),[])
    def test_missing_property_fails(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'x':1}],[],left_key='authorId')
    def test_null_not_string(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':None}],[],left_key='authorId')
    def test_numeric_right_key_not_string(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':'123'}],[{'id':123,'name':'Wrong'}],left_key='authorId')
    def test_numeric_left_key_not_coerced(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':123}],[{'id':'123','name':'Wrong'}],left_key='authorId')
    def test_zero_index_budget_fails(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':'ada'}],[{'id':'ada','name':'A'}],left_key='authorId',max_index_entries=0)
    def test_zero_output_budget_fails(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':'ada'}],[{'id':'ada','name':'A'}],left_key='authorId',max_output_entries=0)
    def test_invalid_join_policy(self):
        with self.assertRaises(ModelFailure): join_many_to_one([],[],left_key='x',unmatched='guess')
    def test_missing_right_projection_field(self):
        with self.assertRaises(ModelFailure): join_many_to_one([{'authorId':'a'}],[{'id':'a'}],left_key='authorId')
    def test_input_unchanged(self):
        x=fixture('blog-join-input.json'); old=deepcopy(x)
        join_many_to_one(x['posts'],x['authors'],left_key='authorId')
        self.assertEqual(x,old)


class ViewTests(unittest.TestCase):
    def test_order_and_tie(self):
        x=derive_blog_fixture(fixture('blog-join-input.json'))
        self.assertEqual(x['latest'],[{'collection':'articles','id':'p2'},{'collection':'articles','id':'p1'}])
    def test_research_filter(self):
        x=derive_blog_fixture(fixture('blog-join-input.json'))
        self.assertEqual([r['id'] for r in x['research']],['p2','p1'])
    def test_view_has_only_references(self):
        x=derive_blog_fixture(fixture('blog-join-input.json'))
        self.assertEqual(set(x['latest'][0]), {'collection','id'})
    def test_equal_date_stable_tie_break(self):
        a=[{'id':'z','day':'x'},{'id':'a','day':'x'}]
        self.assertEqual([r['id'] for r in reference_view(a,collection='a',predicate=lambda x:True,order_field='day')], ['a','z'])
    def test_missing_sort_key_fails(self):
        with self.assertRaises(ModelFailure): reference_view([{'id':'a'}],collection='a',predicate=lambda r:True,order_field='date')
    def test_no_ids_fail(self):
        with self.assertRaises(ModelFailure): reference_view([{'date':'a'}],collection='a',predicate=lambda r:True,order_field='date')
    def test_duplicate_ids_fail(self):
        with self.assertRaises(ModelFailure): make_index([{'id':'a'},{'id':'a'}])
    def test_null_ids_fail(self):
        with self.assertRaises(ModelFailure): make_index([{'id':None}])
    def test_empty_view(self):
        self.assertEqual(reference_view([],collection='articles',predicate=lambda r:True,order_field='date'),[])
    def test_new_post_updates_view(self):
        x=fixture('blog-join-input.json'); a=derive_blog_fixture(x)['latest']
        x['posts'].append({'id':'p4','title':'Now','authorId':'ada','date':'2026-10-18','published':True,'tags':[]})
        b=derive_blog_fixture(x)['latest']
        self.assertNotEqual(a,b)
        self.assertEqual(b[0]['id'],'p4')
    def test_deleting_entry_updates_view(self):
        x=fixture('blog-join-input.json'); before=derive_blog_fixture(x)['latest']
        x['posts']=[r for r in x['posts'] if r['id']!='p2']
        after=derive_blog_fixture(x)['latest']
        self.assertNotEqual(before,after)
    def test_predicate_false_does_not_need_sort_key(self):
        out=reference_view([{'id':'a'}],collection='x',predicate=lambda r:False,order_field='missing')
        self.assertEqual(out,[])


class DependencyTests(unittest.TestCase):
    def ledger(self):
        led=DependencyLedger()
        led.add('doc:a',{'source:docs/a.md','scope:docs'})
        led.add('authors-index',{'source:authors','keyspace:authors'})
        led.add('article:a',{'doc:a','authors-key:ada','authors-index'})
        led.add('latest-view',{'article:a','membership:articles'})
        led.add('generation',{'latest-view'})
        return led
    def test_transitive_change(self):
        self.assertIn('generation',self.ledger().invalidate({'source:docs/a.md'}))
    def test_ancestor_scope_invalidation(self):
        self.assertIn('doc:a',self.ledger().invalidate({'scope:docs'}))
    def test_absent_key_invalidation(self):
        self.assertIn('article:a',self.ledger().invalidate({'authors-key:ada'}))
    def test_population_insertion_invalidation(self):
        self.assertIn('latest-view',self.ledger().invalidate({'membership:articles'}))
    def test_right_keyspace_global_invalidation(self):
        self.assertIn('article:a',self.ledger().invalidate({'keyspace:authors'}))
    def test_unrelated_change_does_not_invalidate(self):
        self.assertNotIn('generation',self.ledger().invalidate({'source:unrelated'}))
    def test_safe_over_invalidation(self):
        self.assertIn('generation',self.ledger().invalidate({'source:docs/a.md','membership:articles'}))
    def test_dag_topological(self):
        nodes={'src':set(),'joined':{'src'},'qualified':{'joined'},'view':{'qualified'}}
        self.assertEqual(topological_order(nodes), ['src','joined','qualified','view'])
    def test_dag_self_cycle(self):
        with self.assertRaises(ModelFailure): topological_order({'a':{'a'}})
    def test_dag_multi_cycle(self):
        with self.assertRaises(ModelFailure): topological_order({'a':{'b'},'b':{'a'}})
    def test_dag_unknown_node(self):
        with self.assertRaises(ModelFailure): topological_order({'a':{'missing'}})
    def test_empty_stage_dag(self):
        self.assertEqual(topological_order({}), [])
    def test_content_reference_cycle_is_not_stage_cycle(self):
        data=[{'id':'a','ref':'b'},{'id':'b','ref':'a'}]
        self.assertEqual(len(make_index(data)),2)


class GenerationTests(unittest.TestCase):
    def test_build_success_publishes(self):
        store=GenerationStore({'complete':True,'generation':0})
        store.try_publish(lambda:{'complete':True,'generation':1})
        self.assertEqual(store.active['generation'],1)
    def test_late_failure_rolls_back(self):
        store=GenerationStore({'complete':True,'generation':0})
        def bad(): raise ModelFailure('Late parser error')
        with self.assertRaises(ModelFailure): store.try_publish(bad)
        self.assertEqual(store.active['generation'],0)
    def test_incomplete_receipt_rolls_back(self):
        store=GenerationStore({'complete':True,'generation':0})
        with self.assertRaises(ModelFailure): store.try_publish(lambda:{'complete':False,'generation':1})
        self.assertEqual(store.active['generation'],0)
    def test_builder_returned_mutable_copy(self):
        store=GenerationStore({'complete':True,'generation':0})
        source={'complete':True,'generation':1,'rows':[{'x':1}]}
        store.try_publish(lambda:source)
        source['rows'][0]['x']=999
        self.assertEqual(store.active['rows'][0]['x'],1)
    def test_incremental_clean_results_equal_for_author_change(self):
        f=fixture('blog-join-input.json')
        old=derive_blog_fixture(f)
        mutated=deepcopy(f)
        mutated['authors'][0]['name']='Ada Updated'
        fresh=derive_blog_fixture(mutated)
        incremental, reuse=refresh_blog_conservatively(f, old, mutated)
        self.assertEqual(to_json(incremental),to_json(fresh))
        self.assertEqual(reuse['recomputedIDs'], ['p1','p2'])
        self.assertEqual(reuse['reusedIDs'], ['p3'])
    def test_incremental_clean_results_equal_for_new_post(self):
        f=fixture('blog-join-input.json')
        old=derive_blog_fixture(f)
        changed=deepcopy(f)
        changed['posts'].append({'id':'p4','title':'New','authorId':'ben','date':'2026-10-18','published':True,'tags':[]})
        incremental, stats=refresh_blog_conservatively(f,old,changed)
        self.assertEqual(to_json(incremental),to_json(derive_blog_fixture(changed)))
        self.assertEqual(stats['recomputedIDs'],['p4'])
        self.assertEqual(stats['reusedIDs'],['p1','p2','p3'])
        self.assertTrue(stats['viewRebuilt'])
    def test_unchanged_source_reuses_every_record_and_views(self):
        f=fixture('blog-join-input.json')
        old=derive_blog_fixture(f)
        out, stats=refresh_blog_conservatively(f,old,deepcopy(f))
        self.assertEqual(to_json(out),to_json(old))
        self.assertEqual(stats['reusedIDs'],['p1','p2','p3'])
        self.assertFalse(stats['viewRebuilt'])
    def test_reorder_records_reuses_entries_but_rebuilds_order(self):
        f=fixture('blog-join-input.json'); old=derive_blog_fixture(f)
        changed=deepcopy(f); changed['posts'].reverse()
        out, stats=refresh_blog_conservatively(f,old,changed)
        self.assertEqual(to_json(out),to_json(derive_blog_fixture(changed)))
        self.assertEqual(stats['reusedIDs'],['p3','p2','p1'])
        self.assertTrue(stats['viewRebuilt'])
    def test_unused_new_duplicate_right_key_must_fail(self):
        f=fixture('blog-join-input.json'); old=derive_blog_fixture(f)
        changed=deepcopy(f)
        changed['authors'] += [{'id':'unused','name':'U'},{'id':'unused','name':'U2'}]
        with self.assertRaises(ModelFailure): refresh_blog_conservatively(f,old,changed)
    def test_deleting_joined_author_must_fail_refresh(self):
        f=fixture('blog-join-input.json'); old=derive_blog_fixture(f)
        changed=deepcopy(f); changed['authors']=[r for r in changed['authors'] if r['id']!='ada']
        with self.assertRaises(ModelFailure): refresh_blog_conservatively(f,old,changed)



if __name__ == '__main__': unittest.main()
