"""ディスク（CHD）のファイルの一覧を ISO 9660 の目次から読み、件数・IPL.TXT の行数・512 件目より後ろにある特別なファイルを表にする。
使い方：discinfo.py 作業フォルダ [番号…]。chdman で必要な所だけを、作業フォルダの中に作る一時フォルダへ取り出して読み、終わったら消す。
数えるのは、ルートディレクトリの直下のファイルだけ。"""
import sys,subprocess,pathlib,struct,re,tempfile
from concurrent.futures import ThreadPoolExecutor
from common import DISCS,place,disc_numbers
CHDMAN=place('chdman');N=disc_numbers(sys.argv[2:])
TMP=tempfile.TemporaryDirectory(dir=sys.argv[1]);W=pathlib.Path(TMP.name)   # 既にあるファイルを上書きしないための、この実行だけのフォルダ
def one(i):
    b=W/f'd{i}.bin'
    def get(l,n):                               # l 番のフレームから n フレームを取り出す
        subprocess.run([CHDMAN,'extractraw','-i',DISCS[i-1],'-o',str(b),'-f','-isb',str(2448*l),'-ib',str(2448*n)],capture_output=True,check=True)
        d=b.read_bytes();b.unlink();return d
    d=get(0,400)
    def cut(x):                                 # CHD の 1 フレームは 2448 バイト（データ 2352＋サブチャンネル 96）。生の形なら先頭の 16 バイトを飛ばす
        o=16 if x[:4]==b'\x00\xff\xff\xff' else 0;return x[o:o+2048]
    def sec(l): return cut(d[l*2448:l*2448+2352]) if (l+1)*2448<=len(d) else cut(get(l,1))
    pvd=next((sec(l) for l in range(14,20) if sec(l)[1:6]==b'CD001'),None)
    if pvd is None: return i,None
    root,size=struct.unpack('<I',pvd[158:162])[0],struct.unpack('<I',pvd[166:170])[0];f=[]
    for l in range(root,root+(size+2047)//2048):
        s=sec(l);p=0
        while p<2048 and s[p]:
            n=s[p+33:p+33+s[p+32]]
            if not s[p+25]&2: f.append((n.decode('latin1').split(';')[0],struct.unpack('<I',s[p+2:p+6])[0]))
            p+=s[p]
    ipl=next((sec(l) for n,l in f if n.upper()=='IPL.TXT'),b'');t=ipl.split(b'\x1a')[0].split(b'\0')[0].decode('latin1')
    return i,len(f),len([x for x in re.split(r'[\r\n]+',t) if x.strip()]),f,t
if __name__=='__main__':
    with ThreadPoolExecutor(6) as e: R=list(e.map(one,N))
    for r in R:
        if r[1] is None: print(r[0],'目次を読めない');continue
        i,n,m,f,t=r;ext={}
        for x,_ in f[512:]: ext[x.rsplit('.',1)[-1]]=ext.get(x.rsplit('.',1)[-1],0)+1
        print(f'{i:02d} ファイル {n} IPL の行 {m}',f'513 件目からの拡張子 {ext}' if ext else '')
