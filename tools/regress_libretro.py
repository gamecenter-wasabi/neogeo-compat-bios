"""RetroArch 用のコア（FBNeo・NeoCD・Geolith）で、手元のゲームを全部起動し、自作と本物の BIOS の画面を比べる。

役割：MAME 以外のエミュレーターでも動くかを、全部のゲームで確認する。1 本ずつの起動は run_libretro.py が行う。
使い方（README.md のあるフォルダから。numpy と Pillow が要る）：
  python tools/regress_libretro.py run 種類 名前 [ゲーム …] … 起動して画面を保存する。種類は cd・mvs・mvsj（日本版）・aes・aesj（日本版）と、
                                                                 何も押さずにデモを見る cdd・mvsd・aesd、
                                                                 約 8 分動かして、途中で止まらないかを見る cdl。
                                                                 Geolith で同じ事をする cdg・cdgd・cdgl、FBNeo で cd と同じ事をする cdf、
                                                                 Geolith のカートリッジの geom（MVS）・geomj（MVS の日本版）・geoa（AES）
  python tools/regress_libretro.py vary 種類 名前 回数 [ゲーム …] … 操作を毎回変えて長く動かし、途中で画面が止まった回を数える。
                                                                 種類は cd・cdg・cdf・mvs・aes・aesj・geom・geoa。結果は r/名前_種類_vary.tsv
  python tools/regress_libretro.py vary2 …（引数は vary と同じ） … 2P も同時に操作する。結果は r/名前_種類2_vary.tsv（stops の種類には「mvs2」のように書く）
  python tools/regress_libretro.py stops 本物の名前 自作の名前 種類 … vary の 2 つの表を比べ、自作の方が多く止まるゲームを出す
  python tools/regress_libretro.py cmp 本物の名前 自作の名前  … 画面を比べ、表（TSV）を書く（regress_aes.py の cmp と同じ処理）

場所は、設定（local_settings.py）の emu_tmp のフォルダで決まる。
  cores/        neocd_libretro.dll・fbneo_libretro.dll・geolith_libretro.dll
  sys/名前/     BIOS のフォルダ。名前の「_」より前がここの名前になる（例：own_mvs なら sys/own）。
                NeoCD は neocd/ の neocd.bin と 000-lo.lo、FBNeo は fbneo/patched/ の neogeo.zip（CD は neocdz.zip）、
                Geolith は neocdz.zip・neogeo.zip・aes.zip（フォルダのすぐ下）を読む
  r/名前/ゲーム/snap/  保存した画面。同じ名前でもう一度動かすと、前の結果を消してから作る

Geolith は、BIOS の ROM から直接送る DMA を飛ばす（ほかのコアは受け付けるので、画面の崩れに気付けない）。
本物の BIOS はこの送り方をしないので、飛ばした記録が 1 回でもあれば、最後まで動いても不合格にする。

vary が要る理由：決まった時刻に同じボタンを押すテストは、何回動かしても同じ展開になる。天外魔境 真伝が対戦の途中で止まる不具合は、
それで見落とした。ボタンと間隔を回ごとに変えると、回数の分だけ違う展開になる。
"""
import ctypes
import hashlib
import os
import random
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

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
    # 日本版の BIOS（vs-bios.rom）。fbneo-neogeo-mode=MVS_JAP では、本物の BIOS でも海外版のままだったので、ゲームごとの「BIOS」の項目で選ぶ。@ はゲームの名前に替わる
    "mvsj": ("fbneo", 3000, "1500:Select,1560:Select,1620:Start,1740:Start", 1800, ["fbneo-neogeo-mode=DIPSWITCH", "fbneo-dipswitch-@-BIOS=MVS Japan ver. 6 (? slot)"]),
    "aes": ("fbneo", 3000, "1500:Start,1620:Start,1740:Start", 1800, ["fbneo-neogeo-mode=AES_EUR"]),
    "aesj": ("fbneo", 3000, "1500:Start,1620:Start,1740:Start", 1800, ["fbneo-neogeo-mode=AES_JAP"]),
    # 何も押さない。デモからタイトルへ戻る所までを見る（kof2k4se は、ボタンを押すテストでは、デモの前の再起動に気付けなかった）
    "cdd": ("neocd", 7200, "", 0, []),
    # 長く遊んだ時だけ止まる不具合を見つける（KOF '98 などは、読み込みの判定に 8 回続けて落ちると止まるので、短いテストでは気付けなかった）
    "cdl": ("neocd", 30000, "3000:Start,3300:Start,3600:Start,9000:Start,15000:Start,21000:Start", 3700, []),
    "cdf": ("fbneo", 5400, "3000:Start,3300:Start,3600:Start", 3700, []),   # CD を 3 倍速で動かすので、1 セクターの処理が遅いと取りこぼす
    "mvsd": ("fbneo", 4800, "", 0, ["fbneo-neogeo-mode=MVS_EUR"]),
    "aesd": ("fbneo", 4800, "", 0, ["fbneo-neogeo-mode=AES_EUR"]),
}

