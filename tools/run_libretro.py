"""RetroArch 用のコア（FBNeo・NeoCD など）を、RetroArch の本体と画面なしで動かし、決めたフレームの画面を PNG で残す。

役割：MAME 以外のエミュレーターでも、自作の BIOS でゲームが動くかを確認する。
呼ばれる所：regress_libretro.py と、手での確認。
使い方：python run_libretro.py コアの.dll BIOS のフォルダ ゲームのファイル フレームの数 出力のフォルダ
        [--shots 300,600] [--every 120] [--set 名前=値 …] [--keys 1200:Start,1560:B] [--mash 1560] [--ram 600] [--wav] [--log]
・--every：この間隔ごとにも画面を残す。--set：コアの設定。--keys：そのフレームから 8 フレームだけ押すボタン。2400:B:90 のように書くと、90 フレーム押し続ける。
・--keys2：2P のボタン。書き方は --keys と同じ。書かなければ、2P は何も押さない。
・--mash：このフレームから、約 1 秒ごとに B（ネオジオの A ボタン）を 8 フレームずつ押す。
・--ram 600,900：そのフレームのメインメモリーを ramフレーム.bin に残す（コアが見せている物を、そのままの並びで）。
・--wav：コアが出した音を sound.wav に残す（16 ビットのステレオ。速さはコアが答えた値）。
・--sram-in ファイル：始める前に、セーブの中身をこのファイルから入れる。--sram-out ファイル：終わった時の中身を書き出す。
・--log：コアの設定の一覧と、コアのログを全部出す。
・--defaults：--set で決めていない設定に、コアの一覧の最初の値（初めの値）を返す。Geolith は、値が返らないと画面が真っ黒になるので要る。
終わりの番号：0＝最後まで動いた、2＝ゲームを読み込めなかった。
"""

import argparse
import ctypes as C
import pathlib
import sys
import wave

from PIL import Image

# libretro のパッドの番号（libretro.h で決まっている値）
PAD = {"B": 0, "Y": 1, "Select": 2, "Start": 3, "Up": 4, "Down": 5, "Left": 6, "Right": 7, "A": 8, "X": 9, "L": 10, "R": 11, "L2": 12, "R2": 13}
HOLD = 8          # ボタンを押し続けるフレームの数

ap = argparse.ArgumentParser()
ap.add_argument("core"), ap.add_argument("system"), ap.add_argument("content")
ap.add_argument("frames", type=int), ap.add_argument("out")
ap.add_argument("--shots", default=""), ap.add_argument("--every", type=int, default=0)
ap.add_argument("--set", action="append", default=[]), ap.add_argument("--keys", default="")
ap.add_argument("--ram", default=""), ap.add_argument("--mash", type=int, default=0), ap.add_argument("--log", action="store_true"), ap.add_argument("--wav", action="store_true")
ap.add_argument("--keys2", default="")
ap.add_argument("--sram-in"), ap.add_argument("--sram-out"), ap.add_argument("--defaults", action="store_true")
arg = ap.parse_args()

out = pathlib.Path(arg.out).resolve()
out.mkdir(parents=True, exist_ok=True)
shots = {int(x) for x in arg.shots.split(",") if x}
ram_at = {int(x) for x in arg.ram.split(",") if x}
# コアは文字列の番地を覚えて使うので、終わるまで消えない変数に持っておく
options = {k.encode(): v.encode() for k, v in (x.split("=", 1) for x in arg.set)}
system_dir = str(pathlib.Path(arg.system).resolve()).encode()
save_dir = str(out).encode()
content = str(pathlib.Path(arg.content).resolve()).encode()

# 決めた時刻に押すボタンの集まり（フレーム、パッドの番号）
held = (set(), set())                                       # 1P と 2P
for side, keys in zip(held, (arg.keys, arg.keys2)):
    for item in filter(None, keys.split(",")):
        at, name, *long = item.split(":")                   # long＝押し続けるフレームの数（書かない時は HOLD）
        side.update((int(at) + n, PAD[name]) for n in range(int(long[0]) if long else HOLD))


class Variable(C.Structure):
    _fields_ = [("key", C.c_char_p), ("value", C.c_char_p)]


