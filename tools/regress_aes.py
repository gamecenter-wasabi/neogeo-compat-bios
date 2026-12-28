"""AES 版の BIOS で、手元のカートリッジのゲームを全部起動し、画面を保存して、本物の BIOS の画面と比べる。

使い方（README.md のあるフォルダから。cmp には numpy と Pillow が要る）：
  python tools/regress_aes.py run 名前 [ゲーム …]   … 起動して画面を保存する
  python tools/regress_aes.py cmp 本物の名前 自作の名前  … 画面を比べ、表（TSV）を書いて、悪い疑いのあるゲームを出す

「名前」は、設定の aes_tmp の b フォルダの下の名前（その下の aes/ に neo-epo.bin か neo-po.bin と、000-lo.lo を入れる）。
neo-epo.bin があれば欧州・アジア版、無ければ日本版として動かす。両方を比べる時は、別の名前に分ける。
画面は aes_tmp の r フォルダに保存し、リポジトリには入れない。

比べ方：対戦相手や乱数で場面が変わるので、同じ時刻どうしではなく、「本物に出た画面のうち、自作のどこかの時刻に
似た画面が出た割合」を数える。割合が低い・画面が動かない・真っ黒が多いゲームは、画像を並べて目で判断する。
両方とも画面が動かないゲームは「同じ」でも合格にせず、別に出す。
"""
import csv, os, re, subprocess, sys
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
from pathlib import Path

from local_settings import folder_name, place   # 同じフォルダの local_settings.py

ROOT = Path(place("aes_tmp"))                    # 大量に書く一時ファイルの場所
HERE = Path(__file__).resolve().parent
SECONDS = 50                                     # エミュレーターの中の秒数。スタートを押す 20〜30 秒の後の、ゲームの始まりまで
JOBS = int(os.environ.get("NEOGEO_JOBS", "20"))  # 同時に動かす数
NEAR = 12                                        # 似た画面とみなす、色の差の平均（0〜255）。目で見て同じ場面だった値から決めた
SHOTS = 20                                       # 最後まで動けば 23 枚ほど撮れる。これより少なければ、途中で止まったとみなす
DARK = 24                                        # 一番明るい点がこれより暗ければ、真っ黒の画面とみなす


def games():
    """MAME のソフトの一覧（neogeo.xml）にあり、手元に ROM もあるゲームの名前を返す。"""
    have = {p.stem for p in Path(place("mvs_roms")).iterdir()}
    text = Path(place("mame_hash"), "neogeo.xml").read_text(encoding="utf-8", errors="replace")
    return [g for g in re.findall(r'<software name="([^"]+)"', text) if g in have]


def fixed_list():
    """カートリッジの種類（slot）を補ったソフトの一覧を aes_tmp の hash_fixed に作り、そのフォルダを返す。run が 1 回呼ぶ。
    MAME 0.276 は、一覧に slot の指定が無いカートリッジの種類を初期化しない。メモリーに残っていた値がたまたま特殊な種類の番号だと、
    BIOS に関係なく、ゲームが止まる・起動し直す・色が変わる。「rom」（ふつうの ROM）と書けば、必ず正しい種類になる。"""
    text = Path(place("mame_hash"), "neogeo.xml").read_text(encoding="utf-8")
    def fix(found):                              # ソフト 1 本分。もともと指定がある物は変えない
        part = found.group(0)
        if 'feature name="slot"' in part:
            return part
        return re.sub(r'(<part name="cart"[^>]*>)', r'\1<feature name="slot" value="rom"/>', part, count=1)
    folder = ROOT / "hash_fixed"
    folder.mkdir(parents=True, exist_ok=True)
    path, new = folder / "neogeo.xml", re.sub(r"<software name=.*?</software>", fix, text, flags=re.S)
    if not path.exists() or path.read_text(encoding="utf-8") != new:   # 同じなら書かない。別のテストの MAME が読んでいる間は、書こうとするとエラーになる
        path.write_text(new, encoding="utf-8", newline="\n")
    return folder


def run_one(name, game):
    """1 本を起動して画面を保存し、(ゲーム, 終わりの番号, 画面の枚数) を返す。run から並列に呼ばれる。"""
    out = ROOT / "r" / name / game
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("snap/**/f*.png"):       # 前の回の画面が混ざらないように消す（自分が作った画面だけ）
        old.unlink()
    bios = ROOT / "b" / name                     # 中に BIOS がある事は、run が先に調べている
    region = "asia" if (bios / "aes" / "neo-epo.bin").exists() else "japan"
    cmd = [place("mame"), "aes", game, "-bios", region, "-rompath", f"{bios};{place('mvs_roms')}",
           "-hashpath", str(ROOT / "hash_fixed"), "-seconds_to_run", str(SECONDS),
           "-autoboot_script", str(HERE / "regress_aes.lua"), "-autoboot_delay", "0",
           "-snapshot_directory", "snap", "-nvram_directory", "nv", "-cfg_directory", "cfg",
           "-video", "none", "-sound", "none", "-noreadconfig", "-nowriteconfig", "-noplugins", "-window",
           "-skip_gameinfo", "-nothrottle"]
    with open(out / "mame.txt", "wb") as log:
        try:
            code = subprocess.run(cmd, cwd=out, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, timeout=400).returncode
        except subprocess.TimeoutExpired:
            code = "時間切れ"
    return game, code, len(list(out.glob("snap/**/f*.png")))


