"""MVS の全セットを MAME で起動し、画面を保存して、状態の表を作る。前の版の表と比べる事も出来る。

使い方（README.md のあるフォルダから。image と sheet には Pillow が要る）：
  python tools/regress_mvs.py run  版の名前 [セット名 …]   … 起動して画面を保存し、表（TSV）を書く
  python tools/regress_mvs.py diff 前の版 新しい版           … 2 つの表の違いを出す
  python tools/regress_mvs.py image 前の版 新しい版           … 画面の絵が大きく違うセットを出す
  python tools/regress_mvs.py sheet 版の名前 出力.png [セット名 …] … 画面を並べた画像を作る

「版の名前」は、設定の mvs_tmp の bios フォルダの下の名前（その下に neogeo/ があり、sp-s2.sp1 などが入っている）。
画面と BIOS は mvs_tmp に置き、リポジトリには入れない。

状態の意味：
  異常終了  … MAME が 0 以外で終わった
  画面なし  … 保存されるはずの 5 枚がそろわない
  変化なし  … 5 枚が全部同じ（止まっている疑い）
  操作後停止… コインを入れた後の 3 枚が全部同じ
  変化あり  … 画面が動いている。ゲームとして正しいかは、画像を見て判断する（「起動した」という意味ではない）
"""
import concurrent.futures, csv, hashlib, os, subprocess, sys
from pathlib import Path

from local_settings import folder_name, place   # 同じフォルダの local_settings.py

ROOT = Path(place("mvs_tmp"))                    # 大量に書く一時ファイルの場所
MAME = Path(place("mame"))                       # 確認に使ったのは MAME 0.276
ROMS = place("mvs_roms")                         # ゲームの ROM（読むだけ）
HERE = Path(__file__).resolve().parent
LIST = HERE.parent / "regress" / "sets.txt"      # テストするセットの一覧（1 行に 1 つ）
FRAMES = (300, 700, 1100, 1700, 2300)            # regress_shots.lua が画面を保存するフレーム
SECONDS = int(os.environ.get("NEOGEO_SECONDS", "40"))   # エミュレーターの中の秒数。2300 フレーム（約 39 秒）より少し長く。本物の BIOS は、起動の途中で
                                                 # 基板を 1 度起動し直すセットがあり、40 秒では最後の画面に届かないので、50 にする
BIOS = os.environ.get("NEOGEO_MVS_BIOS", "euro") # MAME の -bios。euro＝sp-s2.sp1（自作では米国版）、japan＝vs-bios.rom（日本版）
JOBS = int(os.environ.get("NEOGEO_JOBS", "9"))   # 同時に動かす数


def run_one(version, game):
    """1 セットを起動して画面を保存し、(セット名, 状態, 画面のハッシュの列) を返す。run から並列に呼ばれる。"""
    out = ROOT / "regress" / version / game
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("snap/**/*.png"):        # 前の回の画面が混ざらないように消す（自分が作った画面だけ）
        old.unlink()
    for old in out.glob("nvram/**/*"):           # 毎回、工場出荷の状態のバックアップ RAM から始める
        if old.is_file():
            old.unlink()
    dirs = [x for k in ("cfg", "nvram", "state", "snapshot", "diff", "input", "comment")
            for x in (f"-{k}_directory", "snap" if k == "snapshot" else k)]
    cmd = [str(MAME), game, "-bios", BIOS, "-rompath", f"{ROOT}/bios/{version};{ROMS}",
           "-noreadconfig", "-nowriteconfig", "-noplugins", "-window", "-video", "none", "-sound", "none",
           "-skip_gameinfo", "-nothrottle", "-seconds_to_run", str(SECONDS), *dirs,
           "-autoboot_delay", "0", "-autoboot_script", str(HERE / "regress_shots.lua")]
    with open(out / "mame.txt", "wb") as log:
        try:
            code = subprocess.run(cmd, cwd=out, stdout=log, stderr=subprocess.STDOUT, timeout=240).returncode
        except subprocess.TimeoutExpired:
            code = "時間切れ"
    marks = []
    for f in FRAMES:                             # 画面ごとに、中身のハッシュの先頭 8 文字を記録する
        found = list(out.glob(f"snap/**/f{f:05d}.png"))
        marks.append(hashlib.sha1(found[0].read_bytes()).hexdigest()[:8] if found else "-")
    if code != 0:
        state = f"異常終了({code})"
    elif "-" in marks:
        state = "画面なし"
    elif len(set(marks)) == 1:
        state = "変化なし"
    elif len(set(marks[2:])) == 1:
        state = "操作後停止"
    else:
        state = "変化あり"
    return game, state, marks


