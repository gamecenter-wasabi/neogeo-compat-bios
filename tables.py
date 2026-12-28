"""BIOS の $2000〜$42FF に、公開の呼び出し形式が求める角度・距離・正弦の表と、ゲームが乱数に使う表を計算で入れる。build.sh と build_cd.sh が呼ぶ。
使い方：tables.py 元のファイル 出力 大きさ（バイト、16 進）"""
from math import atan2, hypot, pi, sin
from pathlib import Path
from struct import pack
import sys

base = bytearray(Path(sys.argv[1]).read_bytes())
# 0x2000～0x42FFが表の場所。別データがあれば上書きしない。
if len(base) != int(sys.argv[3], 16) or base[0x2000:0x4300] != b"\xff" * 0x2300:
    raise SystemExit("BIOSの大きさか、表のための空き領域が一致しません。")
# 横と縦ともに0～63。角度は半周128の単位、距離はピクセル単位に丸める。
angle = bytes(
    64 if x == 0 else int(atan2(y, x) * 128 / pi + 0.5)
    for y in range(64) for x in range(64)
)
distance = bytes(
    int(hypot(x, y) + 0.5)
    for y in range(64) for x in range(64)
)
# 正弦の半波128語を16ビットの小数として並べる。
# 頂点i=64は、これまでのゲーム試験で使った互換版の1を変えない。
sine = b"".join(
    pack(">H", 1 if i == 64 else min(65535, int(sin(pi * i / 128) * 65536 + 0.5)))
    for i in range(128)
)


def random_table():
    """$4200 に置く 256 個の値（0〜255 が 1 回ずつ）を作って返す。ゲームは、先頭から順に読んで乱数に使う。

    天外魔境 真伝は、下 4 ビットが望みの値になるまで、行動を選び直す。選び直すたびに 16 個（かその倍数）を使うと、
    「73 ずつ足す」ような表では毎回同じ下 4 ビットだけを調べ続け、対戦の途中で止まる（CD 版 v1.4・MVS 版 v1.3・AES 版 v1.2 までの不具合）。
    そこで、16 個を 1 行として 16 行並べ、どの列にも、下 4 ビットの 0〜15 が 1 回ずつ出るようにする。ほかは、ばらばらに並べる。
    """
    state = 20261228                             # 並べ替えの種。値に意味は無い（この日付を使った）

    def shuffled():
        """0〜15 を並べ替えて返す。Python の版が変わっても同じ表になるように、乱数は自分で計算する。"""
        nonlocal state
        order = list(range(16))
        for i in range(15, 0, -1):
            state = (state * 1103515245 + 12345) & 0x7fffffff    # よく知られた線形合同法。下のビットは周期が短いので、上の 15 ビットを使う
            j = (state >> 16) % (i + 1)
            order[i], order[j] = order[j], order[i]
        return order

    columns = [shuffled() for _ in range(16)]    # 列ごとの、下 4 ビットの順番
    high = [shuffled() for _ in range(16)]       # 下 4 ビットの値ごとの、上 4 ビットの順番。1 つずつ使うので、同じ値は 2 回出ない
    low = [columns[c][r] for r in range(16) for c in range(16)]
    return bytes(high[v].pop() << 4 | v for v in low)


base[0x2000:0x4300] = angle + distance + sine + sine + random_table()
Path(sys.argv[2]).write_bytes(base)
