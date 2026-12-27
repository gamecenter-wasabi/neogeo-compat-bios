"""AES 版の起動画面のデータ（絵・色・動き・乱数の表）を作る。
使い方：make_splash.py 絵のファイル 出力（aes_splash_data.s）。絵のファイルは、1 行目が色、2 行目からが文字で描いた絵。"""
import random, re, sys

STEPS, REST = 230, 8                    # 230 コマ × 2 フレーム＋残り。合わせて本物の起動画面の長さ（468 フレーム）にする
NOISE = 512 + 40                        # 乱数の表の長さ。読み始めの位置（0〜511）＋ 1 行の 40 マス
FIRE = ["200008", "480808", "801008", "b82008", "e04008", "f87010", "f8a020", "f8d850", "f8f8c0"]   # 炎の色。弱い順

def color(rgb, scale=1.0):
    """RGB（各 8 ビット）を、ネオジオの色の形（各 5 ビット。最下位のビットは上の方にまとめて置く）にする"""
    r, g, b = (min(31, int(int(rgb[i:i + 2], 16) * scale) >> 3) for i in (0, 2, 4))
    return (r & 1) << 14 | (g & 1) << 13 | (b & 1) << 12 | (r >> 1) << 8 | (g >> 1) << 4 | b >> 1

def ease(t):
    return 1 - (1 - t) ** 3             # 降り始めは速く、着く前にゆっくりになる動き

lines = [l.rstrip() for l in open(sys.argv[1], encoding="utf-8") if l.strip()]
colors = dict(re.findall(r"(\d)=#([0-9A-Fa-f]{6})", lines[0]))
art = lines[1:]
AW, AH = len(art[0]), len(art)
assert all(len(l) == AW for l in art), "絵の行の長さがそろっていない"
rest_y = (28 - AH) // 2 - 1             # 止まる位置。画面の中央より 1 マス上

# コマごとの表：縦の位置、火元の強さ（2 倍の値）、明るさの段（0＝普通、7＝真っ暗）、光る色の番号
times = []
for s in range(STEPS):
    y = -AH if s < 34 else round(-AH + (rest_y + AH) * ease(min(1, (s - 34) / 44)))
    if s in (79, 80): y = rest_y + 1    # 着いた時に 1 マス沈んで戻る
    power = min(46, 6 + s) if s < 78 else 62 if s < 96 else max(50, 62 - (s - 96) // 2) if s < 176 else max(0, 50 - (s - 176) * 2)
    fade = max(0, min(7, (s - 198) // 4))
    flash = max(0, 6 - (s - 79)) if s >= 79 else 0
    times.append((y & 255, power & ~1, fade, flash))   # 強さは 2 倍の値なので必ず偶数（奇数だと色の表を奇数番地から読んで止まる）

rnd = random.Random(1990)               # いつ作っても同じ表になるように、種を決めておく
side = [rnd.choice((-1, 0, 0, 1)) for _ in range(NOISE)]
decay = [2 * rnd.choice((0, 0, 1, 1, 2, 3)) for _ in range(NOISE)]   # 強さは 2 倍の値なので、減る量も 2 倍
cells = [0x00FF] + [min(9, 1 + i * 9 // 31) << 12 | 1 for i in range(31)]   # 強さ 0 は空白のタイル、ほかは塗りつぶしのタイル

def words(name, v):
    return f"{name}:\n" + "".join("    .word " + ",".join(f"0x{x:04x}" for x in v[i:i + 16]) + "\n" for i in range(0, len(v), 16))
def bytes_(name, v):
    return f"{name}:\n" + "".join("    .byte " + ",".join(str(x) for x in v[i:i + 32]) + "\n" for i in range(0, len(v), 32))

o = "/* AES 版の起動画面のデータ。tools/aes/make_splash.py が作る。手で直さない。 */\n"
o += "".join(f"    .equ {k},{v}\n" for k, v in dict(SF_STEPS=STEPS, SF_REST=REST, SF_NOISE=NOISE, SF_AW=AW, SF_AH=AH, SF_AX=(40 - AW) // 2, SF_FRONT=56).items())
o += "    .even\n/* 明るさ 8 段 × 16 組。0 番の組は使わない。1〜9 が炎、10〜15 が絵 */\n"
o += words("sf_colors", [0 if p == 0 else color(FIRE[p - 1] if p < 10 else colors.get(str(p - 9), "000000"), 1 - f / 7) for f in range(8) for p in range(16)])
o += words("sf_flash", [color("f8f0d0", (i / 6) ** 1.5) for i in range(7)])
o += words("sf_cells", cells)
o += words("sf_art", [0 if c == "." else (9 + int(c)) << 12 | 1 for l in art for c in l])
o += bytes_("sf_times", [x for t in times for x in t]) + bytes_("sf_noise", side + decay) + "    .even\n"
open(sys.argv[2], "w", encoding="utf-8", newline="\n").write(o)
print("絵", AW, "×", AH, "マス、", STEPS * 2 + REST, "フレーム")
