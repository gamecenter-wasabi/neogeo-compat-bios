"""cdda.lua の記録を並べる。ゲームが始まった後の命令を、最初の命令からのフレーム数で比べる。
使い方：cddasum.py 出力名1 出力名2 [番号…]。1 件＝「経過フレーム:命令:位置」。命令 3＝再生・読み込み、6＝一時停止、7＝再開"""
import sys
from common import TRACE as W
def g(n,i):
    p=W/n/f'{i:02d}'/'cdda.txt'
    if not p.exists(): return []
    L=[x.split() for x in p.read_text().split('\n') if x]; L=[(int(a),b) for a,b,c in L if int(c)>0]
    return [(a-L[0][0],b[0]+(f':{b[2:4]}:{b[4:6]}.{b[6:8]}' if b[0]=='3' else '')) for a,b in L]
A,B=sys.argv[1:3];N=40        # N＝1 本につき表示する件数の上限
for i in [int(x) for x in sys.argv[3:]] or range(1,74):
    a,b=g(A,i),g(B,i)
    if not a and not b: continue
    m=min(len(a),len(b));k=next((j for j in range(m) if a[j][1]!=b[j][1]),m)     # 命令の並びが何件目まで同じか
    print(f'{i:02d} 同じ並び {k} 件（{len(a)}／{len(b)}）')
    for n,x in((A,a),(B,b)): print('  ',n,' '.join(f'{t}:{c}' for t,c in x[:N]))
