"""SQLite physical plausibility checks: single-db transactions, crash, reader snapshots."""
from __future__ import annotations
import json, pathlib, subprocess,sys,tempfile,unittest
from f05_model import ActivationStore,GateError,valid_case,digest
from sqlite_activation_oracle import create,connect,activate,current,pins,inspect
HERE=pathlib.Path(__file__).resolve().parent


def manifest(build='b1',new=False):
    p,s,b=valid_case(build)
    if new:
        from dataclasses import replace
        b=(replace(b[0],schema_hash='schema2',target_root_hash='new-root',schema_authority='authored'),)
        p=replace(p,schema_evolution_explicit=True,branches=(replace(p.branches[0],schema_authority='authored'),))
    return ActivationStore().seal(p,s,b).manifest

class SQLiteActivationTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(prefix='f05-')
        self.db=str(pathlib.Path(self.temp.name)/'store.sqlite')
        self.c=create(self.db)
    def tearDown(self):
        self.c.close();self.temp.cleanup()
    def child(self,phase,m,expected):
        args=[sys.executable,str(HERE/'sqlite_activation_oracle.py'),phase,self.db,
              json.dumps(m,separators=(',',':')),'NULL' if expected is None else expected]
        return subprocess.run(args,capture_output=True,text=True,timeout=15)
    def test_single_transaction_stages_schema_and_generation(self):
        m=manifest();generation=activate(self.c,m,None)
        self.assertEqual(inspect(self.c)['active'],generation)
        self.assertEqual(pins(self.c),m['schemaMap'])
        self.assertEqual(digest(inspect(self.c)['manifest']),generation)
    def test_precommit_crash_rolls_back_everything(self):
        old=activate(self.c,manifest(),None)
        newer=manifest('b2',new=True)
        child=self.child('before_commit',newer,old)
        self.assertEqual(child.returncode,71,child.stderr)
        after=inspect(self.c)
        self.assertEqual(after['active'],old)
        self.assertEqual(after['pins'],{'authors':'schema1'})
        self.assertIsNone(self.c.execute('SELECT gen_id FROM generations WHERE gen_id=?',(digest(newer),)).fetchone())
    def test_postcommit_crash_preserves_new_generation_and_schema(self):
        old=activate(self.c,manifest(),None)
        newer=manifest('b2',new=True)
        child=self.child('after_commit',newer,old)
        self.assertEqual(child.returncode,72,child.stderr)
        after=inspect(self.c)
        self.assertEqual(after['active'],digest(newer))
        self.assertEqual(after['pins'],{'authors':'schema2'})
    def test_competing_stale_pointer_is_denied(self):
        p=manifest(); a=activate(self.c,p,None)
        q=manifest('b2',new=True)
        with self.assertRaises(GateError) as cm:activate(self.c,q,None)
        self.assertEqual(cm.exception.code,'activation-cas-conflict')
        self.assertEqual(current(self.c),a)
        self.assertEqual(pins(self.c),{'authors':'schema1'})
    def test_failed_activation_has_no_new_generation(self):
        old=activate(self.c,manifest(),None)
        new=manifest('b2',new=True)
        with self.assertRaises(GateError):activate(self.c,new,None)
        self.assertEqual(self.c.execute('SELECT count(*) FROM generations').fetchone()[0],1)
    def test_wal_reader_sees_pinned_old_snapshot(self):
        old=activate(self.c,manifest(),None)
        reader=connect(self.db)
        try:
            reader.execute('BEGIN')
            self.assertEqual(current(reader),old)
            # Reads in the same transaction remain on the old snapshot.
            newer=manifest('b2',new=True)
            new=activate(self.c,newer,old)
            self.assertEqual(current(reader),old)
            self.assertEqual(pins(reader),{'authors':'schema1'})
            fresh=connect(self.db)
            try:
                self.assertEqual(current(fresh),new)
                self.assertEqual(pins(fresh),{'authors':'schema2'})
            finally: fresh.close()
        finally:
            reader.execute('ROLLBACK');reader.close()
    def test_new_reader_cannot_see_partial_manifest_update(self):
        old=activate(self.c,manifest(),None)
        new=manifest('b2',new=True)
        # Open a second writer and stage-but-do-not-commit.
        writer=connect(self.db)
        try:
            writer.execute('BEGIN IMMEDIATE')
            writer.execute('INSERT INTO generations(gen_id,manifest_json) VALUES (?,?)',
                           (digest(new),json.dumps(new)))
            reader=connect(self.db)
            try:
                self.assertEqual(inspect(reader)['active'],old)
                self.assertEqual(pins(reader),{'authors':'schema1'})
            finally:reader.close()
            writer.execute('ROLLBACK')
        finally:writer.close()
    def test_rollback_does_not_destroy_previous_manifest(self):
        m=manifest();old=activate(self.c,m,None)
        self.c.execute('BEGIN IMMEDIATE')
        self.c.execute('DELETE FROM schema_pins')
        self.c.execute('ROLLBACK')
        self.assertEqual(current(self.c),old)
        self.assertEqual(pins(self.c),{'authors':'schema1'})
    def test_separate_schema_and_content_in_single_transaction(self):
        m=manifest();old=activate(self.c,m,None)
        newer=manifest('b2',new=True)
        new=activate(self.c,newer,old)
        self.assertEqual(inspect(self.c)['manifest']['schemaMap']['authors'],pins(self.c)['authors'])
        self.assertEqual(current(self.c),new)

if __name__=='__main__':unittest.main()
