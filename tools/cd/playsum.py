"""play.lua の結果を並べる。使い方：playsum.py 出力名…"""
import sys,re
from common import TRACE as W
def g(n,i):
    p=W/n/f'{i:02d}'/'play.txt'
    if not p.exists(): return '記録なし',None
    t=p.read_text(encoding='utf-8');a=re.search(r'タイトル (\d+)',t);b=re.search(r'開始 (\d+)',t)
    return (f'{int(b[1])-int(a[1]):5d}' if b else '  ―  ') if a else 'タイトルなし',bool(b)
N=[x for x in sys.argv[1:] if x!='-a'];c=[0]*len(N)
for i in range(1,74):
    r=[g(n,i) for n in N]
    for k,x in enumerate(r): c[k]+=bool(x[1])
    if len({x[1] for x in r})>1 or '-a' in sys.argv: print(f'{i:02d}',' | '.join(x[0] for x in r))
print('始まった数',dict(zip(N,c)))
