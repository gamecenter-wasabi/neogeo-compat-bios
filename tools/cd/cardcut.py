"""保存の途中のどこで電源が切れても、データが残るかを検査する。cardlog.lua の記録（始めの中身と、書き込みの順番）を使う。
使い方：cardcut.py 出力名 番号…
書き込みを 1 バイトずつ進め、そのたびに BIOS と同じ手順（CFAT か控えの正しい方を選ぶ）で一覧と全部のデータを読む。
1 回の保存の始まりから終わりまでの間、それぞれのデータは「保存前の中身」か「保存後の中身」のどちらかでなければならない。"""
import sys
from common import TRACE
def read(m):                                        # 内蔵バックアップ RAM の 8KB → {(ゲーム, 番号): 中身}。表が両方だめなら None
    f,g=m[0x240:0x2c0],m[0x2c0:0x340]
    if sum(f)&255==m[13]: t=f
    elif sum(g)&255==m[14]: t=g
    else: return None
    o={}
    for i in range(128):
        e=m[0x40+i*4:0x44+i*4]
        if e[0]==255: continue
        k=(e[1]<<8|e[2],e[0])
        d=b'';b=e[3];n=0
        while 13<=b<128 and n<128:
            if t[b]==0: o[k]='空きの区画を指している'; break
            d+=bytes(m[b*64:b*64+64]);b=t[b];n+=1
        else: o[k]=d
        if k in o and n==0: o[k]='区画の番号が正しくない'
    return o
for i in sys.argv[2:]:
    p=TRACE/sys.argv[1]/f'{int(i):02d}';m=bytearray((p/'card0.bin').read_bytes());jobs=[[]]
    for l in (p/'cardw.txt').read_text(encoding='utf-8').split('\n'):
        if l=='終わり': jobs.append([])
        elif l: jobs[-1].append(tuple(int(x,16) for x in l.split()))
    bad=n=saves=0
    for j in jobs:
        if not j: continue
        a=read(m);e=bytearray(m)
        for x,v in j: e[x]=v
        z=read(e);saves+=1
        for x,v in j:
            m[x]=v;n+=1;c=read(m)
            ok=c is not None and a is not None and all(c.get(k) in (a.get(k),z.get(k)) for k in set(a)|set(z)|set(c))
            if not ok:
                bad+=1
                if bad<=3: print('   だめな時点：',hex(x),v,None if c is None else {k:(w if isinstance(w,str) else len(w)) for k,w in c.items()})
    print(f'{int(i):02d} 書き込みのある処理 {saves} 回、電源が切れる時点 {n} 通りのうち、データが残らない時点 {bad}')
