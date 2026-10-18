"""Unittest checks for synthetic F-02 logical model; no Swift/async/streaming implementation."""
import unittest
from fanout_model import Branch, Source, Coordinator, FiniteChannel, FiniteSpool, Denied, Missing, Incomplete, Invalid, Limited, Mismatch, fingerprint, replay_equal, fixture

class F02ModelTests(unittest.TestCase):
    def setUp(self):
        self.doc=fixture('UC08-library-source.json')
        self.branches=(Branch('siteSettings','/site','document'),Branch('authors','/authors',identity='id'),Branch('articles','/articles',identity='id'))
        self.grant={'/site','/authors','/articles'}
    def run_plan(self,source=None,branches=None,grant=None,old=None,**kwargs):
        s=source or Source(self.doc);c=Coordinator(active=old)
        result=c.run(s,branches if branches is not None else self.branches,grant if grant is not None else self.grant,**kwargs)
        return c,s,result

    def test_UC08_expected_output(self):
        c,s,v=self.run_plan()
        for name in ('siteSettings','authors','articles'):
            self.assertEqual(v[name],fixture('UC08-'+('settings' if name=='siteSettings' else name)+'-target.json'))
    def test_one_reader_for_three_targets(self):
        c,s,v=self.run_plan();self.assertEqual((s.opens,s.pulls),(1,3))
    def test_all_branches_have_receipt(self):
        c,s,v=self.run_plan();self.assertEqual(set(c.branch_receipts),set(v));self.assertTrue(c.source_receipt['completed'])
    def test_union_is_not_public_view(self):
        c,s,v=self.run_plan();self.assertNotIn('articles',v['siteSettings'])
    def test_two_subscribers_get_same_subtree(self):
        b=(Branch('a','/articles'),Branch('b','/articles'))
        c,s,v=self.run_plan(branches=b);self.assertEqual(v['a'],v['b']);self.assertEqual(s.opens,1)
    def test_different_column_views_are_isolated(self):
        b=(Branch('full','/authors',columns=('id','name')),Branch('ids','/authors',columns=('id',)))
        c,s,v=self.run_plan(branches=b);self.assertEqual(v['ids'][0],{'id':'ada'});self.assertEqual(v['full'][0],{'id':'ada','name':'Ada'})
    def test_original_ordinals_survive_window(self):
        c,s,v=self.run_plan(branches=(Branch('b','/authors',window=(1,2)),))
        self.assertEqual(c.origins['b']['originalRowOrdinals'],[1]);self.assertEqual(v['b'][0]['id'],'ben')
    def test_empty_window_is_not_missing(self):
        c,s,v=self.run_plan(branches=(Branch('b','/authors',window=(1,1)),))
        self.assertEqual(v['b'],[]);self.assertIn('b',c.branch_receipts)
    def test_empty_source_array_is_valid(self):
        c,s,v=self.run_plan(source=Source({'authors':[]}),branches=(Branch('b','/authors'),),grant={'/authors'})
        self.assertEqual(v['b'],[])
    def test_missing_required_subtree_fails(self):
        c=Coordinator(active={'old':1})
        with self.assertRaises(Missing): c.run(Source({'site':{}}),(Branch('b','/authors'),),{'/authors'})
        self.assertEqual(c.active,{'old':1});self.assertIsNone(c.source_receipt)
    def test_source_null_distinct_from_missing(self):
        c,s,v=self.run_plan(source=Source({'site':None}),branches=(Branch('b','/site','document'),),grant={'/site'})
        self.assertIsNone(v['b'])
    def test_missing_column_error(self):
        with self.assertRaises(Missing): self.run_plan(branches=(Branch('b','/authors',columns=('missing',)),))
    def test_records_requires_array(self):
        with self.assertRaises(Invalid): self.run_plan(branches=(Branch('b','/site'),))
    def test_duplicate_identity_fails(self):
        with self.assertRaises(Invalid): self.run_plan(source=Source({'authors':[{'id':'a'},{'id':'a'}]}),branches=(Branch('b','/authors',identity='id'),),grant={'/authors'})
    def test_missing_identity_fails(self):
        with self.assertRaises(Invalid): self.run_plan(source=Source({'authors':[{'name':'A'}]}),branches=(Branch('b','/authors',identity='id'),),grant={'/authors'})
    def test_grant_denied_before_open(self):
        s=Source(self.doc)
        with self.assertRaises(Denied): self.run_plan(source=s,grant={'/authors'})
        self.assertEqual(s.opens,0)
    def test_late_failure_blocks_all_and_preserves_old(self):
        c=Coordinator(active={'old':1})
        with self.assertRaises(Incomplete): c.run(Source(self.doc,fail_after=3),self.branches,self.grant)
        self.assertEqual(c.active,{'old':1});self.assertFalse(c.branch_receipts);self.assertIsNone(c.source_receipt)
    def test_branch_failure_blocks_commit(self):
        c=Coordinator(active={'old':1})
        with self.assertRaises(Invalid): c.run(Source(self.doc),self.branches,self.grant,inject_failure='authors')
        self.assertEqual(c.active,{'old':1})
    def test_selection_coverage_not_implicitly_upgraded(self):
        c,s,v=self.run_plan(coverage='selected-scope');self.assertEqual(c.source_receipt['coverage'],'selected-scope')
    def test_fingerprint_changes_for_selector(self):
        self.assertNotEqual(fingerprint((Branch('b','/site','document'),)),fingerprint((Branch('b','/authors'),)))
    def test_fingerprint_changes_for_profile(self):
        self.assertNotEqual(fingerprint(self.branches,'json1'),fingerprint(self.branches,'json2'))
    def test_fingerprint_changes_for_F01_binding(self):
        self.assertNotEqual(fingerprint((Branch('b','/authors'),)),fingerprint((Branch('b','/authors',expose_origin=True),)))
    def test_branch_limit_fails_before_open(self):
        c=Coordinator(active={'old':1},max_branches=1);s=Source(self.doc)
        with self.assertRaises(Limited): c.run(s,self.branches,self.grant)
        self.assertEqual(s.opens,0);self.assertEqual(c.active,{'old':1})
    def test_queue_uses_backpressure_not_dropping(self):
        q=FiniteChannel(2);self.assertTrue(q.offer(1));self.assertTrue(q.offer(2));self.assertFalse(q.offer(3));self.assertEqual(q.take(),1);self.assertTrue(q.offer(3));self.assertEqual([q.take(),q.take()],[2,3]);self.assertEqual(q.high_water,2)
    def test_spool_cap_is_finite(self):
        q=FiniteSpool(3);q.append(b'abc')
        with self.assertRaises(Limited): q.append(b'd')
    def test_spool_digest_roundtrip(self):
        q=FiniteSpool(20);q.append(b'xyz');q.finalize();self.assertEqual(q.read(),b'xyz')
    def test_spool_tamper_rejected(self):
        q=FiniteSpool(20);q.append(b'xyz');q.finalize();q.bytes[1]=ord('a')
        with self.assertRaises(Mismatch): q.read()
    def test_replay_mismatch_even_same_weak_tag(self):
        with self.assertRaises(Mismatch): replay_equal(b'old',b'new','etag','etag')
    def test_replay_equal_bytes(self): self.assertTrue(replay_equal(b'abc',b'abc'))
    def test_path_derived_ID_not_injected(self):
        c,s,v=self.run_plan();self.assertNotIn('id',v['siteSettings'])

if __name__=='__main__': unittest.main(verbosity=2)