# Geolith の 3 つは、NeoCD の同じ種類と、時間も操作も同じにする（結果を並べて比べられるように）
KINDS |= {new: ("geolith", *KINDS[old][1:]) for new, old in (("cdg", "cd"), ("cdgd", "cdd"), ("cdgl", "cdl"))}


# カートリッジは、FBNeo の同じ種類と時間も操作も同じにする。地域はヨーロッパ（FBNeo の MVS_EUR・AES_EUR に合わせる）
KINDS |= {new: ("geolith", *KINDS[old][1:4], [f"geolith_system_type={old}", "geolith_region=eu"]) for new, old in (("geom", "mvs"), ("geoa", "aes"))}
KINDS["geomj"] = (*KINDS["geom"][:4], ["geolith_system_type=mvs", "geolith_region=jp"])     # 日本版の BIOS（japan-j3.bin）

# vary の {種類: (フレームの数, 最初にスタートを押す時刻)}。CD は読み込みを待つので長い。カートリッジの 15000 は約 4 分で、対戦 2〜3 回分
VARY = {k: (24000, 3000) for k in ("cd", "cdg", "cdf")} | {k: (15000, 1500) for k in ("mvs", "aes", "mvsj", "aesj", "geom", "geomj", "geoa")}
VARY_EVERY = 500                                 # vary で画面を残す間隔（約 8 秒）。書く量を減らすため、ふつうのテストより広い
STILL, SAME = 8, 3                               # 最後の 8 枚（約 1 分）以上が 3 種類以下の画面だけなら「止まった」とする
REBOOT = 0.15                                    # 起動画面のロゴと同じ点がこの割合より多ければ、起動し直したとみなす（rebooted）
OPPOSITE = {"Left": "Right", "Right": "Left", "Up": "Down", "Down": "Up"}   # random_keys が、同時に押さない組
CHANGED = 0.04                                   # 違う点がこの割合より少なければ同じ画面とみなす。天外魔境の停止では、水車だけが回り続けて 3% 変わった。動いている対戦は 70% 以上


def contents(kind):
    """種類に合うゲームを {名前: ファイル} で返す。カートリッジは、AES のテストと同じ一覧（MAME の一覧にある物）を使う。"""
    if kind in ("geom", "geomj", "geoa"):                 # Geolith は ZIP を読めないので、make_neo.py で変えた物を使う
        have = {p.stem: p for p in sorted(Path(place("neo_roms")).glob("*.neo"))}
        if lost := [g for g in games() if g not in have]:    # 抜けたまま全件合格にしない
            sys.exit(f".neo に変えていないゲームがあります。先に make_neo.py を動かしてください：{lost[:10]}")
        return have
    if KINDS[kind][0] in ("neocd", "geolith") or kind == "cdf":
        folder = Path(place("cd_discs"))
        # FBNeo は、フォルダの名前でネオジオ CD のゲームかを見分ける。違う名前だとエラーの画面が出るだけで、終わりの番号は 0 になる
        if kind == "cdf" and folder.name.lower() != "neocd":
            sys.exit(f"FBNeo で CD のゲームを動かす時は、cd_discs のフォルダの名前を neocd にしてください（今は {folder.name}）")
        return {p.stem: p for p in sorted(folder.glob("*.chd"))}
    return {g: Path(place("mvs_roms"), f"{g}.zip") for g in games()}