class GameInfo(C.Structure):
    _fields_ = [("path", C.c_char_p), ("data", C.c_void_p), ("size", C.c_size_t), ("meta", C.c_char_p)]


class SystemInfo(C.Structure):
    _fields_ = [("name", C.c_char_p), ("version", C.c_char_p), ("extensions", C.c_char_p),
                ("need_fullpath", C.c_bool), ("block_extract", C.c_bool)]


ENV = C.CFUNCTYPE(C.c_bool, C.c_uint, C.c_void_p)
VIDEO = C.CFUNCTYPE(None, C.c_void_p, C.c_uint, C.c_uint, C.c_size_t)
SAMPLE = C.CFUNCTYPE(None, C.c_int16, C.c_int16)
BATCH = C.CFUNCTYPE(C.c_size_t, C.c_void_p, C.c_size_t)
POLL = C.CFUNCTYPE(None)
INPUT = C.CFUNCTYPE(C.c_int16, C.c_uint, C.c_uint, C.c_uint, C.c_uint)
LOG = C.CFUNCTYPE(None, C.c_int, C.c_char_p, C.c_void_p, C.c_void_p, C.c_void_p, C.c_void_p)

now = {"frame": 0, "format": 0, "image": None, "logs": [], "asked": {}}


@LOG
def on_log(_level, text, *values):
    """コアのログを受け取る。書式の %s などは、C の関数に渡して文字列にする。

    動き始めた後（frame が 1 以上）のログは、--log の時だけ残す。同じ行を出し続けるゲーム（本物の BIOS で動かした ironclad）で、
    1 分に約 2GB ずつメモリーを使い、パソコンの空きが無くなったため。読み込みに失敗した時に見せるログは、動き始める前の分なので残る。
    """
    if not text or (now["frame"] and not arg.log):
        return
    buf = C.create_string_buffer(2048)
    C.cdll.msvcrt._snprintf(buf, 2047, text, *(C.c_void_p(v) for v in values))
    now["logs"].append(buf.value.decode("utf-8", "replace").rstrip())


def give_text(data, text):
    """コアが渡した場所へ、文字列の番地を書く。"""
    C.cast(data, C.POINTER(C.c_char_p))[0] = text


@ENV
def on_env(command, data):
    """コアからの問い合わせに答える。番号は libretro.h の RETRO_ENVIRONMENT_*。知らない物は False（対応なし）。"""
    command &= 0xffff
    if command in (9, 30):                                  # BIOS のフォルダ
        give_text(data, system_dir)
    elif command == 31:                                     # セーブのフォルダ
        give_text(data, save_dir)
    elif command == 3:                                      # 同じ画面の時は、画面を渡さなくてよい
        C.cast(data, C.POINTER(C.c_bool))[0] = True
    elif command == 10:                                     # 画面の形式（0＝1555、1＝8888、2＝565）
        now["format"] = C.cast(data, C.POINTER(C.c_int))[0]
    elif command == 15:                                     # 設定の値
        var = C.cast(data, C.POINTER(Variable))[0]
        now["asked"].setdefault(var.key, options.get(var.key))
        C.cast(data, C.POINTER(Variable))[0].value = options.get(var.key)
        return var.key in options
    elif command == 16:                                     # 設定の一覧（名前と、選べる値）
        table = C.cast(data, C.POINTER(Variable))
        i = 0
        while table[i].key:
            now["asked"][table[i].key] = table[i].value
            if arg.defaults:                                # 値は「説明; 初めの値|ほかの値|…」の形
                options.setdefault(table[i].key, table[i].value.partition(b"; ")[2].split(b"|")[0])
            i += 1
    elif command == 17:                                     # 途中で設定は変えない
        C.cast(data, C.POINTER(C.c_bool))[0] = False
    elif command == 27:                                     # ログの受け取り口
        C.cast(data, C.POINTER(LOG))[0] = on_log
    elif command == 52:                                     # 古い形の設定の一覧（上の 16）だけを受け付ける
        C.cast(data, C.POINTER(C.c_uint))[0] = 0
    else:
        return False
    return True


@VIDEO
def on_video(data, width, height, pitch):
    if data:                                                # 空の時は、前と同じ画面
        now["image"] = (C.string_at(data, pitch * height), width, height, pitch, now["format"])


