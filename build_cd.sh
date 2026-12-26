#!/bin/sh
# 自作のネオジオ CD の BIOS を組み立てる。出力は Git に入れない out/neocd.bin。
# エミュレーターが読む neocd.bin は、16 ビットごとに 2 バイトを入れ替えた並びなので、最後に入れ替える。
set -eu
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
out="$src/out"
mkdir -p -- "$out"          # Git に入れない（.gitignore）
prefix=${CROSS_COMPILE:-m68k-linux-gnu-}
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
"${Z80ASM:-z80asm}" -o "$tmp/splash_z80.bin" "$src/splash_z80.s"
"${prefix}as" -m68000 -I "$tmp" -I "$src" -o "$tmp/cd.o" "$src/cd.s"
"${prefix}ld" --entry=0xc00402 -Ttext=0xc00000 -o "$tmp/cd.elf" "$tmp/cd.o"
"${prefix}objcopy" -O binary -j .text "$tmp/cd.elf" "$tmp/base.bin"
"${prefix}nm" -n "$tmp/cd.elf" > "$out/neocd.sym"
python3 -I -B "$src/tables.py" "$tmp/base.bin" "$tmp/cd.bin" 80000
python3 -I -B -c 'import sys; b=bytearray(open(sys.argv[1],"rb").read()); b[0::2],b[1::2]=b[1::2],b[0::2]; open(sys.argv[2],"wb").write(b)' "$tmp/cd.bin" "$out/neocd.bin"
python3 -I -B "$src/board_roms.py" "$out"        # BIOS と一緒に使う、縮小の表
printf '%s\n' '生成物: out/neocd.bin・000-lo.lo'