def random_keys(kind, game, seed, player=1):
    """回ごとに違うボタン操作を、run_libretro.py の --keys の形の文字で返す。vary から呼ばれる。

    ゲームと回の番号だけで決まるので、本物と自作に同じ操作を与えられ、止まった回をもう一度動かす事もできる。
    """
    frames, start = VARY[kind]
    dice = random.Random(f"{game}-{seed}" if player == 1 else f"{game}-{seed}-{player}P")   # 1P は、2P を足す前と同じ操作のままにする
    keys = []
    for at in range(start, frames - 300, 1500):  # 約 25 秒ごとに、始める・コンティニューする
        at += dice.randrange(60)
        if kind in ("mvs", "mvsj", "geom", "geomj"):              # 業務用は、先にコインを入れる
            keys += [f"{at}:Select", f"{at + 60}:Select"]
        keys += [f"{at + 120}:Start", f"{at + 200}:Start"]   # 2 回押す。家庭用では 1 回目が一時停止になる事があり、2 回目で元に戻る
    at = start + 400
    held = {}                                    # 方向ごとの、離すフレーム
    while at < frames - 100:
        name = dice.choice(("B", "B", "A", "Y", "X", "Left", "Right", "Right", "Up", "Down"))   # 攻撃と移動。B はネオジオの A ボタン
        length = dice.choice((8, 8, 20, 45))
        # 反対の方向をまだ押していれば、A ボタンに替える。本物のコントローラーでは同時に入らず、リアルバウト餓狼伝説 2 は、これでキャラクターの番号が壊れる
        if held.get(OPPOSITE.get(name), 0) >= at:
            name = "B"
        held[name] = max(held.get(name, 0), at + length)     # 前に長く押した分がまだ残っている事もある
        keys.append(f"{at}:{name}:{length}")
        at += dice.randrange(20, 90)
    return ",".join(keys)


def stopped_at(folder):
    """画面の PNG を順に見て、(枚数, 止まったと見られる区間の始まりのフレーム。止まっていなければ 0, 展開の印) を返す。vary から呼ばれる。

    区間には、止まる直前の動いていた画面が 2 枚まで入る事があるので、始まりは最大で約 1,000 フレーム早く出る。
    動きの少ない題名や選択の画面も当てはまるので、これは「調べる候補」で、不具合と決めるのは画面を見た後にする。

    同じ画面かは、違う点の割合で決める。止まった画面でも、テストが入れるコインの数字や点滅する文字は変わるため。
    """
    files = sorted(folder.glob("*.png"))
    shots = [np.asarray(Image.open(p).convert("RGB"), dtype=np.int16) for p in files]
    seen, first = [], len(shots)                 # seen＝終わりの方に出た画面の種類（SAME 種類まで）
    while first:                                 # 終わりから前へ、同じ画面だけが続く所をたどる
        shot = shots[first - 1]
        if not any(shot.shape == x.shape and (abs(shot - x).max(axis=2) > 24).mean() < CHANGED for x in seen):
            if len(seen) == SAME:
                break
            seen.append(shot)
        first -= 1
    mark = hashlib.md5(b"".join(x.tobytes() for x in shots)).hexdigest()[:8]
    return len(shots), (first + 1) * VARY_EVERY if len(shots) - first >= STILL else 0, mark