@INPUT
def on_input(port, device, _index, button):
    if port > 1 or (device & 0xff) != 1:                    # 1P と 2P のパッドだけ
        return 0
    f = now["frame"]
    if not port and arg.mash and f >= arg.mash and f % 60 < HOLD and button == PAD["B"]:
        return 1
    return int((f, button) in held[port])


sound = []                                                  # --wav の時だけ、コアが渡した音を順にためる


@SAMPLE
def on_sample(left, right):
    """音を 1 組ずつ渡すコアのための受け取り口。"""
    if arg.wav:
        sound.append(left.to_bytes(2, "little", signed=True) + right.to_bytes(2, "little", signed=True))


@BATCH
def on_batch(data, count):
    """音をまとめて渡すコアのための受け取り口。1 組は 4 バイト（16 ビット×左右）。"""
    if arg.wav:
        sound.append(C.string_at(data, count * 4))
    return count


on_poll = POLL(lambda: None)


def save(name):
    """今の画面を PNG にする。まだ 1 枚も来ていない時は何もしない。"""
    if not now["image"]:
        return
    raw, w, h, pitch, kind = now["image"]
    mode = {0: "BGR;15", 1: "BGRX", 2: "BGR;16"}[kind]
    Image.frombuffer("RGB", (w, h), raw, "raw", mode, pitch, 1).save(out / name)


core = C.CDLL(str(pathlib.Path(arg.core).resolve()))
core.retro_load_game.restype = C.c_bool
core.retro_get_memory_data.restype = C.c_void_p
core.retro_get_memory_size.restype = C.c_size_t
core.retro_set_environment(on_env)
info = SystemInfo()
core.retro_get_system_info(C.byref(info))
print("コア", info.name.decode(), info.version.decode())
core.retro_init()
core.retro_set_video_refresh(on_video), core.retro_set_audio_sample(on_sample)
core.retro_set_audio_sample_batch(on_batch), core.retro_set_input_poll(on_poll)
core.retro_set_input_state(on_input)

loaded = core.retro_load_game(C.byref(GameInfo(content, None, 0, None)))
print("読み込み", "成功" if loaded else "失敗")
if loaded and arg.sram_in:                                  # 0＝セーブ用のメモリー（RETRO_MEMORY_SAVE_RAM）
    content_in = pathlib.Path(arg.sram_in).read_bytes()
    data, size = core.retro_get_memory_data(0), core.retro_get_memory_size(0)
    if not data or size != len(content_in):                 # 大きさが違う物を入れると、ほかのメモリーを壊す
        sys.exit(f"セーブの大きさが合わない：コア {size}、ファイル {len(content_in)}")
    C.memmove(data, content_in, size)
if loaded:
    for f in range(1, arg.frames + 1):
        now["frame"] = f
        core.retro_run()
        if f in shots or (arg.every and f % arg.every == 0):
            save(f"f{f:05d}.png")
        if f in ram_at:                                     # 2＝メインメモリー（libretro.h の RETRO_MEMORY_SYSTEM_RAM）
            data, size = core.retro_get_memory_data(2), core.retro_get_memory_size(2)
            (out / f"ram{f:05d}.bin").write_bytes(C.string_at(data, size) if data else b"")
if loaded and arg.sram_out:
    data, size = core.retro_get_memory_data(0), core.retro_get_memory_size(0)
    pathlib.Path(arg.sram_out).write_bytes(C.string_at(data, size) if data else b"")
if loaded and arg.wav:
    timing = (C.c_double * 8)()                             # retro_system_av_info。画面の情報 20 バイトの後ろ（24 バイト目から）に、fps・音の速さが続く
    core.retro_get_system_av_info(timing)
    with wave.open(str(out / "sound.wav"), "wb") as f:
        f.setnchannels(2), f.setsampwidth(2), f.setframerate(round(timing[4]))
        f.writeframes(b"".join(sound))
if arg.log or not loaded:
    for key, value in sorted(now["asked"].items()):
        print("設定", key.decode(), (value or b"").decode("utf-8", "replace"))
    print("\n".join(now["logs"]))
sys.stdout.flush()
sys.exit(0 if loaded else 2)
