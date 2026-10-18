"""Narrow SQLite single-file activation proof. Not the SCC storage architecture.

Demonstrates SQLite transactions for manifests + schema pins + active pointer,
process-abrupt-exit rollback/recovery, CAS and WAL-reader snapshots.
This does not prove Swift/FS durability, network stores, multi-file website publication,
or power-cut recovery.
"""
from __future__ import annotations
import json,sqlite3,sys,os
from f05_model import digest,GateError,require

def connect(path):
    conn=sqlite3.connect(path, isolation_level=None, timeout=10)
    conn.execute('PRAGMA journal_mode=WAL')
    conn.execute('PRAGMA synchronous=FULL')
    conn.execute('PRAGMA foreign_keys=ON')
    return conn

def create(path):
    c=connect(path)
    c.executescript('''
    CREATE TABLE IF NOT EXISTS generations(gen_id TEXT PRIMARY KEY,manifest_json TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS active(singleton INTEGER PRIMARY KEY CHECK(singleton=1),gen_id TEXT NOT NULL REFERENCES generations(gen_id));
    CREATE TABLE IF NOT EXISTS schema_pins(branch TEXT PRIMARY KEY, schema_id TEXT NOT NULL, generation_id TEXT NOT NULL REFERENCES generations(gen_id));
    ''')
    return c

def current(c):
    row=c.execute('SELECT gen_id FROM active WHERE singleton=1').fetchone()
    return row[0] if row else None

def pins(c):
    return dict(c.execute('SELECT branch,schema_id FROM schema_pins'))

def activate(c,manifest,expected,exit_point=None):
    value=digest(manifest)
    c.execute('BEGIN IMMEDIATE')
    try:
        before=current(c)
        require(before==expected,'activation-cas-conflict')
        c.execute('INSERT INTO generations(gen_id,manifest_json) VALUES (?,?) ON CONFLICT(gen_id) DO NOTHING',
                  (value,json.dumps(manifest,sort_keys=True,separators=(',',':'))))
        existing=c.execute('SELECT manifest_json FROM generations WHERE gen_id=?',(value,)).fetchone()[0]
        require(digest(json.loads(existing))==value,'stored-manifest-corrupt')
        c.execute('DELETE FROM schema_pins')
        for name,schema in sorted(manifest['schemaMap'].items()):
            c.execute('INSERT INTO schema_pins(branch,schema_id,generation_id) VALUES (?,?,?)',
                      (name,schema,value))
        c.execute('INSERT INTO active(singleton,gen_id) VALUES (1,?) ON CONFLICT(singleton) DO UPDATE SET gen_id=excluded.gen_id', (value,))
        if exit_point=='before_commit':os._exit(71)
        c.execute('COMMIT')
        if exit_point=='after_commit':os._exit(72)
        return value
    except BaseException:
        c.execute('ROLLBACK');raise

def inspect(c):
    g=current(c)
    if g is None:return {'active':None,'pins':{}}
    raw=c.execute('SELECT manifest_json FROM generations WHERE gen_id=?',(g,)).fetchone()[0]
    manifest=json.loads(raw)
    require(digest(manifest)==g,'stored-manifest-corrupt')
    assert pins(c)==manifest['schemaMap']
    return {'active':g,'pins':pins(c),'manifest':manifest}

if __name__=='__main__':
    # subprocess deliberately invokes os._exit to simulate abrupt process termination.
    _,mode,path,encoded,expected=sys.argv
    conn=create(path)
    activate(conn,json.loads(encoded),None if expected=='NULL' else expected,exit_point=mode)