def interval(kind):
    """run で画面を残す間隔（フレーム）を返す。長く動かす種類は、書く量を減らすため約 17 秒ごとにする。"""
    return 1000 if kind in ("cdl", "cdgl") else EVERY


def run_one(kind, name, game, path, seed=None, two=False):
    """1 本を起動して画面を保存し、(ゲーム, 終わりの番号) を返す。run と vary から並列に呼ばれる。seed は vary の回の番号、two は 2P も操作するか。"""
    core, frames, keys, mash, options = KINDS[kind]
    out = ROOT / "r" / name / (game if seed is None else f"{game}_{seed}")
    every = interval(kind)
    if seed is not None:
        frames, keys, mash, every = VARY[kind][0], random_keys(kind, game, seed), 0, VARY_EVERY
    shutil.rmtree(out, ignore_errors=True)       # 前の回の画面とセーブが混ざらないように消す
    out.mkdir(parents=True)
    cmd = [sys.executable, str(HERE / "run_libretro.py"), str(ROOT / "cores" / f"{core}_libretro.dll"),
           str(ROOT / "sys" / name.split("_")[0]), str(path), str(frames), str(out / "snap"),
           "--every", str(every),
           "--keys", keys, "--mash", str(mash)]
    if two:
        cmd += ["--keys2", random_keys(kind, game, seed, 2)]
    for item in options + (["fbneo-allow-patched-romsets=enabled"] if core == "fbneo" else []):
        cmd += ["--set", item.replace("@", game)]
    if core == "geolith":
        return game, run_geolith(cmd + ["--defaults", "--log"], out, kind not in ("geom", "geomj", "geoa"))
    with open(out / "log.txt", "wb") as log:
        try:
            return game, subprocess.run(cmd, cwd=out, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, timeout=900).returncode
        except subprocess.TimeoutExpired:
            return game, "時間切れ"


def run_geolith(cmd, out, game_is_cd):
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
    if ("CD BIOS family" if game_is_cd else "NGH:") not in text:   # ゲームを始めると必ず出る行。無ければログが届いていないので、0 回と数えてはいけない
        return "コアのログが無い"
    skipped = text.count("DMA to unknown address")
    return f"飛ばされた DMA {skipped} 回" if skipped else 0


def rebooted(folder):
    """ゲームが始まった後に、起動画面のロゴがもう 1 度出ているか、起動画面が 1 枚も撮れていなければ True。自作の BIOS の CD の画面（EVERY ごと）で使う。run から呼ばれる。

    例外で起動し直す事を繰り返すゲームは、異常終了もせず、画面も動き続けるので、ほかの判定では気付けない（Viewpoint で見落とした）。
    ロゴの炎は動くので、画面全体ではなく、ロゴの光っている点のうち同じ色の割合で決める。
    """
    shots = [np.asarray(Image.open(p).convert("RGB").resize((160, 112)), dtype=np.int16) for p in sorted(folder.glob("*.png"))]
    logos = [(x, x.max(axis=2) > 24) for x in shots[:7]]             # 最初の約 14 秒＝起動画面
    most = max((lit.mean() for _x, lit in logos), default=0)
    if not most:                                                     # 起動画面が 1 枚も撮れていないと、起動し直しを見分けられない
        return True
    logos = [(x, lit) for x, lit in logos if lit.mean() > most / 2]  # ロゴが大きく出ている画面だけを使う
    # 20 枚目（約 40 秒）からを調べる。73 本を 3 つのコアで測ると、正常なゲームは 0.11 以下、起動し直した時は 0.20 以上だった
    return any((abs(y - x).max(axis=2) <= 24)[lit].mean() > REBOOT for y in shots[20:] for x, lit in logos)