def table(version):
    """表を読み、{セット名: [状態, ハッシュ…]} を返す。"""
    path = ROOT / "regress" / f"{version}.tsv"
    with open(path, encoding="utf-8", newline="") as f:
        return {r[0]: r[1:] for r in list(csv.reader(f, delimiter="\t"))[1:]}


def run(version, games):
    """指定したセット（無ければ全部）を起動し、保存先に表を書いて、状態ごとの数を出す。"""
    for name in (version, *games):               # どちらもフォルダの名前になり、中の古い画面を消すので、先に調べる
        folder_name(name)
    path = ROOT / "regress" / f"{version}.tsv"
    rows = table(version) if games and path.exists() else {}   # 一部だけの時は、前の表のその行だけを直す
    games = games or LIST.read_text(encoding="utf-8").split()
    with concurrent.futures.ThreadPoolExecutor(JOBS) as pool:
        for game, state, marks in pool.map(lambda g: run_one(version, g), games):
            rows[game] = [state, *marks]
    with open(path, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(["セット", "状態", *[f"f{x}" for x in FRAMES]])
        w.writerows([g, *rows[g]] for g in sorted(rows))
    count = {}
    for g in games:
        count.setdefault(rows[g][0], []).append(g)
    for state, names in sorted(count.items(), key=lambda x: -len(x[1])):
        print(f"{state}：{len(names)}", "" if state == "変化あり" else " ".join(names))


def diff(old, new):
    """2 つの表で状態が違うセットを出す。画面のハッシュだけの違いは数だけ出す。"""
    a, b = table(old), table(new)
    same = pixels = 0
    for g in sorted(set(a) | set(b)):
        if g not in a or g not in b:
            print(g, "：片方の表に無い")
        elif a[g][0] != b[g][0]:
            print(f"{g}：{a[g][0]} → {b[g][0]}")
        elif a[g] != b[g]:
            pixels += 1
        else:
            same += 1
    print(f"状態も画面も同じ {same}、状態は同じで画面のファイルが違う {pixels}")


def image(old, new):
    """2 つの版の画面を縮めて比べ、明るさの差が大きいセットを出す。
    「変化あり」のままタイトルから進まなくなる不具合（pnyaa）は、状態の表では見つからないため。
    対戦相手や場面が変わっただけの物も出るので、出たセットは sheet で並べて、目で判断する。"""
    from PIL import Image, ImageChops, ImageStat
    count, missing = 0, []
    for g in sorted(set(table(old)) & set(table(new))):
        gaps = []
        for f in FRAMES:
            pair = [list((ROOT / "regress" / v / g).glob(f"snap/**/f{f:05d}.png")) for v in (old, new)]
            if all(pair):
                a, b = (Image.open(x[0]).convert("L").resize((40, 28)) for x in pair)   # 細かい動きの差を消す
                gaps.append(round(ImageStat.Stat(ImageChops.difference(a, b)).mean[0]))
        if len(gaps) < len(FRAMES):         # 画面がそろわず、比べられなかったセット
            missing.append(g)
        if gaps and max(gaps) > 12:         # 明るさ 0〜255 の平均の差。12 は、2026-12-25 の比較で文字だけの差が入らなかった値
            count += 1
            print(g, *gaps)
    print(f"大きく違うセット {count}、画面がそろわず全部は比べられなかったセット {len(missing)}", *missing)


def sheet(version, output, games):
    """1 行に 3 セット、1 セットに 5 枚の画面を並べた画像を作る。"""
    from PIL import Image, ImageDraw
    w, h, cols = 104, 73, 3
    games = games or sorted(table(version))
    im = Image.new("RGB", ((w * 5 + 6) * cols, (h + 11) * -(-len(games) // cols)))
    d = ImageDraw.Draw(im)
    for i, g in enumerate(games):
        x, y = i % cols * (w * 5 + 6), i // cols * (h + 11)
        for k, f in enumerate(FRAMES):
            found = list((ROOT / "regress" / version / g).glob(f"snap/**/f{f:05d}.png"))
            if found:
                im.paste(Image.open(found[0]).convert("RGB").resize((w - 1, h)), (x + k * w, y + 11))
        d.text((x + 2, y), g, fill=(255, 255, 0))
    im.save(output)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) < 3 or sys.argv[1] not in ("run", "diff", "image", "sheet"):
        sys.exit(__doc__)
    if sys.argv[1] == "run":
        run(sys.argv[2], sys.argv[3:])
    elif sys.argv[1] == "diff":
        diff(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "image":
        image(sys.argv[2], sys.argv[3])
    else:
        sheet(sys.argv[2], sys.argv[3], sys.argv[4:])
