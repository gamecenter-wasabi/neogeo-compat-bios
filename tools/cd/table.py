"""テストの結果を、ディスク 1 枚 1 行の表（TSV）にする。次の版と比べる時の基準として regress/ に置く。
使い方：table.py 操作テストの出力名 起動テストの出力名 > regress/日付_cd.tsv"""
import sys,re,hashlib,collections
from common import TRACE as W,DISCS
P,S=sys.argv[1:3]
print('番号\tディスク\t終了\t開始までのフレーム\t違う画面の数\tカードの命令→答え（回数）')
for i,d in enumerate(DISCS,1):
    a=W/P/f'{i:02d}';t=(a/'play.txt').read_text(encoding='utf-8');x,y=re.search(r'タイトル (\d+)',t),re.search(r'開始 (\d+)',t)
    n=len({hashlib.md5(p.read_bytes()).hexdigest() for p in (W/S/f'{i:02d}').glob('snapshot/S*.png')})
    c=collections.Counter((k,v) for k,v,w in re.findall(r'CMD=(\d+) ANS=(\w+).*幅=(\w+)',(a/'card.txt').read_text(encoding='utf-8')) if w!='FFFF')     # 語の幅の書き込みは、ゲームが変数を消しているだけ
    bad='Exception' in (a/'out.txt').read_text(errors='replace')
    print(i,re.split(r'[\\/]',d)[-1][:-4],'異常' if bad else '正常',int(y[1])-int(x[1]) if x and y else 'なし',n,' '.join(f'{k}→{v}×{m}' for (k,v),m in sorted(c.items())) or '-',sep='\t')
