#!/usr/bin/env python3
"""Independent byte-level legacy and V2 witnesses for the Blog fixture."""
import hashlib,struct,pathlib
root=pathlib.Path('Examples/Blog/content')
def f(tag,payload):
 if isinstance(payload,str):payload=payload.encode()
 return tag.encode()+b'\0'+str(len(payload)).encode()+b'\0'+payload
def n(tag,value):return f(tag,struct.pack('>Q',value))
backend='27d942c8b0a62d192f616e5bf3578f4b6a89e180'
md=f'markdown-v1/yaml-v1/ext=31/opt=0/require=false/gfm={backend}'
legacy=('limits 8388608 268435456 50000 200000 128\n'
 'collection site document format=toml-v1/perFile schema=schemas/site.schema.json id=none\n  source file(site.toml)\n'
 f'collection posts records format={md} schema=schemas/post.schema.json id=fileStem\n  source directory(posts, *.md)\n  defaults {{"draft":false,"tags":[]}}\n  reference /author -> authors\n  reference /tags/* -> tags\n'
 'collection authors records format=yaml-v1/perFile schema=schemas/author.schema.json id=field(/slug)\n  source directory(authors, *.yaml)\n'
 'collection tags records format=json-v1/array schema=schemas/tag.schema.json id=field(/slug)\n  source file(tags/tags.json)\n'
 'view recentPosts from=posts filter=equals(/draft, false, exclude) sort=[/date descending missing=last] offset=0 limit=5 groupBy=- groupOrder=firstAppearance\n'
 'view postsByTag from=posts filter=equals(/draft, false, exclude) sort=[/date descending missing=last] offset=0 limit=- groupBy=/tags/* groupOrder=key')
files=[]
for col,schema,paths in [('site','schemas/site.schema.json',['site.toml']),('posts','schemas/post.schema.json',['posts/hello.md','posts/release.md','posts/views.md']),('authors','schemas/author.schema.json',['authors/ada.yaml','authors/grace.yaml']),('tags','schemas/tag.schema.json',['tags/tags.json'])]:
 for path in [schema]+paths:files.append(f('file\0'+col+'\0'+path,(root/path).read_bytes()))
filebytes=b''.join(files)
v1=hashlib.sha256(f('configuration',legacy)+filebytes).hexdigest()
print('legacy',v1)
assert v1=='60a015dfd2714b0892167025cad59e39ce00b0686832db205175ede872c31296'
v2=f('configuration.v2',b'')
for k,v in [('maxFileBytes',8388608),('maxTotalBytes',268435456),('maxFiles',50000),('maxEntries',200000),('maxDepth',128),('maxVisitedEntries',200000),('maxVisitedDirectories',50000),('maxTraversalDepth',128),('maxGlobMatchWork',10000000),('maxReferenceWork',10000000),('maxReferenceOccurrences',1000000),('maxViewWork',10000000),('maxGroupMemberships',1000000)]:v2+=n('limit.'+k,v)
v2+=n('collections.count',4)
def txt(tag,value):return f(tag,value)
def flag(tag,value):return f(tag,bytes([value]))
for name,mode,fmt,schema,idcase,pointer,source,defaults,refs in [
 ('site','document','toml-v1/perFile','schemas/site.schema.json','none',None,('file','site.toml',None),None,[]),
 ('posts','records',md,'schemas/post.schema.json','fileStem',None,('directory','posts','*.md'),'{"draft":false,"tags":[]}',[('/author','authors'),('/tags/*','tags')]),
 ('authors','records','yaml-v1/perFile','schemas/author.schema.json','field','/slug',('directory','authors','*.yaml'),None,[]),
 ('tags','records','json-v1/array','schemas/tag.schema.json','field','/slug',('file','tags/tags.json',None),None,[]),
]:
 for k,v in [('collection.name',name),('collection.mode',mode),('collection.format',fmt),('collection.schema',schema),('id.case',idcase)]:v2+=txt(k,v)
 if pointer is not None:v2+=txt('id.pointer',pointer)
 v2+=n('sources.count',1)+txt('source.case',source[0])+txt('source.path',source[1])
 if source[2] is not None:v2+=txt('source.pattern',source[2])
 v2+=flag('source.optional',0)+flag('defaults.present',defaults is not None)
 if defaults is not None:v2+=txt('defaults.value',defaults)
 v2+=n('references.count',len(refs))
 for pattern,target in refs:v2+=txt('reference.pattern',pattern)+txt('reference.target',target)+flag('reference.nullable',0)
v2+=n('views.count',2)
for name,limit,group,order in [('recentPosts',5,None,'firstAppearance'),('postsByTag',None,'/tags/*','key')]:
 v2+=txt('view.name',name)+txt('view.from','posts')+flag('filter.present',1)
 v2+=txt('filter.case','equals')+txt('filter.pointer','/draft')+txt('filter.value','false')+txt('filter.missing','exclude')
 v2+=n('sort.count',1)+txt('sort.pointer','/date')+txt('sort.order','descending')+txt('sort.missing','last')
 v2+=n('view.offset',0)+flag('view.limit.present',limit is not None)
 if limit is not None:v2+=n('view.limit',limit)
 v2+=flag('view.group.present',group is not None)
 if group is not None:v2+=txt('view.group',group)
 v2+=txt('view.groupOrder',order)
v2_digest=hashlib.sha256(v2+filebytes).hexdigest()
print('v2',v2_digest)
assert v2_digest=='e7a5dd81e77e5879ca083d968befaae6c30c885d77206df514f20f787cf1b1d8'
