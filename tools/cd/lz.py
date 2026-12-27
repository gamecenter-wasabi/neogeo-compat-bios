"""起動画面と CD プレーヤーの絵を圧縮する。戻すのは splash.s の sp_unpack（単位 4 バイト）と player.s の pl_unpack（単位 2 バイト）。
形：{そのまま写す数 1 バイト, 前の所から写す数 1 バイト} の後に、そのまま写す中身と、（写す数が 0 でなければ）何バイト前から写すかの 1 語。
両方 0 で終わり。数の単位 u は 4 バイト（絵の 8 ドット 1 行分）か 2 バイト（その半分）。2 バイトの方が小さくなるが、戻すのに時間がかかる。"""
import struct
def pack(b):
    """b（長さは 4 の倍数）を圧縮する。いちばん長く一致する所を選んでいき、1 つ先の方が長ければそちらを待つ。
    起動画面の絵に使う。圧縮のしかたを変えると、戻す時間が変わって起動のタイミングがずれ、ゲームの進み方（対戦相手など）も変わるので、変えない。"""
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
def pack_small(b,u=2):
    """b（長さは u の倍数）を圧縮する。後ろから順に「ここから終わりまでの大きさ」を見積もり、pack より小さくなる分け方を選ぶ（255 個を超えて続けて書く時の見出しは数えていない）。CD プレーヤーの絵に使う。"""
    w=[b[i:i+u] for i in range(0,len(b),u)];n=len(w);last={};prev=[-1]*n     # last・prev＝同じ 2 行が前に出た場所のつながり
    size,back=[0]*n,[0]*n                       # それぞれの行から、前の所と一致する最長の行数と、何行前か
    for i in range(n-1):
        q=(w[i],w[i+1]);j=last.get(q,-1);k=0;m=0
        while j>=0 and i-j<65536//u and k<3000 and m<255:                     # 65536 バイトより前は、1 語で表せない
            if i+m<n and w[j+m]==w[i+m]:                                      # 今の最長を超えそうな所だけを数える
                l=0
                while l<255 and i+l<n and w[j+l]==w[i+l]: l+=1
                if l>m: m=l;back[i]=i-j
            j=prev[j];k+=1
        size[i]=m;prev[i]=last.get(q,-1);last[q]=i
    run=[0]*(n+1);step=[0]*(n+1)                # run＝見出しの 2 バイトを払った後の、残りの最小の大きさ。step＝ここから写す行数（0＝そのまま書く）
    for i in range(n-1,-1,-1):
        run[i]=u+run[i+1]
        for l in range(2,size[i]+1):
            v=2+(2+run[i+l] if i+l<n else 0)
            if v<run[i]: run[i]=v;step[i]=l
    o=bytearray();lit=[];i=0
    def put(l,d):
        while len(lit)>255: o.extend(bytes((255,0))+b''.join(lit[:255]));del lit[:255]
        if lit or l: o.extend(bytes((len(lit),l))+b''.join(lit)+(struct.pack('>H',d*u) if l else b''));lit.clear()
    while i<n:
        if step[i]: put(step[i],back[i]);i+=step[i]
        else: lit.append(w[i]);i+=1
    put(0,0);return bytes(o+b'\0\0')
def unpack(c,u=4):
    """確認用。sp_unpack・pl_unpack と同じ手順で戻す。形がおかしければ止まる。"""
    o=bytearray();i=0
    while c[i] or c[i+1]:
        a,l=c[i],c[i+1];i+=2;o+=c[i:i+a*u];i+=a*u
        if l:
            d=struct.unpack('>H',c[i:i+2])[0];i+=2
            assert 0<d<=len(o) and d%2==0,'写す元の距離がおかしい'       # 奇数の番地を 2 バイトで読むと、68000 が止まる
            for _ in range(l*u): o.append(o[-d])
    assert i+2==len(c),'終わりの印の後ろに余りがある'
    return bytes(o)
