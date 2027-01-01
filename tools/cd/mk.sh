#!/bin/sh
# 自作の CD の BIOS を組み立て、テスト用のフォルダ（設定の cd_tmp）の bios/名前/neocdz に置く。使い方：mk.sh 名前
# Windows の Git Bash から呼び、WSL の Ubuntu で組み立てる。Linux では build_cd.sh を直接使う。
# ソースを tar で WSL へ送り、WSL の中の一時フォルダで組み立てて、出来た物だけを受け取る（WSL から Windows のドライブを読むより速いため）。
set -eu
# Windows では、大文字と小文字の違いと、名前の最後の「.」が無視され、本物の BIOS の real と同じフォルダになるので、どちらも断る
case "${1:-}" in ''|[Rr][Ee][Aa][Ll]|*[!A-Za-z0-9_.-]*|.*|*.) echo '使い方：mk.sh 名前（英数字。real は本物の BIOS を置く所なので使えない）' >&2; exit 1;; esac
R=$(cd "$(dirname "$0")/../.." && pwd); W=$(python "$R/tools/cd/common.py" cd_tmp); W=$(cygpath -u "$W"); O=$R/out
mkdir -p "$O" "$W/bios/$1/neocdz"
tar -C "$R" -cf - build_cd.sh tables.py board_roms.py cd.s card.s card_ask.s card_ask_cd.s pads.s capture_pad.s mess_out.s screen_data.s splash.s splash_data.s splash_tiles.dat splash_sound.dat splash_z80.s loading.s loading_data.s loading_tiles.dat player.s player_data.s player_tiles.dat memory.s memory_char.s | MSYS_NO_PATHCONV=1 wsl -d Ubuntu -e sh -c 't=$(mktemp -d) || exit 1; trap "rm -r \"$t\"" EXIT; cd "$t" && tar xf - && sh build_cd.sh >&2 && tar -C "$t/out" -cf - neocd.bin neocd.sym 000-lo.lo' > "$W/bios/$1/out.tar" 2> "$W/bios/$1/log.txt" \
  && tar -C "$O" -xf "$W/bios/$1/out.tar" || { cat "$W/bios/$1/log.txt"; echo '組み立てに失敗しました'; exit 1; }
cp "$O/neocd.bin" "$O/000-lo.lo" "$W/bios/$1/neocdz/"; cp "$O/neocd.sym" "$W/bios/$1/"
sha256sum "$O/neocd.bin" | cut -c1-16