def run(name, names):
    """指定したゲーム（無ければ全部）を起動し、最後まで動かなかった物を出す。1 本でもあれば 1 を返す（終わりの番号になる）。
    本物の BIOS でも MAME が止まるゲームがあるので、1 でも失敗とは限らない。出た名前を互換性.md の一覧と比べる。"""
    targets = list(dict.fromkeys(names or games()))   # 同じゲームを 2 回書いても、同じフォルダを同時に使わない
    for x in (name, *targets):                   # どちらもフォルダの名前になり、中の古い画面を消すので、先に調べる
        folder_name(x)
    have = [f for f in ("neo-epo.bin", "neo-po.bin") if (ROOT / "b" / name / "aes" / f).exists()]
    if len(have) != 1:
        sys.exit(f"{ROOT / 'b' / name / 'aes'} には、neo-epo.bin か neo-po.bin のどちらか 1 つだけを入れてください（今ある物：{have}）")
    fixed_list()
    with ThreadPoolExecutor(JOBS) as pool:
        rows = list(pool.map(lambda g: run_one(name, g), targets))
    bad = [r for r in rows if r[1] != 0 or r[2] < SHOTS]
    print(f"{name}：{len(rows)} 本。最後まで動かなかった物 {len(bad)}（かっこの中は、終わりの番号と画面の枚数）", *(f"{g}({c},{n})" for g, c, n in bad))
    return 1 if bad else 0


def compare(job):
    """1 本の画面を比べ、表の 1 行を返す。cmp から並列に呼ばれる。"""
    import numpy as np
    from PIL import Image
    real, own, game = job
    def load(name):                              # 細かい動きの差を消すため、40×28 点に縮める
        files = sorted((ROOT / "r" / name / game).glob("snap/**/f*.png"))
        return [np.asarray(Image.open(p).convert("RGB").resize((40, 28), Image.BOX), dtype=np.int16) for p in files]
    a, b = load(real), load(own)
    if not a or not b:
        return game, -1, len(a), len(b), 0, 0, 0, 0, 0, 0
    lit = [x for x in a if x.max() >= DARK]      # 真っ黒の画面は、似ているかを数えない
    seen = [y for y in b if y.max() >= DARK]     # 自作の真っ黒の画面を、暗い画面と「似ている」と数えないように除く
    near = sum(any(np.abs(x - y).mean() < NEAR for y in seen) for x in lit)
    kinds = lambda v: len({x.tobytes() for x in v})
    black = lambda v: sum(int(x.max() < DARK) for x in v)
    return (game, round(100 * near / max(1, len(lit))), len(a), len(b), kinds(a), kinds(b), black(a), black(b),
            kinds(a[-10:]), kinds(b[-10:]))      # 最後の 10 枚（20 秒）の種類が少なければ、止まっている疑い


def cmp(real, own):
    """2 つの結果を比べて、r/自作の名前_cmp.tsv に表を書き、割合ごとの本数と、悪い疑いのあるゲームを出す。"""
    names = sorted(p.name for p in (ROOT / "r" / folder_name(real)).iterdir() if p.is_dir())
    folder_name(own)
    with ProcessPoolExecutor(min(16, os.cpu_count() or 1)) as pool:
        rows = list(pool.map(compare, [(real, own, g) for g in names]))
    with open(ROOT / "r" / f"{own}_cmp.tsv", "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(["ゲーム", "似た画面の割合", "枚数(本物)", "枚数(自作)", "種類(本物)", "種類(自作)", "黒(本物)", "黒(自作)", "最後の種類(本物)", "最後の種類(自作)"])
        w.writerows(rows)
    for label, low, high in (("撮れない", -1, -1), ("0〜19%", 0, 19), ("20〜49%", 20, 49), ("50〜79%", 50, 79), ("80% 以上", 80, 100)):
        hit = [r[0] for r in rows if low <= r[1] <= high]
        print(f"{label}：{len(hit)}", *(hit if high < 50 else []))
    ok = [r for r in rows if r[1] >= 0]
    print("自作だけ撮れない：", *(r[0] for r in rows if r[2] and not r[3]))
    print("自作だけ止まっている・黒い疑い：", *(r[0] for r in ok if r[9] <= r[8] - 3 or r[7] >= r[6] + 3))
    print("両方とも止まっている疑い：", *(r[0] for r in ok if r[8] <= 3 and r[9] <= 3))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) >= 3 and sys.argv[1] == "run":
        sys.exit(run(sys.argv[2], sys.argv[3:]))
    elif len(sys.argv) == 4 and sys.argv[1] == "cmp":
        cmp(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