def check(kind, name, names):
    """BIOS とゲームのファイルがあるかを調べ、動かすゲームの {名前: ファイル} を返す。run と vary の最初に呼ばれる。無い物があれば止める。"""
    folder_name(name)                            # フォルダの名前になり、中を消すので先に調べる
    if not (ROOT / "sys" / name.split("_")[0]).is_dir():
        sys.exit(f"BIOS のフォルダがありません：{ROOT / 'sys' / name.split('_')[0]}")
    need = {"geom": "neogeo.zip", "geomj": "neogeo.zip", "geoa": "aes.zip"}.get(kind, "neocdz.zip")
    if KINDS[kind][0] == "geolith" and not (ROOT / "sys" / name.split("_")[0] / need).is_file():
        sys.exit(f"Geolith が読む BIOS がありません：{ROOT / 'sys' / name.split('_')[0] / need}")
    table = contents(kind)
    if not table:                                # 場所の指定を間違えて 0 本の時に、合格にしない
        sys.exit("ゲームが 1 本も見つかりません。local_settings.json の場所を確認してください")
    if unknown := [n for n in names if n not in table]:
        sys.exit(f"知らないゲームです：{unknown}")
    return {n: table[n] for n in names or table}


def run(kind, name, names):
    """指定したゲーム（無ければ全部）を起動し、最後まで動かなかった物（Geolith は、飛ばされた DMA があった物も）を出す。1 本でもあれば、終わりの番号を 1 にする。"""
    table = check(kind, name, names)
    need = KINDS[kind][1] // interval(kind)      # 最後まで動いた時の、画面の枚数

    # 本物のロゴは小さく、ほかの画面と偶然に重なるので調べない。カートリッジは起動画面が短く、間隔の長い種類は起動画面が写らない
    logo = kind in ("cd", "cdd", "cdg", "cdgd", "cdf") and not name.startswith("real")

    def one(game):
        code = run_one(kind, name, game, table[game])[1]
        shots = sum(p.read_bytes()[-8:-4] == b"IEND" for p in (ROOT / "r" / name / game / "snap").glob("*.png"))     # 最後まで書けた PNG だけを数える
        code = code or (f"画面 {shots} 枚" if shots < need else 0)           # 番号が 0 でも、途中で終わっていれば合格にしない
        return game, code or ("起動し直した疑い" if logo and rebooted(ROOT / "r" / name / game / "snap") else 0)

    with ThreadPoolExecutor(JOBS) as pool:
        rows = list(pool.map(one, table))
    bad = [r for r in rows if r[1] != 0]
    print(f"{name}：{len(rows)} 本。不合格 {len(bad)}", *(f"{g}({c})" for g, c in bad), sep="\n  ")
    return 1 if bad else 0


def vary(kind, name, count, names, two=False):
    """ゲームごとに count 回、操作を変えて動かし、止まった回を表に書く。1 回でも起動に失敗すれば、終わりの番号を 1 にする。

    止まらなかった回の画面は、表を書いたら消す（全部のゲームでは数万枚になるため）。
    """
    table = check(kind, name, names)
    name = f"{name}_{kind}{2 if two else ''}_vary"

    def one(job):
        game, seed = job
        code = run_one(kind, name, game, table[game], seed, two)[1]
        folder = ROOT / "r" / name / f"{game}_{seed}"
        try:
            shots, stop, mark = stopped_at(folder / "snap")
        except OSError as error:                 # 途中で終わって壊れた PNG。この回だけの失敗にして、ほかのゲームの結果を失わないようにする
            return game, seed, f"画面が読めない（{type(error).__name__}）", 0, "-"
        if code == 0 and shots != VARY[kind][0] // VARY_EVERY:   # 画面が足りないのに「止まらなかった」と数えない
            code = f"画面 {shots} 枚"
        if code == 0 and not stop:
            shutil.rmtree(folder, ignore_errors=True)
        return game, seed, code, stop, mark

    with ThreadPoolExecutor(JOBS) as pool:
        rows = list(pool.map(one, [(g, n) for g in table for n in range(count)]))
    text = "".join("\t".join(map(str, r)) + "\n" for r in rows)
    (ROOT / "r" / f"{name}.tsv").write_text("ゲーム\t回\t終わり\t止まったフレーム\t展開\n" + text, encoding="utf-8", newline="\n")
    bad = [r for r in rows if r[2] != 0]
    print(f"{name}：{len(table)} 本 × {count} 回。起動の失敗 {len(bad)}、止まった回 {sum(r[3] > 0 for r in rows)}、"
          f"違う展開 {len({(r[0], r[4]) for r in rows})}", *(f"{r[0]}({r[2]})" for r in bad[:20]), sep="\n  ")
    return 1 if bad else 0


