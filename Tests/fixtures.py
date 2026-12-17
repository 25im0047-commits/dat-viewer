"""Generate inert fixtures using only the standard library."""
from struct import pack
from pathlib import Path
import sys, zlib, io, zipfile
base = Path(sys.argv[1])
base.mkdir(parents=True,exist_ok=True)
def u(i): return pack('<I',i)
def attr(tag,data,level=1):
    return pack('<BII',level,tag,len(data))+data+pack('<H',sum(data)&65535)
def prop(key,value):
    t=258
    if isinstance(value,str): t,value=31,(value+'\0').encode('utf-16le')
    return pack('<HHII',t,key,1,len(value))+value+b'\0'*(-len(value)%4)
def attachment(name,content,ansi=False,propdata=False):
    a=attr(0x69002,pack('<HIHHI',1,0xffffffff,32,32,0),2)
    if not propdata: a+=attr(0x6800f,content,2)
    a+=attr(0x18010,(name if ansi else "FILE.DAT").encode('cp932')+b'\0',2)
    if not ansi:
        a+=attr(0x69005,u(2 if propdata else 1)+prop(0x3707,name)+(prop(0x3701,content) if propdata else b''),2)
    return a
def chunk(key,data):
    return pack('>I',len(data))+key+data+pack('>I',zlib.crc32(key+data))
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',pack('>IIBBBBB',480,300,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(b'\0'+b''.join(bytes([30+x//4,100+y//3,200+x//10]) for x in range(480)) for y in range(300))))+chunk(b'IEND',b'')
pdf=b'%PDF-1.4\n'
offsets=[]
stream=b'0.08 0.33 0.75 rg 0 240 400 60 re f BT /F1 24 Tf 28 180 Td (DAT Viewer) Tj 0 -44 Td /F1 16 Tf (Local PDF preview) Tj ET'
for i,o in enumerate([b'/Type /Catalog /Pages 2 0 R',b'/Type /Pages /Kids [3 0 R] /Count 1',b'/Type /Page /Parent 2 0 R /MediaBox [0 0 400 300] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >>',b'/Length %d >>\nstream\n'%len(stream)+stream+b'\nendstream',b'/Type /Font /Subtype /Type1 /BaseFont /Helvetica'],1):
    offsets.append(len(pdf)); pdf+=b'%d 0 obj\n<< '%i+o+(b'' if i==4 else b' >>')+b'\nendobj\n'
xref=len(pdf)
pdf+=b'xref\n0 6\n0000000000 65535 f \n'+b''.join(b'%010d 00000 n \n'%i for i in offsets)+b'trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n'%xref
root=pack('<IH',0x223e9f78,42)+attr(0x89006,u(65536))+attr(0x69007,u(932)+u(0))
msg=root+attr(0x78008,b'IPM.Note\0')+attr(0x69003,u(3)+prop(55,'資料をお送りします')+prop(0xc1a,'テスト 太郎')+prop(0x1000,'ファイルをご確認ください。'))
parts=[('資料.pdf',pdf),('写真.png',png),('日本語.txt','こんにちは'.encode('cp932')),('資料.pdf',pdf+b'\n'),('../../外部.txt',b'safe'),('C:\\temp\\data.json',b'{"ok":true}'),('test.command',b'# inert sample'),('空.txt',b'')]
dat=msg
for i,(name,content) in enumerate(parts):
    dat+=attachment(name,content,i==2,i==1)
    (base/str(i)).write_bytes(content)
for name,content in [('winmail',dat),('添付なし',msg),('破損',dat[:-5]),('不正長',msg+b'\2'+u(0x6800f)+u(0xffffffff)),('空',b''),('不明',bytes(range(256))),('危険',b'<html><script>alert(1)</script></html>'),('CSV',b'a,b\n1,2\n'),('XML',b'<root>data</root>'),('JSON',b'{"a":2}'),('画像',png),('図面',pdf),('badcheck',msg[:-1]+bytes([msg[-1]^1])),('badprops',msg+attr(0x69003,u(0xffffffff))),('境界',b'A'*(262144-1)+b'needle')]:
    (base/(name+'.dat')).write_bytes(content)
for name in ['docx','xlsx','pptx','zip','bomb']:
    with zipfile.ZipFile(base/(name+'.dat'),'w',zipfile.ZIP_DEFLATED) as z:
        if name=='bomb': z.writestr('x',b'0'*3000000)
        else:
            z.writestr('[Content_Types].xml','<Types/>')
            z.writestr(dict(docx='word/document.xml',xlsx='xl/workbook.xml',pptx='ppt/presentation.xml').get(name,'test'),'<w:p><w:r><w:t>日本語 &amp; Word</w:t></w:r></w:p>')
with open(base/'大容量.dat','wb') as f:
    f.seek(8*1024**3); f.write(b'END')
