#!/bin/sh
# ディスクを入れずに（環境変数 CDRM があれば、そのディスクを入れて）起動し、200 フレームごとに画面を撮る。Windows の Git Bash から使う。使い方：nodisc.sh BIOSの名前 出力名 秒数 [台本（既定 shots.lua。insert.lua なら途中でディスクを入れる）]
T=$(cd "$(dirname "$0")" && pwd -W); W=$(python "$T/common.py" cd_tmp) && M=$(python "$T/common.py" mame) || exit 1
O=$W/trace/$2; mkdir -p "$O" && cd "$O" || exit 1
"$M" neocdz ${CDRM:+-cdrm "$CDRM"} -rompath "$W/bios/$1" -noreadconfig -nowriteconfig -noplugins -window -video none -sound none -skip_gameinfo -nothrottle -seconds_to_run $3 -nvram_directory nvram -cfg_directory cfg -snapshot_directory snapshot -autoboot_delay 0 -autoboot_script "$T/${4:-shots.lua}" > out.txt 2>&1
s=$?; echo "$2 exit=$s"; exit $s
