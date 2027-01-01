#!/bin/sh
# 自作MVS BIOS（68000の本体と、音のCPUのZ80の分）を組み立てる。出力と一時ファイルは、Git に入れない out/ に置く。
set -eu
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
out="$src/out"                       # Git に入れない（.gitignore）
mkdir -p -- "$out"
prefix=${CROSS_COMPILE:-m68k-linux-gnu-}
tmp=$(mktemp -d "$out/.build.XXXXXX")
# この実行で作った名前の分かる一時ファイルだけを片付ける。
cleanup() {
    rm -f -- "$tmp/boot.o" "$tmp/boot.elf" "$tmp/base.bin" "$tmp/complete.bin" "$tmp/sm1.bin" "$tmp/sound.bin"
    rmdir -- "$tmp"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

"${prefix}as" -m68000 -I "$src" -o "$tmp/boot.o" "$src/boot.s"
# 公開のメモリー地図ではBIOSが0xC00000、起動時の入口は0xC00402。
"${prefix}ld" --entry=0xc00402 -Ttext=0xc00000 -o "$tmp/boot.elf" "$tmp/boot.o"
"${prefix}objcopy" -O binary -j .text "$tmp/boot.elf" "$tmp/base.bin"

python3 -I -B "$src/tables.py" "$tmp/base.bin" "$tmp/complete.bin" 20000
test "$(wc -c < "$tmp/complete.bin")" -eq 131072
# 音のCPUのBIOS。余りを0xFFで埋めて、ROMと同じ131072バイトにする。
"${Z80ASM:-z80asm}" -o "$tmp/sm1.bin" "$src/sm1.s"
python3 -I -B -c 'import sys; from pathlib import Path; Path(sys.argv[2]).write_bytes(Path(sys.argv[1]).read_bytes().ljust(131072, b"\xff"))' "$tmp/sm1.bin" "$tmp/sound.bin"
test "$(wc -c < "$tmp/sound.bin")" -eq 131072
mv -f -- "$tmp/sound.bin" "$out/mvs_sound_boot.bin"
mv -f -- "$tmp/complete.bin" "$out/mvs_cart_boot.bin"
# MAME が読む名前でも作る。本体は、エミュレーターが読む形（2 バイトごとに入れ替えた並び）にする。
python3 -I -B -c 'import sys; b=bytearray(open(sys.argv[1],"rb").read()); b[0::2],b[1::2]=b[1::2],b[0::2]; open(sys.argv[2],"wb").write(b)' "$out/mvs_cart_boot.bin" "$out/sp-s2.sp1"
# 日本版。米国版との違いは、見出しの国の 1 バイト（$C00401。0＝日本）だけ。エミュレーターが読む形では、2 バイトごとに入れ替わって $400 にある。
python3 -I -B -c 'import sys; b=bytearray(open(sys.argv[1],"rb").read()); assert b[0x400:0x402]==b"\x01\x80"; b[0x400]=0; open(sys.argv[2],"wb").write(b)' "$out/sp-s2.sp1" "$out/vs-bios.rom"
cp -- "$out/mvs_sound_boot.bin" "$out/sm1.sm1"
# BIOS と一緒に使う、基板の ROM 2 つ（縮小の表と、本体側の文字）
python3 -I -B "$src/board_roms.py" "$out" sfix
printf '%s\n' '生成物: out/sp-s2.sp1・vs-bios.rom（日本版）・sm1.sm1・000-lo.lo・sfix.sfix（MAME 用）、mvs_cart_boot.bin と mvs_sound_boot.bin（入れ替える前の元の形）'
