"""BIOS のほかに MAME が必要とする、本体の基板の ROM 2 つを作る。build.sh と build_cd.sh が呼ぶ。
使い方：board_roms.py 出力のフォルダ [sfix]
作る物：
  000-lo.lo  キャラクターを縦に縮める時に、どの行を表示するかの表（CD 版と MVS 版で同じ物。計算で作る）
  sfix.sfix  本体側の文字の絵（MVS だけ。sfix と書いた時に作る）。英数字は screen_data.s、日本語は kana.txt の自作の字、絵は下の計算で描く
"""
from math import cos, hypot, pi, sin
from pathlib import Path
from unicodedata import normalize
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


HOW_TILE, HOW_COLS, HOW_ROWS = 0x280, 36, 27                     # 遊び方の説明の絵。howto.s の HT_TILE・HT_COLS・HT_ROWS と合わせる


def how_to(x, y):
    """遊び方の説明の画面の絵で、左から x・上から y の点の色の番号を返す。色は howto.s の ht_colors が決める。
    上に題名の枠、中央に操作盤（左がレバー、右が A〜D のボタン）、下に説明の文の枠。枠の位置は、ゲームが文を書く場所に合わせる。"""
    def box(left, top, right, bottom, r):
        """角の丸い四角の、縁から内側への深さ。外は負の数"""
        dx, dy = max(left + r - x, x - (right - r), 0), max(top + r - y, y - (bottom - r), 0)
        return r - hypot(dx, dy) if dx or dy else min(x - left, right - x, y - top, bottom - y)

    # 文の枠 2 つ。内側から外側へ、明るい青・青・暗い青（色 1〜3）
    for area in ((18, 8, 150, 39, 6), (18, 138, 270, 214, 6)):
        d = box(*area)
        if 0 <= d < 5:
            return 3 if d < 1 else 2 if d < 3 else 1
    d = box(6, 42, 282, 134, 9)                                  # 操作盤。色 1＝面、2＝明るい縁、3＝暗い縁、4＝黒
    if d < 0 or not 40 <= y < 136:
        return 0
    if d < 1:
        return 4
    if d < 3:
        return 2 if min(x - 6, y - 42) < min(282 - x, 134 - y) else 3    # 左上から光が当たっているように、上と左の縁を明るくする
    for sx, sy in ((15, 51), (273, 51), (15, 125), (273, 125)):  # 四隅のねじ
        if hypot(x - sx, y - sy) < 3:
            return 2 if hypot(x - sx + 1, y - sy + 1) < 1.2 else 3
    if x < 144:                                                  # レバーの側（色の組 2）
        dx, dy = x - 76, y - 88
        # 8 方向の矢印：向きをそろえて、付け根の四角と先の三角で描く。色 5〜12 が、上から右回りの順
        for k in range(8):
            a, b = dx * sin(pi * k / 4) - dy * cos(pi * k / 4), dx * cos(pi * k / 4) + dy * sin(pi * k / 4)
            for grow, colour in ((0, 5 + k), (1.3, 4)):          # 先に中身を調べ、外側の 1 ドットは黒い縁にする
                if 23 - grow <= a <= 30 and abs(b) <= 3.5 + grow or 30 <= a <= 39 + grow * 1.5 and abs(b) <= (39 - a) * 0.95 + grow:
                    return colour
        if hypot(dx, dy) < 12:                                   # レバーの玉
            return 4 if hypot(dx, dy) > 11 else 14 if hypot(dx + 4, dy + 4) < 3 else 13
        return 3 if hypot(dx, dy) < 18 else 1                    # レバーの根元の丸い台
    # ボタンの側（色の組 3）。右上がりの弧に並べる。色 5〜8＝ボタン、9・10＝縁、11＝字
    for k, (bx, by) in enumerate(((166, 98), (194, 82), (224, 76), (254, 78))):
        d = hypot(x - bx, y - by)
        if d < 13:
            return 5 + k if d < 9 else 4 if d >= 12 else 9 if x + y < bx + by else 10
        cx, cy = int(x - (bx - 4)), int(y - (by + 16))           # ボタンの下の字
        if 0 <= cx < 8 and 0 <= cy < 8 and FONT["ABCD"[k]][cy][cx]:
            return 11
    return 1


# 説明の画面で、ゲームが指定する文字の番号。上半分のタイルは $900＋番号、下半分は $A00＋番号（2 番目の表は $700 と $800）
KANA = {0x80: "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんぁぃぅぇぉゃゅょっ゛゜ー「」",
        0xc0: "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲンァィゥェォャュョッ゛゜ー、。"}
VOICED = {0x80: "がぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽ", 0xa0: "ガギグゲゴザジズゼゾダヂヅデドバビブベボパピプペポヴ"}
KANJI = {(0xc2, 0xc3, 0xc6): "移動", (0xc7, 0xca, 0xcb): "使用", (0xce, 0xcf, 0xd2, 0xd3): "手榴弾", (0xd6, 0xd7, 0xda): "回避", (0xd8, 0xd9, 0xdc): "決定",
         (0xdd, 0xe0, 0xe1): "選択", (0xe2, 0xe3, 0xe6): "送球", (0xe7, 0xea, 0xeb): "走塁", (0xf3, 0xf6, 0xf7): "方向"}
