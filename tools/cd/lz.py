"""起動画面の絵を圧縮する。戻すのは splash.s の sp_unpack。make_splash.py が使う。
形：{そのまま写す数 1 バイト, 前の所から写す数 1 バイト} の後に、そのまま写す中身と、（写す数が 0 でなければ）何バイト前から写すかの 1 語。
両方 0 で終わり。数の単位は 4 バイト（絵の 8 ドット 1 行分）で、68000 が 1 命令で写せる大きさに合わせてある。"""
import struct
def pack(b):
    """b（長さは 4 の倍数）を圧縮する。いちばん長く一致する所を選んでいき、1 つ先の方が長ければそちらを待つ。"""
    w=[b[i:i+4] for i in range(0,len(b),4)];n=len(w);last={};prev=[-1]*n     # last・prev＝同じ 2 行が前に出た場所のつながり
    def find(i):
        if i+1>=n: return 0,0
        best=(0,0);j=last.get((w[i],w[i+1]),-1);k=0
        while j>=0 and i-j<16384 and k<400:                                   # 16384 行＝65536 バイトより前は、1 語で表せない
            l=0
            while l<255 and i+l<n and w[j+l]==w[i+l]: l+=1
            if l>best[0]: best=(l,i-j)
            j=prev[j];k+=1
        return best
    def add(i):
        if i+1<n: q=(w[i],w[i+1]);prev[i]=last.get(q,-1);last[q]=i
    o=bytearray();lit=[];i=0
    def put(l,d):
        while len(lit)>255: o.extend(bytes((255,0))+b''.join(lit[:255]));del lit[:255]
        if lit or l: o.extend(bytes((len(lit),l))+b''.join(lit)+(struct.pack('>H',d*4) if l else b''));lit.clear()
    m=find(0)
    while i<n:
        add(i);nx=find(i+1) if i+1<n else (0,0)
        if m[0]>=2 and nx[0]<=m[0]:
            for q in range(i+1,i+m[0]): add(q)
            put(*m);i+=m[0];m=find(i) if i<n else (0,0)
        else: lit.append(w[i]);i+=1;m=nx
    put(0,0);return bytes(o+b'\0\0')
def unpack(c):
    """確認用。sp_unpack と同じ手順で戻す。"""
    o=bytearray();i=0
    while c[i] or c[i+1]:
        a,l=c[i],c[i+1];i+=2;o+=c[i:i+a*4];i+=a*4
        if l:
            d=struct.unpack('>H',c[i:i+2])[0];i+=2
            for _ in range(l*4): o.append(o[-d])
    return bytes(o)
