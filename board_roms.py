"""BIOS のほかに MAME が必要とする、本体の基板の ROM 2 つを作る。build.sh と build_cd.sh が呼ぶ。
使い方：board_roms.py 出力のフォルダ [sfix]
作る物：
  000-lo.lo  キャラクターを縦に縮める時に、どの行を表示するかの表（CD 版と MVS 版で同じ物。計算で作る）
  sfix.sfix  本体側の文字の絵（MVS だけ。sfix と書いた時に作る）。字は screen_data.s の自作の字、メダルは下の計算で描く
"""
from math import cos, hypot, pi, sin
from pathlib import Path
import re, sys

HERE = Path(__file__).resolve().parent


def shrink_table():
    """縮小の表を返す。256 バイトが 1 組で、組の番号 z の時に z＋1 行を表示する。組の中は、表示する行の番号を上から並べ、残りを 255 で埋める。"""
    flip = lambda v: int(f"{v:04b}"[::-1], 2) ^ 8                # 4 ビットの並びを逆にして、8 の位を反転する
    # 高さを 1 ずつ増やす時に、足していく行の順番。上位と下位の 4 ビットを入れ替えて逆に並べると、間の行から均等に増える。
    # ゲームの絵が本物と同じ形に縮むように、本物の表と同じ順番になる計算にしてある（表の全体が本物と一致する）
    order = [flip(k & 15) << 4 | flip(k >> 4) for k in range(256)]
    half = b"".join(bytes(sorted(order[:z + 1])).ljust(256, b"\xff") for z in range(256))
    return half * 2                                              # ROM は 128KB で、同じ 64KB が 2 回入る


def pack(px):
    """8×8 の色の番号（px[行][列]）を、FIX のタイル 32 バイトにする。横 2 ドットが 1 バイトで、4・5、6・7、0・1、2・3 列目の順に並ぶ。"""
    return bytes(px[y][c] | px[y][c + 1] << 4 for c in (4, 6, 0, 2) for y in range(8))


def letters():
    """screen_data.s の自作の字（ASCII $20〜$7F）を読み、{文字: 8×8 の 0 か 1} を返す。"""
    data = bytes(int(x, 16) for x in re.findall(r"0x([0-9a-f]{2})", (HERE / "screen_data.s").read_text(encoding="utf-8").split("font_tiles:")[1]))[:96 * 32]
    out = {}
    for i in range(96):
        t = data[i * 32:i * 32 + 32]
        px = [[0] * 8 for _ in range(8)]
        for k, c in enumerate((4, 6, 0, 2)):                     # pack の逆
            for y in range(8):
                px[y][c], px[y][c + 1] = t[k * 8 + y] & 15, t[k * 8 + y] >> 4
        out[chr(0x20 + i)] = px
    return out


def medal(x, y):
    """メダルの中心から横 x・縦 y の点の色の番号を返す。色はゲームが決める（1〜5＝明るい金〜茶、13・14＝青、15＝黒。0 は put が黒に塗る）。"""
    r = hypot(x, y)
    if r > 34:                                                   # 半径 34 ドット。ゲームがタイルを置く範囲に収まる大きさ
        return 0
    if r > 28:                                                   # 金の縁。左上を明るく、右下を暗くする
        return 5 if r > 33 or r < 29 else 1 + min(3, int((x + y) / r * 1.4 + 1.99))
    # 五角の星：点が、中心と隣り合う頂点・谷を結ぶ三角形のどれかに入っているかを調べる
    p = [((24, 10)[k % 2] * sin(pi * k / 5), -(24, 10)[k % 2] * cos(pi * k / 5)) for k in range(11)]   # 頂点は半径 24、谷は 10
    for k in range(10):
        (ax, ay), (bx, by) = p[k], p[k + 1]
        d = ax * by - ay * bx
        u, v = (x * by - y * bx) / d, (ax * y - ay * x) / d
        if u >= 0 and v >= 0 and u + v <= 1:
            return 1 if k % 2 else 3                             # 面を 1 つおきに暗くして、立体に見せる
    return 13 if y < 0 else 14                                   # 地の青


def fix_rom():
    """本体側の文字の ROM（タイル 4096 枚）を返す。何も置かない所は透明にする。
    字や絵の周りは透明にせず、色 2（英数字）か色 15（$B00 から）で塗る。前の画面のキャラクターが後ろに残っていても、隠せるようにするため。"""
    rom = bytearray(131072)
    font = letters()

    def put(number, px, back):                                   # back＝色 0（透明）の点を塗り替える色
        rom[number * 32:number * 32 + 32] = pack([[v or back for v in row] for row in px])

    # 英数字。8×8 を $020〜$07F に、縦 2 倍にした 8×16 の上半分を $120〜$17F、下半分を $220〜$27F に置く
    for ch, px in font.items():
        put(ord(ch), px, 2)
        tall = [row for row in px for _ in (0, 1)]
        put(0x100 + ord(ch), tall[:8], 2)
        put(0x200 + ord(ch), tall[8:], 2)

    # $914〜$91E：設定画面のハードウェアテスト（hwtest.s）の絵。本物の ROM では何も無い番号なので、ゲームが使う絵と重ならない
    for i, (top, left) in enumerate(((1, 1), (1, 0), (0, 1))):   # 格子：上の端の横線と、左の端の縦線
        put(0x914 + i, [[int(top and y == 0 or left and x == 0) for x in range(8)] for y in range(8)], 2)
    for i in range(8):                                           # 塗りつぶし。色番号 3〜10
        put(0x917 + i, [[3 + i] * 8] * 8, 2)

    # $B00〜$B68：リアルバウト餓狼伝説 2 が、海外の設定の起動の時に約 3 秒だけ使う。番号と置き場所はゲームが決めている。
    # 上にメダル（(段, 左端の列, 最初の番号, 枚数)。中心は 156 ドット目・100 ドット目）、下に 2 行の文が出る
    for row, col, first, count in ((7, 19, 0xB01, 1), (8, 16, 0xB02, 7), (9, 16, 0xB09, 7), (10, 15, 0xB10, 9), (11, 15, 0xB19, 9), (12, 15, 0xB22, 9),
                                   (13, 15, 0xB2B, 9), (14, 15, 0xB34, 9), (15, 16, 0xB3D, 7), (16, 16, 0xB44, 7), (17, 19, 0xB4B, 1)):
        for i in range(count):
            put(first + i, [[medal((col + i) * 8 + x + 0.5 - 156, row * 8 + y + 0.5 - 100) for x in range(8)] for y in range(8)], 15)
    # 文の字。ゲームが指定する番号ごとに字を置くので、同じ字が 2 つの番号に入る事もある（空白は $B00）。上から下へ、明るい金から茶に変える
    put(0xB00, font[" "], 15)
    shade = (1, 1, 1, 2, 2, 3, 4, 5)
    for i, ch in enumerate("\"WINERDO'TUSG\"WILLIAM.I,CFBI "):
        put(0xB4C + i, [[shade[y] if v else 0 for v in row] for y, row in enumerate(font[ch])], 15)
    return bytes(rom)


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    (folder / "000-lo.lo").write_bytes(shrink_table())
    if "sfix" in sys.argv[2:]:
        (folder / "sfix.sfix").write_bytes(fix_rom())