def stops(real, own, kind):
    """vary の 2 つの表から、自作の方が多く止まるゲームを出す。1 本でもあれば、終わりの番号を 1 にする。

    同じ操作でも、本物と自作では起動の時間が少し違い、展開は同じにならない。1 回ずつではなく、止まった回数を比べる。
    回数の差は偶然でも出るので、出たゲームは回数を増やして調べ直す（不具合と決めるのはその後）。
    """
    count = []
    for name in (real, own):
        rows = [x.split("\t") for x in (ROOT / "r" / f"{name}_{kind}_vary.tsv").read_text(encoding="utf-8").splitlines()[1:]]
        got = {}                                 # ゲームごとの (最後まで動いた回, そのうち止まった回, 起動に失敗した回)
        for game, _seed, code, stop, _mark in rows:
            good, still, bad = got.get(game, (0, 0, 0))
            got[game] = (good, still, bad + 1) if code != "0" else (good + 1, still + (stop != "0"), bad)
        count.append(got)
    both = [g for g in count[0] if g in count[1]]
    more = [g for g in both if not count[0][g][0] or not count[1][g][0]                              # 1 回も最後まで動かず、比べられない
            or count[1][g][1] * count[0][g][0] > count[0][g][1] * count[1][g][0]     # 止まった割合が、本物より多い
            or count[1][g][2] * sum(count[0][g][::2]) > count[0][g][2] * sum(count[1][g][::2])]      # 起動に失敗した割合が、本物より多い
    lost = [g for g in count[0] if g not in count[1]]                                                # 自作で動かしていないゲーム。合格と数えない
    print(f"比べたゲーム {len(both)}（自作だけにある物 {len(count[1].keys() - count[0].keys())}、本物だけにある物 {len(lost)}：{lost[:5]}）。自作の方が多く止まる {len(more)}",
          *(f"{g} 本物 {count[0][g][1]}/{count[0][g][0]} 自作 {count[1][g][1]}/{count[1][g][0]} 起動の失敗 {count[0][g][2]}・{count[1][g][2]}" for g in more), sep="\n  ")
    return 1 if more or lost or not both else 0


if __name__ == "__main__":
    if os.name == "nt":                          # 長いテストの間もパソコンを使えるように、優先度を「通常以下」（0x4000）にする。動かすコアにも引き継がれる
        ctypes.windll.kernel32.SetPriorityClass(ctypes.c_void_p(-1), 0x4000)
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) >= 4 and sys.argv[1] == "run" and sys.argv[2] in KINDS:
        sys.exit(run(sys.argv[2], sys.argv[3], sys.argv[4:]))
    elif len(sys.argv) >= 5 and sys.argv[1] in ("vary", "vary2") and sys.argv[2] in VARY and sys.argv[4].isdigit() and int(sys.argv[4]):
        sys.exit(vary(sys.argv[2], sys.argv[3], int(sys.argv[4]), sys.argv[5:], sys.argv[1] == "vary2"))
    elif len(sys.argv) == 5 and sys.argv[1] == "stops":
        sys.exit(stops(*sys.argv[2:]))
    elif len(sys.argv) == 4 and sys.argv[1] == "cmp":
        cmp(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