KANJI_WIDTH = {"手": 10, "榴": 11, "弾": 11}                     # ほかの漢字は横 12 ドット


def kana():
    """kana.txt の字を読み、{字: 16 段 × 12 ドットの 0 か 1} を返す。"""
    lines = (HERE / "kana.txt").read_text(encoding="utf-8").splitlines()
    return {line[0]: [[int(v, 16) >> 11 - x & 1 for x in range(12)] for v in line[2:].split()] for line in lines if line[0] != "#"}


def voiced(ch, glyphs):
    """濁点・半濁点の付いた字を、元の字と点から作る。元の字を 1 段下げ、右上に点を打つ。"""
    base, mark = normalize("NFD", ch)                            # 「が」を「か」と濁点に分ける
    px = [[0] * 12] + [row[:] for row in glyphs[base][:15]]
    dots = ((4, 0), (4, 1), (6, 0), (6, 1)) if mark == "\u3099" else ((5, 0), (4, 1), (6, 1), (5, 2))
    for x, y in dots:                                            # 点の周りを空けて、元の字とつながらないようにする
        for ny in range(max(0, y - 1), y + 2):
            for nx in range(x - 1, min(7, x + 1) + 1):
                px[ny][nx] = 0
    for x, y in dots:
        px[y][x] = 1
    return px


def fix_rom():
    """本体側の文字の ROM（タイル 4096 枚）を返す。何も置かない所は透明にする。
    字や絵の周りは透明にせず、色 2（英数字）か色 15（$B00 から）で塗る。前の画面のキャラクターが後ろに残っていても、隠せるようにするため。"""
    rom = bytearray(131072)
    font = FONT

    def put(number, px, back):                                   # back＝色 0（透明）の点を塗り替える色
        rom[number * 32:number * 32 + 32] = pack([[v or back for v in row] for row in px])

    # 英数字。8×8 を $020〜$07F に、縦 2 倍にした 8×16 の上半分を $120〜$17F、下半分を $220〜$27F に置く
    for ch, px in font.items():
        put(ord(ch), px, 2)
        tall = [row for row in px for _ in (0, 1)]
        put(0x100 + ord(ch), tall[:8], 2)
        put(0x200 + ord(ch), tall[8:], 2)

    # 遊び方の説明の画面（howto.s）。絵は $280 から、左の列から順に、上から下へ
    for i in range(HOW_COLS * HOW_ROWS):
        left, top = i // HOW_ROWS * 8, i % HOW_ROWS * 8
        rom[(HOW_TILE + i) * 32:(HOW_TILE + i + 1) * 32] = pack([[how_to(left + x + 0.5, top + y + 0.5) for x in range(8)] for y in range(8)])

    def put16(number, rows, left=0):                             # 縦 16 ドットの字を、上半分と下半分に分けて置く。下半分の番号は $100 大きい
        rows = [row[left:left + 8] for row in rows]
        put(number, rows[:8], 2)
        put(number + 0x100, rows[8:], 2)

    # 説明の文の字。番号と字の組み合わせはゲームが決めている。英数字は、上の縦 2 倍の字と同じ
    glyphs = kana()
    for ch, px in font.items():
        put16(0x900 + ord(ch), [row for row in px for _ in (0, 1)])
    for i, turn in enumerate((lambda x, y: (x, y), lambda x, y: (6 - x, y), lambda x, y: (y - 4, x + 4), lambda x, y: (10 - y, x + 4))):
        # $910〜$913：左・右・上・下を向いた三角
        inside = lambda x, y: 1 <= x <= 5 and abs(y - 7) <= x
        put16(0x910 + i, [[int(x < 7 and inside(*turn(x, y))) for x in range(8)] for y in range(16)])
    for page, table, make in ((0x900, KANA, glyphs.get), (0x700, VOICED, lambda ch: voiced(ch, glyphs))):
        for first, text in table.items():
            for i, ch in enumerate(text):
                put16(page + first + i, make(ch))
    for numbers, word in KANJI.items():                          # 漢字は 1 字が 8 ドットに収まらないので、語をつなげた絵を 8 ドットずつに切る
        rows = [[v for ch in word for v in glyphs[ch][y][:KANJI_WIDTH.get(ch, 12)]] + [0] * 8 for y in range(16)]
        for i, number in enumerate(numbers):
            put16(0x700 + number, rows, i * 8)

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


FONT = letters()

if __name__ == "__main__":
    folder = Path(sys.argv[1])
    (folder / "000-lo.lo").write_bytes(shrink_table())
    if "sfix" in sys.argv[2:]:
        (folder / "sfix.sfix").write_bytes(fix_rom())
