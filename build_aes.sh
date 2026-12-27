#!/bin/sh
# 自作のネオジオ AES（家庭用のカートリッジ版）の BIOS を組み立てる。出力は Git に入れない out/。
# 地域の番号だけが違う 2 つを作る：neo-epo.bin＝欧州・アジア版（2。MAME が何も指定しない時に使う）、neo-po.bin＝日本版（0）。
# 両方とも出来てから out/ へ移すので、途中で失敗しても、新しい版と古い版が混ざらない。
# エミュレーターが読むファイルは、16 ビットごとに 2 バイトを入れ替えた並びなので、最後に入れ替える。
set -eu
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
out="$src/out"
mkdir -p -- "$out"          # Git に入れない（.gitignore）
prefix=${CROSS_COMPILE:-m68k-linux-gnu-}
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
for pair in 2:neo-epo 0:neo-po; do
    region=${pair%%:*}; name=${pair#*:}
    "${prefix}as" -m68000 --defsym AES_REGION="$region" -I "$src" -o "$tmp/aes.o" "$src/aes.s"
    "${prefix}ld" --entry=0xc00402 -Ttext=0xc00000 -o "$tmp/aes.elf" "$tmp/aes.o"
    "${prefix}objcopy" -O binary -j .text "$tmp/aes.elf" "$tmp/base.bin"
    "${prefix}nm" -n "$tmp/aes.elf" > "$tmp/$name.sym"
    python3 -I -B "$src/tables.py" "$tmp/base.bin" "$tmp/aes.bin" 20000
    python3 -I -B -c 'import sys; b=bytearray(open(sys.argv[1],"rb").read()); b[0::2],b[1::2]=b[1::2],b[0::2]; open(sys.argv[2],"wb").write(b)' "$tmp/aes.bin" "$tmp/$name.bin"
done
mv -- "$tmp/neo-epo.bin" "$tmp/neo-epo.sym" "$tmp/neo-po.bin" "$tmp/neo-po.sym" "$out/"
python3 -I -B "$src/board_roms.py" "$out"        # BIOS と一緒に使う、縮小の表
printf '%s\n' '生成物: out/neo-epo.bin・neo-po.bin・000-lo.lo'
