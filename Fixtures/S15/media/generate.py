"""Author deterministic tiny binary inputs only; not a decoder qualification test."""
from pathlib import Path
import json,hashlib,struct,zlib
from PIL import Image,features
R=Path(__file__).resolve().parent
if Image.__version__!='12.3.0':raise SystemExit('Fixture authoring baseline requires Pillow 12.3.0; do not silently rewrite golden bytes')
im=Image.new('RGB',(2,2));im.putdata([(0,32,128),(255,255,255),(0,32,128),(255,255,255)])
formats=[('png','PNG',{'compress_level':9,'optimize':False}),('jpg','JPEG',{'quality':90,'subsampling':0,'optimize':False,'progressive':False}),('gif','GIF',{'optimize':False}),('webp','WEBP',{'lossless':True,'quality':100,'method':6}),('avif','AVIF',{'quality':90,'speed':0,'max_threads':1})]
rows=[]
def record(p,expected,media):
 b=p.read_bytes();rows.append({'file':p.name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'requestedMedia':media,'expected':expected,'decoderExecution':'planned_not_executed'})
for ext,fmt,options in formats:
 p=R/('static-2x2.'+ext);im.save(p,format=fmt,**options);data=p.read_bytes();media='image/'+('jpeg' if ext=='jpg' else ext)
 record(p,'accept only after actual full native decode/frame/framing/allocation/profile predicates;2x2,one static frame',media)
 for suffix,bad in [('trailing',data+b'\x00'),('truncated',data[:-3])]:
  q=R/('static-2x2-'+suffix+'.'+ext);q.write_bytes(bad);record(q,'reject malformed/incomplete terminal framing;no useful-prefix success',media)
second=Image.new('RGB',(2,2),(255,0,0))
for ext,fmt,opts in [('gif','GIF',{'optimize':False}),('webp','WEBP',{'lossless':True,'quality':100,'method':6})]:
 p=R/('animated-2frames.'+ext);im.save(p,format=fmt,save_all=True,append_images=[second],duration=[100,100],loop=0,**opts);record(p,'reject static-image profile:animation/two frames;never first-frame success','image/'+ext)
data=bytearray((R/'static-2x2.png').read_bytes());assert data[12:16]==b'IHDR';data[16:20]=struct.pack('>I',4097);data[29:33]=struct.pack('>I',zlib.crc32(data[12:29])&0xffffffff)
p=R/'oversize-IHDR.png';p.write_bytes(data);record(p,'reject width4097>4096 before output allocation;valid IHDR CRC does not waive dimensions','image/png')
versions={}
for f in ['jpg','webp','avif','zlib']:
 try:versions[f]=features.version(f)
 except (ValueError,TypeError):versions[f]=None
manifest={'profile':'scc-media-fixture-inputs-v1','authoring':'new S15 synthetic2x2 inputs encoded locally;not source decoder qualification','PillowVersion':Image.__version__,'encoderLibraryVersions':versions,'generatorSHA256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'formatOptions':{ext:opts for ext,fmt,opts in formats},'files':rows,'runtimeDependency':'Pillow is fixture-authoring only;native implementation tests consume committed bytes,not Pillow decode results'}
(R/'inventory.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('Encoded fixture inputs:',len(rows),'No Content decoder qualification executed')
