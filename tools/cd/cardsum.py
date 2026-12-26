"""save.lua の記録を、命令ごとの回数と答えにまとめる。使い方：cardsum.py 出力名…
命令：0 初期化・1 検索・2 読み・3 書き・4 削除・5 題名・6 名前を書く・7 名前を読む。答え 00＝成功、82＝データなし。"""
import sys,re,collections
from common import TRACE
for i in range(1,74):
    r=[]
    for n in sys.argv[1:]:
        p=TRACE/n/f'{i:02d}'/'card.txt'; c=collections.Counter()
        if p.exists():
            for a,b,w in re.findall(r'CMD=(\d+) ANS=(\w+).*幅=(\w+)',p.read_text(encoding='utf-8')):
                if w!='FFFF': c[f'{a}→{b}']+=1        # 語の幅の書き込みは、ゲームが変数を消しているだけ
        r.append(' '.join(f'{k}×{v}' for k,v in sorted(c.items())) or '―')
    if any(x!='―' for x in r): print(f'{i:02d}',' | '.join(r))
