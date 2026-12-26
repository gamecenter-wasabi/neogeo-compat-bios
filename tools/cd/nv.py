"""操作テストの後の内蔵バックアップ RAM の一覧（番号・ゲームの番号・最初の区画）を並べる。使い方：nv.py 出力名…"""
import sys
from common import TRACE as W
def g(n,i):
    r=[]
    for p in (W/n/f'{i:02d}'/'nvram').rglob('*'):
        if not p.is_file(): continue
        d=p.read_bytes()
        if len(d)==16384: d=d[1::2] if d[0::2].count(d[0])==8192 else d[0::2]   # 奇数番地だけがデータ
        if len(d)!=8192: r.append(f'{p.name}:{len(d)}'); continue
        # 一覧は 1 番地おき＝詰めた 8KB では +$40 から 4 バイトずつ
        ok=d[0x20:0x30:2][:7]; e=[(d[a],d[a+1]<<8|d[a+2],d[a+3]) for a in range(0x40,0x240,4) if d[a]!=0xff]
        r.append((bytes(ok),[(x,f'{y:04X}',z) for x,y,z in e][:6],len(e)))
    return r
for i in range(1,74):
    r=[g(n,i) for n in sys.argv[1:]]
    if any(r): print(f'{i:02d}',' | '.join(map(str,r)))
