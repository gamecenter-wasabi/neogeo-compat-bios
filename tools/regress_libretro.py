"""RetroArch 用のコア（FBNeo・NeoCD・Geolith）で、手元のゲームを全部起動し、自作と本物の BIOS の画面を比べる。

役割：MAME 以外のエミュレーターでも動くかを、全部のゲームで確認する。1 本ずつの起動は run_libretro.py が行う。
使い方（README.md のあるフォルダから。numpy と Pillow が要る）：
  python tools/regress_libretro.py run 種類 名前 [ゲーム …] … 起動して画面を保存する。種類は cd・mvs・aes・aesj（日本版）と、
                                                                 何も押さずにデモを見る cdd・mvsd・aesd、
                                                                 約 8 分動かして、途中で止まらないかを見る cdl。
                                                                 Geolith で同じ事をする cdg・cdgd・cdgl
  python tools/regress_libretro.py cmp 本物の名前 自作の名前  … 画面を比べ、表（TSV）を書く（regress_aes.py の cmp と同じ処理）

場所は、設定（local_settings.py）の emu_tmp のフォルダで決まる。
  cores/        neocd_libretro.dll・fbneo_libretro.dll・geolith_libretro.dll
  sys/名前/     BIOS のフォルダ。名前の「_」より前がここの名前になる（例：own_mvs なら sys/own）。
                NeoCD は neocd/ の neocd.bin と 000-lo.lo、FBNeo は fbneo/patched/neogeo.zip、
                Geolith は neocdz.zip（フォルダのすぐ下）を読む
  r/名前/ゲーム/snap/  保存した画面。同じ名前でもう一度動かすと、前の結果を消してから作る

Geolith は、BIOS の ROM から直接送る DMA を飛ばす（ほかのコアは受け付けるので、画面の崩れに気付けない）。
本物の BIOS はこの送り方をしないので、飛ばした記録が 1 回でもあれば、最後まで動いても不合格にする。
"""
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from local_settings import folder_name, place

os.environ["NEOGEO_AES_TMP"] = place("emu_tmp")  # regress_aes.py の cmp に、こちらの結果のフォルダを見せる
from regress_aes import cmp, games               # 上の行の後に読み込む必要がある

ROOT = Path(place("emu_tmp"))
HERE = Path(__file__).resolve().parent
JOBS = int(os.environ.get("NEOGEO_JOBS", "6"))   # 同時に動かす数
EVERY = 120                                      # 画面を残す間隔（フレーム）。約 2 秒

# 種類ごとの {コア, フレームの数, 押すボタン, コアの設定}。
# CD は読み込みがあるので長く動かす。MVS はコイン（Select）を入れてから開始ボタンを押す。最後の mash は、その後ボタンを押し続ける時刻。
KINDS = {
    "cd": ("neocd", 5400, "3000:Start,3300:Start,3600:Start", 3700, []),
    "mvs": ("fbneo", 3000, "1500:Select,1560:Select,1620:Start,1740:Start", 1800, ["fbneo-neogeo-mode=MVS_EUR"]),
    "aes": ("fbneo", 3000, "1500:Start,1620:Start,1740:Start", 1800, ["fbneo-neogeo-mode=AES_EUR"]),
    "aesj": ("fbneo", 3000, "1500:Start,1620:Start,1740:Start", 1800, ["fbneo-neogeo-mode=AES_JAP"]),
    # 何も押さない。デモからタイトルへ戻る所までを見る（kof2k4se は、ボタンを押すテストでは、デモの前の再起動に気付けなかった）
    "cdd": ("neocd", 7200, "", 0, []),
    # 長く遊んだ時だけ止まる不具合を見つける（KOF '98 などは、読み込みの判定に 8 回続けて落ちると止まるので、短いテストでは気付けなかった）
    "cdl": ("neocd", 30000, "3000:Start,3300:Start,3600:Start,9000:Start,15000:Start,21000:Start", 3700, []),
    "mvsd": ("fbneo", 4800, "", 0, ["fbneo-neogeo-mode=MVS_EUR"]),
    "aesd": ("fbneo", 4800, "", 0, ["fbneo-neogeo-mode=AES_EUR"]),
}

# Geolith の 3 つは、NeoCD の同じ種類と、時間も操作も同じにする（結果を並べて比べられるように）
KINDS |= {new: ("geolith", *KINDS[old][1:]) for new, old in (("cdg", "cd"), ("cdgd", "cdd"), ("cdgl", "cdl"))}


