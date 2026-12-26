"""BIOS の $2000〜$41FF に、公開の呼び出し形式が求める角度・距離・正弦の表を計算で入れる。build.sh と build_cd.sh が呼ぶ。
使い方：tables.py 元のファイル 出力 大きさ（バイト、16 進）"""
from math import atan2, hypot, pi, sin
from pathlib import Path
from struct import pack
import sys

base = bytearray(Path(sys.argv[1]).read_bytes())
# 0x2000～0x41FFが表の場所。別データがあれば上書きしない。
if len(base) != int(sys.argv[3], 16) or base[0x2000:0x4200] != b"\xff" * 0x2200:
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
base[0x2000:0x4200] = angle + distance + sine + sine
Path(sys.argv[2]).write_bytes(base)
