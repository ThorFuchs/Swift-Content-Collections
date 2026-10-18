"""Synthetic F-02 logical model: NOT a real byte stream, JSON parser, Swift runtime or perf test.

For simplicity the entire JSON fixture is held in Python memory and yields root-key
units. Checks branch isolation, single traversal, staging failure, finite queues,
spool/replay evidence, and independent source coordinates—not actual Swift integration.
"""
from collections import deque
from dataclasses import dataclass
from hashlib import sha256
import json
from pathlib import Path

class ModelError(Exception): pass
class Denied(ModelError): pass
class Missing(ModelError): pass
class Incomplete(ModelError): pass
class Invalid(ModelError): pass
class Limited(ModelError): pass
class Mismatch(ModelError): pass

@dataclass(frozen=True)
class Branch:
    name: str
    key: str
    root: str = 'records'
    columns: tuple[str,...]|None = None
    window: tuple[int,int]|None = None
    identity: str|None = None
    expose_origin: bool = False

    def __post_init__(self):
        if not self.key.startswith('/') or self.key[1:].find('/')!=-1:
            raise ValueError('model selectors must be single-level /key')
        if self.root not in ('records','document'): raise ValueError('model root')
        if self.window and not (0<=self.window[0]<=self.window[1]): raise ValueError('window')

class Source:
    def __init__(self,doc,fail_after=None):
        self.doc=doc; self.fail_after=fail_after; self.opens=0; self.pulls=0
    def events(self):
        self.opens+=1
        for i,(key,value) in enumerate(self.doc.items(),1):
            self.pulls+=1
            yield '/'+key,value
            if i==self.fail_after: raise Incomplete('late-source-failure')

def fingerprint(branches, profile='json-strict-v1',coverage='whole'):
    b=[vars(v) for v in branches]
    x=json.dumps({'branches':b,'profile':profile,'coverage':coverage},sort_keys=True,separators=(',',':'))
    return sha256(x.encode()).hexdigest()

class Coordinator:
    def __init__(self,active=None,max_branches=500):
        self.active=active; self.max_branches=max_branches
        self.source_receipt=None; self.branch_receipts={}; self.origins={}
    def run(self,source,branches,grant,coverage='whole',inject_failure=None):
        self.source_receipt=None;self.branch_receipts={};self.origins={}
        if len(branches)>self.max_branches: raise Limited('branch-count')
        if not set(b.key for b in branches)<=set(grant): raise Denied('selection union')
        staged={}; origins={}
        for key,value in source.events():
            for b in branches:
                if b.key!=key: continue
                if inject_failure==b.name: raise Invalid('branch failure')
                if b.root=='records':
                    if not isinstance(value,list): raise Invalid('records must be array')
                    lo,hi=b.window or (0,len(value))
                    selected=list(enumerate(value))[lo:hi]
                    result=[];originals=[]
                    for index,record in selected:
                        if not isinstance(record,dict): raise Invalid('record not object')
                        if b.columns and not set(b.columns)<=set(record): raise Missing('column')
                        rec={k:v for k,v in record.items() if b.columns is None or k in b.columns}
                        result.append(rec);originals.append(index)
                    if b.identity is not None:
                        ids=[r.get(b.identity) for r in result]
                        if any(not isinstance(i,str) or not i for i in ids) or len(set(ids))!=len(ids):
                            raise Invalid('record identity')
                else:
                    if b.columns or b.window: raise Invalid('model document has no row selector')
                    result=value;originals=None
                staged[b.name]=result
                origins[b.name]={'sourcePointer':key,'originalRowOrdinals':originals}
        if set(staged)!={b.name for b in branches}: raise Missing('required subtree')
        self.origins=origins
        self.branch_receipts={b.name:{'complete':True,'selector':b.key} for b in branches}
        self.source_receipt={'coverage':coverage,'completed':True} # MODEL ONLY!
        self.active=staged
        return staged

class FiniteChannel:
    def __init__(self,cap):
        if cap<=0: raise ValueError('cap')
        self.cap=cap;self.pending=deque();self.high_water=0
    def offer(self,value):
        if len(self.pending)==self.cap: return False
        self.pending.append(value);self.high_water=max(self.high_water,len(self.pending));return True
    def take(self): return self.pending.popleft() if self.pending else None

class FiniteSpool:
    def __init__(self,cap): self.cap=cap;self.bytes=bytearray();self.digest=None
    def append(self,value):
        if len(self.bytes)+len(value)>self.cap: raise Limited('spool bytes')
        self.bytes.extend(value)
    def finalize(self): self.digest=sha256(self.bytes).hexdigest()
    def read(self):
        if self.digest is None or sha256(self.bytes).hexdigest()!=self.digest: raise Mismatch('spool bytes')
        return bytes(self.bytes)

def replay_equal(first,second,revision1=None,revision2=None):
    if sha256(first).digest()!=sha256(second).digest(): raise Mismatch('revision replay')
    return True

def fixture(name):
    return json.loads((Path(__file__).parents[1]/'fixtures'/name).read_text())