def contents(kind):
    """種類に合うゲームを {名前: ファイル} で返す。カートリッジは、AES のテストと同じ一覧（MAME の一覧にある物）を使う。"""
    if KINDS[kind][0] in ("neocd", "geolith"):
        return {p.stem: p for p in sorted(Path(place("cd_discs")).glob("*.chd"))}
    return {g: Path(place("mvs_roms"), f"{g}.zip") for g in games()}


def run_one(kind, name, game, path):
    """1 本を起動して画面を保存し、(ゲーム, 終わりの番号) を返す。run から並列に呼ばれる。"""
    core, frames, keys, mash, options = KINDS[kind]
    out = ROOT / "r" / name / game
    shutil.rmtree(out, ignore_errors=True)       # 前の回の画面とセーブが混ざらないように消す
    out.mkdir(parents=True)
    cmd = [sys.executable, str(HERE / "run_libretro.py"), str(ROOT / "cores" / f"{core}_libretro.dll"),
           str(ROOT / "sys" / name.split("_")[0]), str(path), str(frames), str(out / "snap"),
           "--every", str(1000 if kind in ("cdl", "cdgl") else EVERY),   # 長い物は、書く量を減らすため約 17 秒ごと
           "--keys", keys, "--mash", str(mash)]
    for item in options + (["fbneo-allow-patched-romsets=enabled"] if core == "fbneo" else []):
        cmd += ["--set", item]
    if core == "geolith":
        return game, run_geolith(cmd + ["--defaults", "--log"], out)
    with open(out / "log.txt", "wb") as log:
        try:
            return game, subprocess.run(cmd, cwd=out, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, timeout=900).returncode
        except subprocess.TimeoutExpired:
            return game, "時間切れ"


def run_geolith(cmd, out):
    """Geolith で 1 本を動かし、0（合格）か、不合格の理由を返す。run_one から呼ばれる。

    ログは 1 本で数万行になるので、音の命令と割り込みの行を除いて log.txt に書く（ディスクへ書く量を減らすため）。
    """
    try:
        done = subprocess.run(cmd, cwd=out, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900,
                              env=os.environ | {"PYTHONIOENCODING": "utf-8"})   # 決めないと、日本語の行が文字化けする
    except subprocess.TimeoutExpired:
        return "時間切れ"
    text = done.stdout.decode("utf-8", "replace")
    (out / "log.txt").write_text("\n".join(x for x in text.splitlines() if not x.startswith(("Z80 port", "IRQ Ack"))), encoding="utf-8")
    if done.returncode:
        return done.returncode
    if "CD BIOS family" not in text:             # CD を始めると必ず出る行。無ければログが届いていないので、0 回と数えてはいけない
        return "コアのログが無い"
    skipped = text.count("DMA to unknown address")
    return f"飛ばされた DMA {skipped} 回" if skipped else 0


def run(kind, name, names):
    """指定したゲーム（無ければ全部）を起動し、最後まで動かなかった物（Geolith は、飛ばされた DMA があった物も）を出す。1 本でもあれば、終わりの番号を 1 にする。"""
    folder_name(name)                            # フォルダの名前になり、中を消すので先に調べる
    if not (ROOT / "sys" / name.split("_")[0]).is_dir():
        sys.exit(f"BIOS のフォルダがありません：{ROOT / 'sys' / name.split('_')[0]}")
    if KINDS[kind][0] == "geolith" and not (ROOT / "sys" / name.split("_")[0] / "neocdz.zip").is_file():
        sys.exit(f"Geolith が読む BIOS がありません：{ROOT / 'sys' / name.split('_')[0] / 'neocdz.zip'}")
    table = contents(kind)
    if not table:                                # 場所の指定を間違えて 0 本の時に、合格にしない
        sys.exit("ゲームが 1 本も見つかりません。local_settings.json の場所を確認してください")
    if unknown := [n for n in names if n not in table]:
        sys.exit(f"知らないゲームです：{unknown}")
    with ThreadPoolExecutor(JOBS) as pool:
        rows = list(pool.map(lambda g: run_one(kind, name, g, table[g]), names or table))
    bad = [r for r in rows if r[1] != 0]
    print(f"{name}：{len(rows)} 本。不合格 {len(bad)}", *(f"{g}({c})" for g, c in bad), sep="\n  ")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) >= 4 and sys.argv[1] == "run" and sys.argv[2] in KINDS:
        sys.exit(run(sys.argv[2], sys.argv[3], sys.argv[4:]))
    elif len(sys.argv) == 4 and sys.argv[1] == "cmp":
        cmp(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
