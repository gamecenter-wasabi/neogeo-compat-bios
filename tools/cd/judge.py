"""all.py + shots.lua の画面から、ゲームごとの状態を表にし、BIOS を縦に並べた比較の画像を作る。
使い方：judge.py 出力名…（最初が基準）。状態：動き＝後ろ半分の違う画面の数、黒・赤＝1 色だけの画面の数"""
import sys,glob,hashlib
from PIL import Image,ImageDraw
from common import TRACE as W
from concurrent.futures import ThreadPoolExecutor
N=sys.argv[1:];T={}
def load(n,i):
    r=[]
    for p in sorted(glob.glob(f'{W}/{n}/{i:02d}/**/*.png',recursive=True)): r.append(Image.open(p).convert('RGB'))
    return r
rows=[]
with ThreadPoolExecutor(8) as e: IMG={(n,i):e.submit(load,n,i) for n in N for i in range(1,74)}     # 画像の読み込みを同時に行う
for i in range(1,74):
    c=[]
    for n in N:
        L=IMG[n,i].result();h=[hashlib.md5(x.tobytes()).hexdigest() for x in L];k=len(L)//2
        flat=sum(len(x.resize((40,28)).getcolors(1200))<3 for x in L[k:])
        T[n,i]=L;c.append(f'{len(set(h[k:])):3d}/{len(L)-k:2d} 単色{flat:2d}')
    rows.append((i,c))
print('番号 '+' | '.join(f'{n:16s}' for n in N))
for i,c in rows: print(f'{i:02d}   '+' | '.join(c))
g=8
for s in range(1,74,g):
    S=Image.new('RGB',(16*102+20,g*len(N)*73))
    d=ImageDraw.Draw(S)
    for r,i in enumerate(range(s,min(74,s+g))):
        for q,n in enumerate(N):
            L=T[n,i];y=(r*len(N)+q)*73
            d.text((1,y+25),f'{i}',fill=(255,255,0) if q==0 else (0,255,255))
            for x in range(16):
                if L: S.paste(L[min(len(L)-1,(x+1)*len(L)//16-1 if len(L)>=16 else x)].resize((100,70)),(20+x*102,y))
    S.save(W/f'cmp_{N[-1]}_{s:02d}.png')
