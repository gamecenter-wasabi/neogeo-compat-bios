"""手元のカートリッジのゲームを、Geolith が読む .neo ファイルに変える。

役割：Geolith は MAME の形の ZIP を読めないので、全件テスト（regress_libretro.py の geom・geoa）の前に 1 回だけ使う。
使い方：python tools/make_neo.py [ゲーム …]   （書かない時は、regress_aes.py と同じ一覧の全部。もうあるファイルは作り直さない）
読む物：設定（local_settings.py）の mvs_roms の ZIP。書く物：neo_roms のフォルダの ゲーム.neo（1 本 2〜100 MB）。
先に、自作の BIOS の neogeo.zip（配布用の ZIP）を neo_roms のフォルダに置く（MAME の起動に要る。.neo の中身には入らない）。
ROM の中身なので、作った .neo はリポジトリにも配る物にも入れない。
"""
import os
import shutil
import struct
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from local_settings import place
from regress_aes import fixed_list, games

HERE = Path(__file__).resolve().parent
JOBS = int(os.environ.get("NEOGEO_JOBS", "6"))   # 同時に動かす数


def whole(path):
    """.neo の見出しに書いた 6 つの ROM の大きさの合計がファイルの大きさと合い、V2 のほかの 5 つがあれば True。convert から呼ばれる。"""
    with open(path, "rb") as f:
        head = f.read(28)                        # 印 4 バイトと、大きさ 4 バイト × 6
    if len(head) < 28 or head[:4] != b"NEO\1":
        return False
    p, s, m, v1, v2, c = struct.unpack("<6I", head[4:])
    return all((p, s, m, v1, c)) and path.stat().st_size == 4096 + p + s + m + v1 + v2 + c


def convert(game, hashes):
    """1 本を変えて (ゲーム, 結果の文) を返す。途中で失敗した物が残らないように、別の名前で書いてから名前を変える。"""
    folder = Path(place("neo_roms"))
    done, part = folder / f"{game}.neo", folder / f"{game}.part"
    if done.is_file():
        return game, "もうある" if whole(done) else "失敗 前に作ったファイルが壊れている。消してから、もう一度動かしてください"
    work = folder / "tmp" / f"{game}_{os.getpid()}"      # MAME が設定などを書くフォルダ。終わったら消すので、ここで新しく作った物だけを使う
    work.mkdir(parents=True)
    cmd = [place("mame"), game, "-bios", "euro", "-rompath", f"{folder};{place('mvs_roms')}", "-hashpath", str(hashes),
           "-noreadconfig", "-nowriteconfig", "-noplugins", "-window", "-video", "none", "-sound", "none",
           "-skip_gameinfo", "-nothrottle", "-seconds_to_run", "20", "-nvram_directory", "nv", "-cfg_directory", "cfg",
           "-autoboot_delay", "0", "-autoboot_script", str(HERE / "make_neo.lua")]
    try:
        run = subprocess.run(cmd, cwd=work, stdin=subprocess.DEVNULL, capture_output=True, timeout=300,
                             env=os.environ | {"NEO_OUT": str(part), "NEO_NAME": game})
    except subprocess.TimeoutExpired:
        part.unlink(missing_ok=True)
        return game, "失敗 時間切れ"
    finally:
        shutil.rmtree(work, ignore_errors=True)
    text = run.stdout.decode("utf-8", "replace")
    line = next((x for x in text.splitlines() if x.startswith("NEO ")), None)
    if not line or run.returncode:               # line は、書き終わった時だけ出る行。無ければ、途中までのファイルを消す
        part.unlink(missing_ok=True)
        return game, "失敗 " + (text + run.stderr.decode("utf-8", "replace")).strip()[-200:].replace("\n", " ")
    if not whole(part):
        part.unlink()
        return game, "失敗 大きさが、見出しと合わない"
    part.rename(done)
    return game, line


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    Path(place("neo_roms")).mkdir(parents=True, exist_ok=True)
    names = list(dict.fromkeys(sys.argv[1:])) or games()
    if unknown := set(names) - set(games()):     # 名前は作業フォルダの名前にもなり、中を消すので、先に調べる
        sys.exit(f"知らないゲームです：{unknown}")
    hashes = fixed_list()                        # カートリッジの種類を補った一覧（理由は fixed_list の説明）
    with ThreadPoolExecutor(JOBS) as pool:
        rows = list(pool.map(lambda g: convert(g, hashes), names))
    for row in rows:
        print(*row, sep="\t")
    bad = sum(r[1].startswith("失敗") for r in rows)
    print(f"{len(rows)} 本。失敗 {bad}")
    sys.exit(1 if bad else 0)
