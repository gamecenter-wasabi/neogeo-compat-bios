"""ネオジオ CD のテストの道具が共有する場所の決まり。ほかの道具から import して使う。
場所は tools/local_settings.json か環境変数で決める（書き方は tools/local_settings.py）。
結果のフォルダの中は bios/名前/neocdz/（BIOS）と trace/出力名/番号/（結果）。
シェルスクリプトからは「common.py 項目の名前」で呼び、場所を 1 行で受け取る。"""
import sys,glob,pathlib
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[1]))
from local_settings import place,folder_name
if __name__=='__main__': print(place(sys.argv[1]));sys.exit()
W=pathlib.Path(place('cd_tmp'))
TRACE=W/'trace'
MAME=place('mame')                                      # 確認に使ったのは MAME 0.276
DISCS=sorted(glob.glob(glob.escape(place('cd_discs'))+'/*.chd'))     # 番号は名前の順で 1 から
if hasattr(sys.stdout,'reconfigure'): sys.stdout.reconfigure(encoding='utf-8')
def disc_numbers(a):
    """引数のディスクの番号を調べて返す（書いていなければ全部）。0 や負の数で別のディスクを選ばないように、使う前に全部調べる。"""
    if not DISCS: sys.exit('ディスク（*.chd）が見つかりません。cd_discs の場所を確かめてください')
    n=[int(x) for x in a] or list(range(1,len(DISCS)+1))
    if len(set(n))<len(n) or not all(1<=i<=len(DISCS) for i in n): sys.exit(f'ディスクの番号は 1〜{len(DISCS)} で、同じ番号は 1 回だけ書いてください')
    return n
