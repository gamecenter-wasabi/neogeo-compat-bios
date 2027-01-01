"""自作の小さなプログラム（cart.s）を MAME で動かし、BIOS の機能が正しく動くかを、1 つずつ合否で調べる。
市販のゲームは要らない。MVS・AES・CD を合わせて 1 分ほどで終わる。

使い方（README.md のあるフォルダから。先に build.sh・build_aes.sh・build_cd.sh で BIOS を作る）：
  python tests/run_tests.py [mvs jp aes cd]          … out/ の BIOS を調べる（機種を書かなければ全部。jp は MVS の日本版）
  python tests/run_tests.py --bios フォルダ mvs     … ほかのフォルダにある BIOS を調べる
  python tests/run_tests.py --real フォルダ mvs     … 本物の BIOS（neogeo.zip・aes.zip・neocdz.zip）で動かし、
                                                     テストの側が間違っていないかを調べる
  --values を付けると、合否のほかに、読み取った値を全部出す

1 つでも不合格があれば、終わりの番号が 1 になる。一時ファイルは、設定の mvs_tmp の下の selftest に作り、終わったら消す（環境変数 NEOGEO_KEEP=1 で残す）。
--real には、BIOS のほかに、手元のゲーム（puzzledp.zip）と、CD の時はディスク 1 枚と chdman も要る。
BIOS をわざと壊して、このテストが気付くかを調べる道具は mutate.py。
"""
import argparse, array, atexit, datetime, itertools, math, os, re, shutil, struct, subprocess, sys, tempfile, wave, zipfile, zlib
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha1
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tools"))
from local_settings import SETTINGS, place

BASE = Path(place("mvs_tmp")) / "selftest"
BASE.mkdir(parents=True, exist_ok=True)
TMP = Path(tempfile.mkdtemp(prefix="run", dir=BASE))     # 一時ファイルの場所。同時に 2 つ動かしても混ざらないように、動かすたびに新しく作る
if os.environ.get("NEOGEO_KEEP") != "1":            # 終わったら消す（本物の BIOS で動かした時の、ゲームから読んだデータも残さない）。NEOGEO_KEEP=1 で残す
    atexit.register(shutil.rmtree, TMP, ignore_errors=True)
JOBS = int(os.environ.get("NEOGEO_JOBS", "6"))   # 同時に動かす MAME の数
SLOTS = {int(n): name.lower() for name, n in re.findall(r"\.equ S_(\w+),(\d+)", (HERE / "cart.s").read_text(encoding="utf-8"))}
PLAYER = {"A1": "joy:JOY1 10", "B1": "joy:JOY1 20", "C1": "joy:JOY1 40", "D1": "joy:JOY1 80", "A2": "joy:JOY2 10",
          "START1": "joy:START 1", "START2": "joy:START 4", "COIN1": "AUDIO_COIN 1", "COIN2": "AUDIO_COIN 2",
          "SERVICE": "AUDIO_COIN 4", "TEST": "TEST 80", "UP1": "joy:JOY1 1", "DOWN1": "joy:JOY1 2"}                             # MVS の入力：ポート名の末尾とビット
HOME = {"A1": "ctrl1:joy:JOY 10", "B1": "ctrl1:joy:JOY 20", "C1": "ctrl1:joy:JOY 40", "D1": "ctrl1:joy:JOY 80", "DOWN1": "ctrl1:joy:JOY 2",
        "A2": "ctrl2:joy:JOY 10", "START1": "ctrl1:joy:START_SELECT 1", "START2": "ctrl2:joy:START_SELECT 1"}   # AES と CD
CHECK_LOW, CHECK_OK, DOWN, RETURN, CARD, LOAD, UPLOAD, CDDA, RESTART, USER, EMPTY, ASK, HOWTO, CHECK, SPEND = range(1, 16)          # cart.s の commands の順
A = {"req_n": "10100c 2", "req_log": "10100e 4", "n_start": "101020 2", "n_demo_end": "101022 2", "n_coin": "101024 2",
     "start_bits": "101026 1", "start_d0": "101634 4", "start_a5": "101638 4", "ht_done": "101640 2", "ht_state": "101642 2", "ht_text": "101644 2", "ht_fix": "101646 2", "ht_regs": "101648 2", "sound": "320000 1",
     "ht_up": "40004a 2", "ht_right": "40004e 2", "ht_down": "400052 2", "ht_a": "40006a 2", "ht_b": "40006c 2", "credits": "d00034 2", "mode": "10fdaf 1", "players": "10fdb6 2", "frames": "101008 4",
     "p1": "10fd96 1", "p1_last": "10fd95 1", "n_press": "10102c 2", "p2": "10fd9c 1", "p1_copy": "10feea 1", "timer": "10fdda 1", "dec": "10fdb0 4", "region": "10fd83 1", "soft_dip": "10fd84 4", "cab_rate": "d0003a 2", "cab_select": "d00042 1", "cab_timer": "d00044 1", "cab_demo": "d00046 1", "cab_continue": "d0003e 2", "req": "10fdae 1", "au_ready": "10f6d9 1", "cd_tick": "10fb22 2", "user_n": "101032 2", "asking": "101036 2"}   # 読む番地と大きさ


# ---- 操作の台本 ----
def steps(keys, text):
    """読みやすく書いた台本を、selftest.lua の plan.txt の形に直す。1 行：フレーム 操作 引数。b で始まるフレームは、起動から数える。
    操作：ボタンの名前 [長さ]／do 番号（cart.s に処理を頼む）／accept 0 か 1／see 結果の名前 [A の名前]／ほかは selftest.lua と同じ。"""
    out = []
    for line in filter(None, (x.split("#")[0].strip() for x in text.splitlines())):
        at, op, *rest = line.split()
        at = f"b {at[1:]}" if at[0] == "b" else f"r {at}"
        if op in keys:
            out.append(f"{at} press {keys[op]} {rest[0] if rest else 6}")
        elif op == "do":
            out.append(f"{at} poke 101006 2 {globals()[rest[0]]:x}")
        elif op in ("cdda", "ucdda"):            # ucdda は、ユーザーモードで呼ぶ
            out.append(f"{at} poke 101030 2 {rest[0]}\n{at} poke 101006 2 {CDDA if op == 'cdda' else USER:x}")
        elif op == "ask":                        # CARD_ERROR の場面（cart_cd.s の cmd_ask）
            out.append(f"{at} poke 101034 2 {rest[0]}\n{at} poke 101006 2 {ASK:x}")
        elif op == "accept":
            out.append(f"{at} poke 101028 1 {rest[0]}")
        elif op == "see":
            out.append(f"{at} peek {rest[0]} {A[rest[-1]]}")
        else:
            out.append(" ".join([at, op, *rest]))
    return "\n".join(out) + "\n"


COMMON = """
10 A1 70
20 see p1
20 see p1_copy
20 see p1_last
90 A2
93 see p2
93 see p1_off p1
93 see n_press
"""
MVS = COMMON + """
100 START1                  # クレジットが無い時のスタート
110 see start_no_credit n_start
120 COIN1                   # デモの途中のコイン：クレジットが増え、デモ終了が知らされて、開始画面（要求 3）へ進む
180 see credits_coin1 credits
180 see n_demo_end
180 see n_coin
180 see req_log
180 see req_count req_n
182 START2 3                # 開始画面で、クレジットの無い 2P のスタート
187 see start_no_credit2 n_start
188 do CHECK_LOW
192 do CHECK_OK
200 COIN2
220 see credits_coin2 credits
230 SERVICE                 # サービスコイン：2 人とも増える
250 see credits_service credits
255 do DOWN
265 see credits_down credits
270 START2                  # ゲームが断った時は、クレジットを引かない
285 see n_start_refused n_start
285 see bits_refused start_bits
285 see credits_refused credits
290 accept 1
292 START1
310 see bits_ok start_bits
310 see d0_ok start_d0
310 see a5_ok start_a5
310 see credits_start credits
310 see mode_play mode
312 COIN1
320 START1                  # プレイ中の人のスタートは、問い合わせない
335 see n_start_playing n_start
340 do RETURN               # ゲームが終わって戻る。本物は、ここで 260 フレームほどロゴを出す
640 see req_after req_n
640 see req_last req
640 see players_after players
644 accept 0
645 poke 10fdda 1 1         # 開始画面の残り時間を 1 秒にする。1 度断っても、ゲームが認めるまで問い合わせが続く
720 see credits_wait credits
721 accept 1
770 see mode_forced mode
770 see bits_forced start_bits
770 see credits_forced credits
780 do CARD
""" + "".join(f"{940 + 16 * i} SERVICE\n" for i in range(10)) + """
1110 see credits_bcd credits # 10 進数の繰り上がり
1115 slots
1120 TEST 10                 # テストボタン：ゲームをやめて、設定画面へ
1400 see frames_a frames
1410 see frames_b frames
1410 lit settings_lit
1412 quit
"""
# 日本版（見出しの国が 0）。クレジットは 2 人で 1 つ。クレジットの値は、上のバイトが $D00034（共通）、下が $D00035（いつも 0）
CABINET = """
1300 DOWN1                 # 3 番目の「設定」→ 1 番目の「CABINET」
1312 DOWN1
1324 A1
1345 A1
1365 A1
1375 see jp_cab_rate cab_rate
1377 DOWN1
1389 A1
1397 see jp_cab_select cab_select
1399 DOWN1
1409 B1
1417 see jp_cab_timer cab_timer
1419 DOWN1
1429 A1
1437 see jp_cab_demo cab_demo
1437 see jp_cab_continue cab_continue
"""
JAPAN = """
20 see jp_region region
20 see jp_dips soft_dip
100 START1
110 see jp_no_credit n_start
120 COIN1
180 see jp_coin1 credits
182 START2 3                # 開始画面での 2P のスタートは「2 人で始める」なので、1 クレジットでは始まらない
187 see jp_start2_one n_start
190 START1 3                # 1 クレジットで 2 人が同時に押しても、1P だけにはならない
190 START2 3
196 see jp_both_one n_start
200 COIN2
220 see jp_coin2 credits
230 SERVICE
250 see jp_service credits
252 poke 10fdb0 4 02020000  # CREDIT_CHECK：3 クレジットから 1P が 2、残りの 1 から 2P が 2
253 do CHECK
256 see jp_check_each dec
258 poke 10fdb0 4 00020000  # 開始画面で 2P の数だけなら、2 倍で見る：4 は足りない
259 do CHECK
262 see jp_check_double dec
264 poke 10fdb0 4 00010000  # 2 は足りる
265 do CHECK
268 see jp_check_two dec
270 poke 10fdb0 4 04010000  # 1P が足りなければ、残りは 0 とみなす
271 do CHECK
274 see jp_check_zero dec
276 poke 10fdb0 2 0101      # CREDIT_DOWN：2 人の分を、同じクレジットから引く
277 do SPEND
282 see jp_down_two credits
284 poke 10fdb0 2 0200      # 足りなければ 0 になる
285 do SPEND
290 see jp_down_floor credits
300 COIN1
320 COIN2
350 START2                  # 2 クレジットあれば、2 人で始めるかを問い合わせる。断られたら引かない
365 see jp_refused_n n_start
365 see jp_refused_bits start_bits
365 see jp_refused credits
370 accept 1
372 START2
390 see jp_two_bits start_bits
390 see jp_two_credits credits
390 see jp_two_players players
400 poke 10fdb6 2 0100      # ここから、1P だけがプレイしている事にする
402 START2                  # クレジットが無ければ、加われない
415 see jp_join_none n_start
420 COIN2
440 poke 10fdb0 4 00010000  # プレイの途中は、2P の数を 2 倍にしない
441 do CHECK
444 see jp_check_join dec
450 START2                  # 1 クレジットで、2P だけが加わる
465 see jp_join_bits start_bits
465 see jp_join_credits credits
470 poke 3a001d 1 0         # 筐体の設定を変える：始める時は 2 枚で 1、コンティニューは 1 枚で 3（日本版は、コンティニューの設定を使わない）
470 poke d0003a 2 0201
470 poke d0003e 2 0103
470 poke 3a000d 1 0
472 poke 10fdb6 2 0201      # 1P がコンティニュー待ち
474 COIN1
490 COIN2                   # 枚数は投入口ごとに数えるので、1 枚ずつでは増えない
510 see jp_slots credits
512 COIN1
530 see jp_continue credits
532 START1                  # コンティニュー待ちの 1P が続ける
548 see jp_continue_bits start_bits
548 see jp_continue_used credits
550 COIN2
570 see jp_slot2 credits
580 do RETURN
880 see jp_req_last req     # クレジットが残っているので、開始画面へ
885 poke 10fdda 1 1
1010 see jp_forced_bits start_bits
1010 see jp_forced credits
1015 slots
1020 TEST 10                # 設定画面の「CABINET」：コンティニューの行が無いので、2 行目がゲームの選択になる
""" + CABINET + """
1440 quit
"""
JAPAN_SEPARATE = """
b1 dip DSW 2 0              # ディップスイッチ 2（EXTRA CHUTES）を入れると、対応するゲームでは、日本版でも 1P と 2P を別々に数える
90 poke 3a001d 1 0          # 前の場面で変えた料金を、1 枚で 1 に戻す
90 poke d0003a 2 0101
90 poke 3a000d 1 0
100 COIN1
120 COIN2
140 SERVICE
160 see js_credits credits
170 accept 1
172 START2                  # 2P だけで始まる
190 see js_bits start_bits
190 see js_used credits
192 poke 10fdb0 2 0500      # CREDIT_DOWN：1P が足りなければ 0。2P の残りは減らない
193 do SPEND
198 see js_down credits
200 SERVICE
215 dip DSW 2 2             # 途中でディップスイッチ 2 を切にすると、2P の残りも共通のクレジットになる
225 see js_merge credits
230 quit
"""
JAPAN_SUM = """
b1 dip DSW 2 0              # 見出しの $107 が $10 より小さいゲームは、ディップスイッチ 2 を入れても、2 人分の合計を共通で使う
b1 rom 106 f
100 COIN1
120 COIN2
140 SERVICE                 # 2 人分増える
160 see jt_credits credits
170 accept 2                # 2 人で始めるかを問い合わせて、ゲームが 1P だけを認めた時は、1 だけ引く
172 START2
190 see jt_bits start_bits
190 see jt_used credits
200 SERVICE
216 SERVICE
232 SERVICE
248 SERVICE
270 see jt_carry credits
272 poke 10fdb0 2 0200
273 do SPEND
280 see jt_borrow credits
285 quit
"""
CD = COMMON + """
b5 sector 10f688            # 起動の読み込みと LOADFILE（どちらも、ローディング画面を出したまま FIX のファイルを読む）で、1 セクターの処理の長さを測る
100 accept 1
105 START2
115 see n_start
115 see bits_ok start_bits
115 see d0_ok start_d0
115 see a5_ok start_a5
115 see mode_play mode
120 do RETURN
180 see req_log
180 see req_count req_n
180 see players_after players
190 do CARD
400 do UPLOAD
450 do LOAD
2400 slots
2411 cdda 0111              # 11 曲目（15 秒）を 1 回だけ。CD 版 v1.4 で停止が約 6 秒遅れた位置（1 フレームずつずらした 10 通りのうち、7 通りで遅れた）
2413 see ready_seek au_ready
2701 see ready_play au_ready
3900 see tick_a cd_tick
3960 see tick_b cd_tick
4001 cdda 0011              # 11 曲目のくり返し
5251 cdda 0200              # 一時停止
5601 cdda 0300              # 再開
5671 cdda 0411              # 鳴り始めるまでゲームの垂直帰線を止める再生。鳴り始める前に BIOS へ戻る。録音の判定は、ここまで
5672 peek hold_on 10fb24 4
5672 do RETURN
5673 peek hold_off 10fb24 4
5760 see hold_a frames
5800 see hold_b frames
5811 cdda 0200
5831 cdda 0411              # 同じ事を、ゲームを始めからやり直す呼び出し（$C00582）でも調べる
5832 peek again_on 10fb24 4
5832 do RESTART
5930 see again_a frames
5970 see again_b frames
5970 see req_end req_n
5981 ucdda 0200             # ユーザーモードで呼ぶ：止まっている時の一時停止、再生、鳴っている時の一時停止
6001 ucdda 0111
6200 ucdda 0200
6380 see user_n
6391 cdda 0111              # 曲を鳴らしながら、1 つもファイルの無い一覧で LOADFILE と LOADFILEX を呼ぶ
6600 do EMPTY
6602 peek empty_state 10fb2f 1
6802 cdda 0111              # 鳴り始めるまでは、ドライブと通信している。命令を処理している間の目印（AU_LOCK）を立てて、その通信が休むかを調べる
6803 poke 10fb67 1 1
6804 peek lock_a 10fb20 2   # 正しい返事を受け取った回数
6804 peek lock_t 10fb22 2   # 通信の割り込みの回数
6824 peek lock_b 10fb20 2
6824 peek lock_u 10fb22 2
6824 poke 10fb67 1 0
6860 peek lock_c 10fb20 2
6862 see lock_ready au_ready
6870 poke 10fb67 1 1        # 鳴っている間も、目印を立てると、垂直帰線ごとの曲の処理が休む
6872 peek left_a 10f6e0 2   # 曲の残りのフレーム数（AU_LEFT）
6892 peek left_b 10f6e0 2
6892 poke 10fb67 1 0
6894 peek left_c 10f6e0 2
6914 peek left_d 10f6e0 2
6916 quit
"""
# CARD_ERROR（ゲーム中の、保存・読み込みの失敗の案内）の場面：(結果の名前, 案内が出てから押すボタン, 正しい値, 説明)。順番と値の形は cart_cd.s の cmd_ask と同じ。
ASKS = [
    ("full_yes", "DOWN1 A1 A1", 0x84007a00, "満杯：2 件目を選んで消すと、保存をやり直して成功する。ほかの 4 件は残る"),
    ("full_no", "A1 B1 B1", 0x84843e00, "満杯：消すかの確認で「いいえ」、一覧で「やめる」。何も消えず、失敗のまま戻る"),
    ("broken_yes", "A1", 0x83004000, "表の破損：「はい」で初期化して、保存をやり直す"),
    ("broken_no", "B1", 0x83833e00, "表の破損：「いいえ」なら、何も変えずに失敗のまま戻る"),
    ("mark_yes", "A1", 0x81004000, "マークなし：「はい」で初期化して、保存をやり直す"),
    ("mark_no", "B1", 0x81813e00, "マークなし：「いいえ」なら、何も変えずに失敗のまま戻る"),
    ("load_broken", "A1", 0x83833e00, "読み込みで表の破損：案内だけを出す"),
    ("load_mark", "A1", 0x81813e00, "読み込みでマークなし：案内だけを出す"),
    ("nothing", "", 0x84843e00, "満杯で、消せるデータが 1 件も無い：すぐに失敗のまま戻る"),
    ("load_none", "", 0x82823e00, "読み込みでデータが無い：何もせずに戻る"),
]
ASK_FROM, ASK_EVERY = 300, 400                   # 最初の場面のフレームと、場面の間隔
# 確認の画面が見える前に A を押し始めた時の場面。値は、場面の始まりから押すまでのフレーム数。場面 3（表の破損）を使う。
# 1 フレームずつずらして測ると、離されるのを待たない BIOS は、24〜26 で「はい」と受け取って初期化した（27 からは、見えた後の操作）
ASK_EARLY = (24, 25, 26)
ASK_END = ASK_FROM + ASK_EVERY * len(ASKS)
ASK_HELD = ASK_END + 300 * len(ASK_EARLY)        # 画面が出る前から B を押したまま、A を押す場面。B も離されるまでは、A を「はい」と受け取らない
# CD の読み込み中に呼ばれた時の場面。読み込み中を示す BIOS の変数（cd.s の CD_BUSY・CD_LOAD・UP_BUSY・LOADING・CD_LEFT・LD_ON）を、外から 1 にしておく
ASK_BUSY = {"read": "10f6b6 1", "load": "10fb01 1", "upload": "10fb3f 1", "game": "10fec4 1", "left": "10f688 2", "screen": "10fb3d 1"}   # 番地と大きさ
# 足した場面は、全部「表の破損」（場面 3）を使い、終わった後の結果（値の形は cmd_ask の説明）を見る。同じ記録欄を使い回すので、毎回 0 に戻してから始める
ASK_SLOT, ASK_KEPT = f"{0x101100 + 4 * next(n for n, name in SLOTS.items() if name == 'ask_broken_no'):x} 4", 0x83833e00
CD_ASK = f"""
200 cdda 0012               # 12 曲目（15 秒、880Hz）をくり返す。案内の画面を出している間も、曲が鳴り、終わりで頭に戻るかを、録音で調べる
""" + "".join(f"{at} ask {i}\n{at + 240} see asking_{name} asking\n{at + 240} lit lit_{name}\n"
              + "".join(f"{at + 250 + 30 * k} {key}\n" for k, key in enumerate(keys.split()))
              + f"{at + 345} see left_{name} asking\n"
              for i, (name, keys, *_) in enumerate(ASKS) for at in [ASK_FROM + ASK_EVERY * i]) + "".join(
              f"{at} poke {ASK_SLOT} 0\n{at} ask 3\n{at + wait} A1 {150 - wait}\n{at + 148} see early_{wait} asking\n{at + 180} see later_{wait} asking\n{at + 200} B1\n{at + 290} peek kept_{wait} {ASK_SLOT}\n"
              for i, wait in enumerate(ASK_EARLY) for at in [ASK_END + 300 * i]) + f"""
{ASK_HELD} poke {ASK_SLOT} 0
{ASK_HELD} ask 3
{ASK_HELD + 10} B1 130
{ASK_HELD + 100} A2
{ASK_HELD + 130} see early_held asking
{ASK_HELD + 200} B1
{ASK_HELD + 290} peek kept_held {ASK_SLOT}
""" + "".join(f"{at} poke {ASK_SLOT} 0\n{at} ask 3\n{at} poke {flag} 1\n{at + 130} see busy_{name} asking\n{at + 140} poke {flag} 0\n{at + 200} B1\n{at + 290} peek kept_{name} {ASK_SLOT}\n"
              for i, (name, flag) in enumerate(ASK_BUSY.items()) for at in [ASK_HELD + 300 * (i + 1)]) + f"""
{ASK_HELD + 300 * (len(ASK_BUSY) + 1)} slots
{ASK_HELD + 300 * (len(ASK_BUSY) + 1) + 2} quit
"""
# CD プレーヤーの場面。ゲーム → A+B+C+スタートでプレーヤー → スタートでゲーム、を 8 回くり返す。毎回、曲の一覧（TOC、$11E200。1 曲 4 バイト）の
# 5 曲目を、ありえない値に書き換えておき、起動し直した後に、書き換えたままか（一覧を使い回した）、正しい値か（ディスクから読み直した）を見る。
# 番地は、この BIOS だけの変数：$10FB38＝最後の曲（BCD）、$10FB6C＝TOC_DATA、$11E202＝TOC_OK、$101330＝表示窓の 8 桁
TOC5, TOC5_BAD = "11e214 4", 0x59595900
PLAYER_EVERY = 1600                              # 1 回にかけるフレーム数
PLAYER_CASES = [                                 # (結果の名前, スタートを押す直前に書き換える所, 使い回すのが正しいか, 説明)
    ("same", "", True, "同じディスクのままなら、曲の一覧を使い回す"),
    ("unread", "poke 11e202 1 0", False, "読めなかった曲がある一覧は、使い回さない"),
    ("last", "poke 10fb38 1 11;poke 11e230 4 1332500", False,   # 全体の長さの行も 1 つ前へ写し、番号の比較だけで見分ける形にする
      "最後の曲の番号が違えば、読み直す"),
    ("length", "poke 11e235 1 59", False, "全体の長さが違えば、読み直す"),
    ("noreply", "", False, "曲の位置を聞いた返事が来なかった一覧は、使い回さない"),        # この 3 つは、プレーヤーへ移る時だけ、返事（種類 5 と 3）を壊しておく
    ("onereply", "", False, "初めの曲の位置だけ返事が来なかった一覧も、使い回さない（後の曲が読めても、失敗の記録は消えない）"),
    ("nolength", "", False, "全体の長さを聞いた返事が来なかった一覧は、使い回さない"),
    ("message", "jump @reset_quick", False, "案内の画面から起動し直す時は、読み直す"),
]
CD_PLAYER = "".join(f"""
{at + 90} poke {TOC5} {TOC5_BAD:x}
{at + 90} garble 10fb0c { {"noreply": "5", "onereply": "5 70", "nolength": "3"}.get(name, "0") }
{at + 799} garble 10fb0c 0
{at + 100} A1 60
{at + 100} B1 60
{at + 100} C1 60
{at + 110} START1 40
{at + 800} peek pl_toc_{name} {TOC5}
{at + 800} peek pl_ok_{name} 11e202 1
{at + 800} peek pl_out_{name} 101330 4
{at + 800} peek pl_time_{name} 101334 4
{at + 805} poke {TOC5} {TOC5_BAD:x}
""" + "".join(f"{at + 806} {c}\n" for c in change.split(";") if c) + ("" if change[:4] == "jump" else f"{at + 810} START1 8\n") + f"""{at + 1590} peek re_ready_{name} 101004 2
{at + 1590} peek re_toc_{name} {TOC5}
""" for i, (name, change, *_) in enumerate(PLAYER_CASES) for at in [PLAYER_EVERY * i]) + "".join(f"{PLAYER_EVERY * len(PLAYER_CASES) + at} {line}\n" for at, line in (
    (100, "A1 60"), (100, "B1 60"), (100, "C1 60"), (110, "START1 40"),      # 最後に、返事が来ないままプレーヤーへ移る
    (130, "silent 10fb20 10fb22 1"), (800, "peek silent_out 101330 4"), (801, "silent 10fb20 10fb22 0"),
    (805, "stall 10f688 10fb22 10f6c8 stalled"), (810, "START1 8"), (1590, "peek stall_ready 101004 2"), (1600, "quit")))
AGAIN = """
5 see req_log
5 see req_count req_n
10 do CARD                  # この場面は、カードを入れない
60 slots
62 quit
"""
HOWTO_PLAY = """
5 do HOWTO                  # 遊び方の説明（手順は cart.s の ht_script）
13 see ht_up1 ht_up         # 上下の矢印だけが点灯
13 see ht_right1 ht_right
13 see ht_down1 ht_down
13 see ht_b1 ht_b
24 see ht_up2 ht_up         # B ボタンだけが点灯
24 see ht_a2 ht_a
24 see ht_b2 ht_b
34 see ht_up3 ht_up         # くり返しの 2 回目
70 see ht_b3 ht_b           # くり返しの後
200 see ht_early ht_done    # まだ待っている
201 START1                  # A〜D 以外では終わらない
215 see ht_start ht_done
220 A2
235 see ht_done
235 see ht_state
235 see ht_text
235 see ht_fix
235 see ht_regs
240 do HOWTO                # もう 1 度。今度は 1P の D で終える
300 see ht_again0 ht_done
301 D1
316 see ht_again1 ht_done
320 do HOWTO                # コインの音。デモの途中のコインはデモ終了になり、説明の後に元の処理へ戻らないので、最後に調べる
370 see ht_quiet sound      # コインを入れる前
370 keyon
371 COIN1
385 see ht_coin sound       # 音の CPU が、コインの音の命令に答えた
400 keys ht_key1            # 1 枚で 1 回だけ鳴る
401 COIN1
430 keys ht_key2
432 quit
"""
AES = COMMON + """
100 accept 1
105 START2
115 see n_start
115 see bits_ok start_bits
115 see d0_ok start_d0
115 see a5_ok start_a5
115 see mode_play mode
120 do RETURN
180 see req_log
180 see req_count req_n
180 see players_after players
190 do CARD
400 slots
402 quit
"""
NO_CARD = """
10 do CARD
60 slots
62 quit
"""
MENU = """
b1 A1 400
b1 B1 400
b1 C1 400
b1 D1 400
b390 see req_n
b390 lit menu_lit
b392 quit
"""


# ---- テスト用のディスクの中身 ----
# 音の CPU のプログラム：受け取った命令を、そのまま返事にする。
# 0：DI、LD SP,$FFFD、OUT (8),A（割り込みを許可）、JR 自分  $66：PUSH AF、IN A,(0)、OUT ($C),A、POP AF、RETN
SOUND = bytes.fromhex("f331fdffd30818fe").ljust(0x66, b"\0") + bytes.fromhex("f5db00d30cf1ed45")


def pattern(size, seed):
    """ファイルの中身に使う、決まった並びのデータ。seed が違えば中身も違う。"""
    return bytes((i * 7 + (i >> 8) * 13 + seed) & 0xff for i in range(size))


DISC = {"MORE.PRG": pattern(3000, 1), "TEST.FIX": pattern(1024, 2), "TEST.SPR": pattern(4096, 3), "TEST.PCM": pattern(1024, 4),
        "TEST.Z80": SOUND.ljust(0x4000, b"\0") + pattern(512, 5), "DATA_A.PRG": pattern(5000, 6), "DATA_B.FIX": pattern(1024, 7)}
IPL = "TEST.PRG,0,0\r\nMORE.PRG,0,30000\r\nTEST.FIX,0,800\r\nTEST.SPR,0,A000\r\nTEST.Z80,0,0\r\nTEST.PCM,0,F000\r\n\x1a"
# 2 曲目から後の音：（高さ Hz, 秒数）。11 曲目は、頭に戻ったかが分かるように途中で高さを変える。
# トラックの番号は 10 進の 2 桁で渡されるので、10 より大きい番号で調べる。2〜10 曲目は、番号をそろえるための短い曲（別の高さ）
TONES = [((1320, 4),)] * 9 + [((440, 4), (660, 11)), ((880, 15),)]


# ---- 正しい値 ----
def mess(*writes):
    """MESS_OUT が書くはずの字（番地, 値）から、cart.s の fix_sum と同じ計算で、面全体をまとめた数を求める。"""
    face = [0x20 if a < 0x7020 or a >= 0x74e0 else 0xff for a in range(0x7000, 0x7500)]   # FIX_CLEAR の後の面
    for at, value in writes:
        face[at - 0x7000] = value
    total = 0
    for v in face:
        total = total * 33 + v & 0xffffffff
    return total


def row(at, codes, step=0x20):
    """at から step おきに並ぶ字を、mess に渡す形にする。"""
    return [(at + i * step, c) for i, c in enumerate(codes)]


def text(at, letters, high):
    """上位のバイトが high の、普通の字の並び。"""
    return row(at, [high << 8 | ord(c) for c in letters])


FIRST = text(0x7043, "ABC", 0x11) + text(0x7044, "DE", 0x11) + text(0x7046, "IN", 0x11)      # cart.s の mess_1
MESSAGES = {                                     # 値は cart.s の mess_1〜mess_7 から、公開資料の命令の説明どおりに書いた物
    "m_bytes": mess(*FIRST),
    "m_formats": mess(*text(0x7048, "ABC", 0x22), *row(0x704a, [0x7701, 0x77ff, 0x7703]), *row(0x704c, [0x7701, 0x77ff])),
    "m_repeat": mess(*row(0x7084, [0x3341] * 5, 1), *row(0x70a4, [0x33fe, 0x33ff, 0x3300, 0x3301], 1)),
    "m_call": mess(*text(0x7052, "ABC", 0x44), *text(0x7053, "SUB", 0x44), *text(0x7055, "ABC", 0x44)),
    "m_tall": mess(*text(0x7054, "AB", 0x53), *text(0x7055, "AB", 0x54), *text(0x7057, "C", 0x53), *text(0x7058, "C", 0x54)),
    "m_kana": mess(*row(0x7059, [0x5081, 0x50a5, 0x535a, 0x5381]), *row(0x705a, [0x50c1, 0x50e5, 0x545a, 0x5481])),
    "m_queue": mess(*text(0x7060, "QUEUE", 0x66), *FIRST),
}


def byte_sum(data):
    """cart.s の byte_sum と同じ計算。"""
    total = 0
    for v in data:
        total = total * 33 + v & 0xffffffff
    return total


CARD_DATA = b"TITLE OF SAVE DATA  " + bytes(i * 7 & 0xff for i in range(130))    # cart.s の cmd_card が保存するデータ
CARD_NEW = CARD_DATA[:40] + bytes([CARD_DATA[40] + 1]) + CARD_DATA[41:64]            # 上書きするデータ


def clock(result):
    """時計の値（年月日曜時分秒の BCD）が、このパソコンの時計と 10 分以内で合うか。曜日は 0＝日曜。"""
    raw = result.to_bytes(8, "big")[:7]
    if any(b >> 4 > 9 or b & 15 > 9 for b in raw):
        return False
    y, m, d, week, h, mi, sec = (int(f"{b:x}") for b in raw)
    try:
        when = datetime.datetime(2000 + y, m, d, h, mi, sec)
    except ValueError:
        return False
    return abs((datetime.datetime.now() - when).total_seconds()) < 600 and week == when.isoweekday() % 7


# 正しい値の表：{結果の名前: (正しい値か、正しいかを返す関数, 何を調べているか)}
EVERY = {                                        # 3 機種に共通
    "p1": (0x10, "1P の A ボタン"), "p1_copy": (0x10, "入力の写し（$10FEEA）"), "p2": (0x10, "2P の A ボタン"), "p1_off": (0, "離したボタン"),
    "p1_last": (0x10, "1 つ前のフレームのボタン"), "n_press": (1, "「押した瞬間」は 1 フレームだけ"),
    "rep0": (0x04020001, "自動連射：押した瞬間・17・26 フレーム後"), "rep1": (0x40201008, "自動連射：35・44・53・62 フレーム後"),
    "init_mode": (0x80, "要求 0 の時の MODE と SYSTEM_MODE"), "demo_mode": (0x10080, "要求 2 の時の MODE と SYSTEM_MODE"),
    "init_a4": (0xc10000, "要求 0 で渡す A4"), "entry_a4": (0xc10000, "要求 2 で渡す A4"), "init_regs": (0, "要求 0 で渡す D0〜D7 が 0"), "demo_regs": (0, "要求 2 で渡す D0〜D7 が 0"), "sound": (3, "音源の初期化の命令 3"),
    "dip0": (0x01300245, "設定の表：時間 2 つ"), "dip1": (0x03640102, "設定の表：回数 2 つと項目 1・2"),
    "dip2": (0x03000102, "設定の表：項目 3〜6"), "dip3": (0, "設定の表：使わない項目"),
    "players": (0, "デモの前に PLAYER_MODE を消す"), "saved": (0x05060708, "保存領域のデータが残る"),
    "fc_20": (0x40, "FIX_CLEAR：両端の列は $20"), "fc_ff": (0x4c0, "FIX_CLEAR：ほかは $FF"), "fc_edge": (0x20, "FIX_CLEAR：右端の列"),
    "sc_zoom": (0x200, "LSP_1st：縮小の値"), "sc_y": (0x200, "LSP_1st：縦の位置"),
    **{name: (value, "MESS_OUT：" + why) for (name, value), why in zip(MESSAGES.items(), (
        "バイトの字・改行・すぐ後ろの字", "ほかの 3 つの形式", "くり返しと増える字", "サブリスト", "縦 16 ドットの字", "かな", "行列に直接書いた列"))},
    "m_busy": (mess(), "MESS_OUT：書いている途中の行列は読まない"), "m_kept": (0x10ff04, "MESS_OUT：その時は行列を残す"),
    "m_end": (0x10ff00, "MESS_OUT：済んだら行列を空にする"), "m_regs": (0, "MESS_OUT：レジスターを戻す"),
    "sine": (0x0648b505, "正弦の表"), "sine_top": (0x00010001, "正弦の表の頂点"),
    "angle": (0xc8a84720, "角度の表"), "distance": (0x2ebaed04, "距離の表"),     # この 2 つは、本物の BIOS の表から同じ計算で求めた値
    "random": (0xffff, "乱数の表：16 個おきに、どこから読んでも、下 4 ビットの 16 種類が全部出る"),
    "bits_ok": (None, "開始ボタンの人のビット"), "mode_play": (2, "ゲームが始まる"), "players_after": (0, "ゲームが終わったら PLAYER_MODE を消す"),
    "card_format": (0, "カード：初期化"), "card_save": (0, "カード：保存"), "card_load": (0, "カード：読む"),
    "card_data": (byte_sum(CARD_DATA), "カード：読んだ中身"), "card_new": (byte_sum(CARD_NEW), "カード：上書きした後の中身"),
    "card_fat1": (byte_sum(CARD_NEW), "カード：つながりの表の中身が壊れても、控えから直して読める"),
    "card_fat2": (byte_sum(CARD_NEW), "カード：控えの中身が壊れても、表から直す"), "card_ans": (0, "カード：成功するはずの処理が、全部成功する"), "card_other2": (0, "カード：削除しても、別のゲームのデータは残る"), "card_over": (0, "カード：同じ番号へ上書き"),
    "card_search": (1 << 3 | 1 << 5, "カード：検索（番号 3 と 5。別のゲームの物は出ない）"), "card_title": (byte_sum(CARD_DATA[:20]), "カード：題名"), "card_search2": (1 << 3, "カード：別のゲームの番号で検索"),
    "card_fix1": (byte_sum(CARD_NEW), "カード：控えの表が壊れていても読める"), "card_fix2": (byte_sum(CARD_NEW), "カード：表が壊れていても、控えから直して読める"),
    "card_broken": (0x83, "カード：両方が壊れた時"), "card_mark": (0x81, "カード：初期化済みの目印が無い時"), "card_next": (3, "カード：題名の次の番号へ進む"),
    "card_name": (byte_sum(CARD_DATA[:16]), "カード：名前"), "card_full": (0x84, "カード：1 バイト多くて入らない時"),
    "card_save2": (0, "カード：保存（同じゲームの別の番号）"), "card_save3": (0, "カード：保存（別のゲームの同じ番号）"),
    "card_other": (0, "カード：削除しても、ほかのデータは残る"), "card_max": (0, "カード：消した後の空きを、全部使えて、読み直しても同じ"),
    "card_delete": (0, "カード：削除"), "card_gone": (0x82, "カード：削除した後は読めない"), "card_regs": (0, "カード：レジスターを戻す"),
    "card_err": (0x600d, "CARD_ERROR：成功の時はすぐ戻る"),
}
CLEARED = {"pal": (0, "デモの前に色の表を消す"), "fix_mid": (0xff, "デモの前に FIX の面を消す"), "spr_y": (0, "デモの前にスプライトを消す"),
           "fc_d0": (0x20, "FIX_CLEAR：D0 に返す値"), "fc_d1": (0xffff, "FIX_CLEAR：D1 に返す値"), "fc_a0": (0x3c0002, "FIX_CLEAR：A0 に返す値"),
           "sc_d0": (0xff, "LSP_1st：D0 に返す値"), "sc_d1": (0xffff, "LSP_1st：D1 に返す値"),
           "sc_x": (0x200, "LSP_1st：横の位置"), "sc_tile": (0x20, "LSP_1st：先頭のスプライトの絵")}         # MVS と AES
CARD_NONE = {"card_format": (0x80, "カードが無い時の初期化"), "card_save": (0x80, "カードが無い時の保存"), "card_load": (0x80, "カードが無い時の読み込み")}
FAMILY = {"n_start": (1, "PLAYER_START を 1 回だけ呼ぶ"), "bits_ok": (2, "開始ボタンの人のビット"), "d0_ok": (2, "開始を知らせる時の D0"),
          "req_log": (0x00020200, "要求の順番：0、2、終わった後も 2"), "req_count": (3, "要求の回数"), "pad_kind": (1, "コントローラーの種類")}   # AES と CD
HT_OFF, HT_ON, HT_A_OFF, HT_B_OFF, HT_B_ON = 0x0346, 0x0ff2, 0x0711, 0x0661, 0x0ff3      # howto.s の色
EXPECT = {
    "jp": {name: (value, "日本版：" + why) for name, value, why in (
        ("jp_region", 0, "国の番号"), ("jp_dips", 0x01310246, "ゲームの設定は、日本の欄から読む"), ("jp_no_credit", 0, "クレジットが無い時は、開始ボタンを知らせない"),
        ("jp_coin1", 0x0100, "コイン 1 で、共通のクレジットが増える"), ("jp_start2_one", 0, "1 クレジットでは、2P のスタートで始まらない"),
        ("jp_both_one", 0, "1 クレジットでは、2 人同時のスタートで始まらない"), ("jp_coin2", 0x0200, "コイン 2 でも、同じクレジットが増える"),
        ("jp_service", 0x0300, "サービスコインで 1 だけ増える"), ("jp_check_each", 0x02000000, "CREDIT_CHECK：1P の分を除いた残りで、2P を見る"),
        ("jp_check_double", 0, "CREDIT_CHECK：開始画面の 2P は、2 人分で見る（足りない）"), ("jp_check_two", 0x00010000, "CREDIT_CHECK：開始画面の 2P は、2 人分で見る（足りる）"),
        ("jp_check_zero", 0, "CREDIT_CHECK：1P が足りなければ、2P も 0"), ("jp_down_two", 0x0100, "CREDIT_DOWN：2 人の分を、同じクレジットから引く"),
        ("jp_down_floor", 0, "CREDIT_DOWN：足りなければ 0 になる"), ("jp_refused_n", 1, "2 クレジットあれば、2P のスタートを知らせる"),
        ("jp_refused_bits", 3, "2P のスタートは、2 人で始める"), ("jp_refused", 0x0200, "断られた時は減らさない"), ("jp_two_bits", 3, "2 人で始める"),
        ("jp_two_credits", 0, "2 人で始めると 2 減る"), ("jp_two_players", 0x0101, "2 人ともプレイ中"), ("jp_join_none", 2, "クレジットが無ければ、途中で加われない"),
        ("jp_check_join", 0x00010000, "CREDIT_CHECK：プレイの途中は、2P を 1 人分で見る"), ("jp_join_bits", 2, "途中では、2P だけが加わる"), ("jp_join_credits", 0, "加わると 1 減る"),
        ("jp_slots", 0, "コインの枚数は、投入口ごとに数える"), ("jp_continue", 0x0100, "コンティニュー待ちでも、始める時と同じ料金"),
        ("jp_continue_bits", 1, "コンティニューした人"), ("jp_continue_used", 0, "コンティニューすると 1 減る"), ("jp_slot2", 0x0100, "コイン 2 の残りの枚数が続く"),
        ("jp_req_last", 3, "クレジットが残っていれば、開始画面へ"), ("jp_forced_bits", 1, "強制スタートは 1P だけ"), ("jp_forced", 0, "強制スタートで 1 減る"),
        ("jp_cab_rate", 0x0301, "設定画面：1 行目は、コインの枚数"), ("jp_cab_select", 1, "設定画面：2 行目は、ゲームの選択"), ("jp_cab_timer", 0x29, "設定画面：3 行目は、強制スタート"), ("jp_cab_demo", 1, "設定画面：4 行目は、デモの音"), ("jp_cab_continue", 0x0103, "設定画面：出していないコンティニューの料金は変わらない"))},
    "jp_separate": {"js_credits": (0x0202, "日本版：ディップスイッチ 2 を入れると、1P と 2P を別々に数える"), "js_bits": (2, "日本版：別々の時は、2P だけで始まる"), "js_used": (0x0201, "日本版：別々の時は、2P から引く"), "js_down": (0x0001, "日本版：別々の時も、足りなければ 0 になる"), "js_merge": (0x0300, "日本版：途中で共通に切り替えると、2 人分を合わせる")},
    "jp_sum": {"jt_credits": (0x0400, "日本版：古いゲームは、ディップスイッチ 2 を入れても、合計を共通で使う"), "jt_bits": (3, "日本版：合計の時は、2 人で始める"), "jt_used": (0x0300, "日本版：認められた 1 人分だけを引く"), "jt_carry": (0x1100, "日本版：2 つ増える時の、10 進の繰り上がり"), "jt_borrow": (0x0900, "日本版：10 進の繰り下がり")},
    "mvs_howto": {**{f"ht_{name}": (value, "遊び方の説明：" + why) for name, value, why in (
        ("up1", HT_ON, "上の矢印が点灯"), ("down1", HT_ON, "下の矢印が点灯"), ("right1", HT_OFF, "右の矢印は消えたまま"), ("b1", HT_B_OFF, "B ボタンは消えたまま"),
        ("up2", HT_OFF, "次の手順で、上の矢印が消える"), ("a2", HT_A_OFF, "A ボタンは消えたまま"), ("b2", HT_B_ON, "B ボタンが点灯"),
        ("up3", HT_ON, "くり返しの 2 回目"), ("b3", HT_B_OFF, "くり返しの後"), ("quiet", lambda n: n != 0xa5, "コインを入れる前は、コインの音の命令を出さない"), ("coin", 0xa5, "説明の間のコインで、音の CPU にコインの音を頼む"), ("key1", 1, "コイン 1 枚で、音が 1 回だけ鳴る"), ("key2", 2, "次のコインで、もう 1 回鳴る"), ("early", 0, "手順の途中では戻らない"), ("start", 0, "開始ボタンでは終わらない"),
        ("done", 1, "2P の A で終わり、ゲームの割り込みが動く"), ("state", 0x80, "戻った時の割り込み・SYSMODE・待ち行列"), ("text", 0x5678, "文を書く"),
        ("fix", 0x20, "戻る前に、文字の面を $20 で埋める"), ("regs", 0, "レジスターを戻す"), ("again0", 1, "2 度目も途中では戻らない"), ("again1", 2, "1P の D で終わる"))}},
    "mvs": {**EVERY, "blank": (0, "本物と同じ空き（$C00500〜$C01FFF・$C04300〜$C10FFF）に、何も置いていない"), **CLEARED, "card_blank": (0x81, "カード：初期化する前"), "country": (1, "国"), "pad_kind": (0, "コントローラーの種類"),
            "start_no_credit": (0, "クレジットが無い時は、開始ボタンを知らせない"),
            "start_no_credit2": (0, "開始画面でも、クレジットの無い人は知らせない"),
            "credits_coin1": (0x0100, "コイン 1 で 1P が増える"), "n_demo_end": (1, "コインで DEMO_END を呼ぶ"), "n_coin": (1, "COIN_SOUND を呼ぶ"),
            "req_log": (0x00020300, "要求の順番：0、2、コインの後は 3"), "req_count": (3, "要求の回数"), "chk_low": (0, "CREDIT_CHECK：足りない人は 0 になる"),
            "chk_ok": (0x01000000, "CREDIT_CHECK：足りる人は残る"), "credits_coin2": (0x0101, "コイン 2 で 2P が増える"),
            "credits_service": (0x0202, "サービスコインで 2 人とも増える"), "credits_down": (0x0102, "CREDIT_DOWN で 1P が減る"), "down": (0, "CREDIT_DOWN：使いたい数を 0 に戻す"),
            "n_start_refused": (1, "開始ボタンを知らせる"), "bits_refused": (2, "2P の開始ボタンのビット"),
            "credits_refused": (0x0102, "断られた時は減らさない"), "bits_ok": (1, "1P の開始ボタンのビット"), "d0_ok": (1, "開始を知らせる時の D0"), "a5_ok": (0x10f300, "開始を知らせる時の A5"),
            "credits_start": (0x0002, "始まったら 1P が減る"), "n_start_playing": (2, "プレイ中の人の開始ボタンは知らせない"),
            "req_after": (4, "終わった後に、もう 1 回要求が来る"), "req_last": (3, "クレジットが残っていれば、要求 3"),
            "credits_wait": (0x0102, "強制スタート：断られている間は減らない"), "mode_forced": (2, "残り時間が 0 で強制スタート"), "bits_forced": (1, "強制スタートする人（両方にクレジットがあれば 1P）"),
            "credits_forced": (0x0002, "強制スタートで減る"), "credits_bcd": (0x1012, "クレジットの 10 進の繰り上がり"),
            "clock": (clock, "時計"), "still": (0, "テストボタンで、ゲームが止まる"),
            "settings_lit": (lambda n: n > 0x100, "設定画面に字が出る")},
    "mvs_again": {"req_count": (1, "2 回目の起動の、要求の回数"), "req_log": (0x02000000, "2 回目の起動は、要求 0 が来ない"), "saved": (0x05060708, "2 回目の起動で保存領域が戻る"), **CARD_NONE},
    "aes_nocard": CARD_NONE,
    "aes": {**EVERY, "blank": (0, "本物と同じ空き（$C00500〜$C01FFF・$C04300〜$C10FFF）に、何も置いていない"), **CLEARED, **FAMILY, "a5_ok": (0x10f300, "開始を知らせる時の A5"), "card_blank": (0x81, "カード：初期化する前"), "country": (2, "国")},
    "aes_menu": {"req_n": (0, "A・B・C・D を押しながらの起動では、ゲームへ進まない"), "menu_lit": (lambda n: n > 0x60, "カードの管理画面に字が出る")},
    "cd": {**EVERY, **FAMILY, "a5_ok": (0x108000, "開始を知らせる時の A5"), "card_blank": (0, "バックアップ RAM：起動の時に初期化されている"), "country": (1, "国"),
           "ipl_prg": (byte_sum(DISC["MORE.PRG"]), "起動の読み込み：プログラム"), "ipl_fix": (byte_sum(DISC["TEST.FIX"]), "起動の読み込み：FIX"),
           "ipl_spr": (byte_sum(DISC["TEST.SPR"]), "起動の読み込み：スプライト"), "ipl_pcm": (byte_sum(DISC["TEST.PCM"]), "起動の読み込み：PCM"),
           "ipl_z80": (byte_sum(DISC["TEST.Z80"][0x4000:]), "起動の読み込み：Z80"),
           "load_a": (byte_sum(DISC["DATA_A.PRG"]), "LOADFILEX：プログラム（無いファイルは飛ばす）"),
           "load_b": (byte_sum(DISC["DATA_B.FIX"]), "LOADFILE：FIX"), "load_regs": (0, "LOADFILEX：レジスターを戻す"),
           "load_mode": (0x00800001, "LOADFILEX：割り込みの受け持ちを、ゲームへ戻す"),
           "up_pal": (byte_sum(DISC["MORE.PRG"][:64]), "UPLOAD：色の表"), "up_fix": (byte_sum(DISC["MORE.PRG"][:512]), "UPLOAD：FIX"),
           "up_spr0": (byte_sum(DISC["MORE.PRG"][:512]), "UPLOAD：スプライト（バンクの境目の前）"),
           "up_pcm0": (byte_sum(DISC["MORE.PRG"][:256]), "UPLOAD：PCM（バンクの境目の前）"),
           "up_spr": (byte_sum(DISC["MORE.PRG"][512:1024]), "UPLOAD：スプライト（バンクの境目の後ろ）"),
           "up_pcm": (byte_sum(DISC["MORE.PRG"][256:512]), "UPLOAD：PCM（バンクの境目の後ろ）"),
           "up_pat": (byte_sum(bytes([0x88, 0, 0x97, 0, 0, 0xa0, 0, 0xbf, 0])), "UPLOAD：PCM の番地の表の書き換え"),
           "up_regs": (0, "UPLOAD：レジスターを戻す"), "up_dest": (0x240, "UPLOAD：次の番地まで進む"),
           "ready_seek": (0, "CD-DA：頭出しの間の印"), "ready_play": (1, "CD-DA：鳴り始めた印"),
           "tones": (0x46046464606, "CD-DA：録音した音の並び（4＝曲の前半、6＝後半、0＝無音）。1 回だけの再生、くり返し、一時停止、再開"),
           "cd_quiet": (0, "CD-DA：止まった後は、CD の割り込みも止まる（番地 $10FB22 は、この BIOS だけの変数）"),
           "lock_run": (0, "CD-DA：命令を処理している間は、割り込みがドライブと通信しない（命令を書いている途中の値を送らないため）"),
           "lock_irq": (lambda n: 15 < n < 35, "CD-DA：その間も、通信の割り込みは来ている（20 フレームで約 25 回）"),
           "lock_end": (lambda n: n > 0, "CD-DA：処理が済めば、また通信する"), "lock_ready": (1, "CD-DA：その後、曲が鳴り始める"),
           "left_held": (0, "CD-DA：命令を処理している間は、垂直帰線の側で、曲の残りを数えない（途中の値で曲を止めないため）"),
           "left_run": (20, "CD-DA：処理が済めば、曲の残りを毎フレーム 1 ずつ減らす"),
           "hold_on": (lambda n: n > 0, "CD-DA：鳴り始めるまで待つ再生で、ゲームの垂直帰線のベクターを預かる（番地 $10FB24 は、この BIOS だけの変数）"),
           "hold_off": (0, "CD-DA：預かっている間に BIOS へ戻ったら、先にベクターを返す。返さないと、NeoCD で次の題名の画面が止まる"),
           "hold_run": (40, "CD-DA：その後の題名の画面で、ゲームの垂直帰線が毎フレーム来る"),
           "again_on": (lambda n: n > 0, "CD-DA：始めからやり直す前に、垂直帰線のベクターを預かっている"),
           "req_end": (6, "要求の回数：BIOS へ戻った時に 1 回、始めからやり直した時に 2 回（0 と 2）増える"),
           "again_run": (40, "CD-DA：預かっている間にゲームを始めからやり直しても、ゲームの垂直帰線が毎フレーム来る"),
           "user_n": (3, "CD-DA：ユーザーモードから呼んでも、例外にならずに戻る（Viewpoint が、この形で一時停止を呼ぶ）"),
           "empty_state": (2, "LOADFILE：ファイルの無い一覧では、曲の状態を変えない（番地 $10FB2F は、この BIOS だけの変数）"),
           "empty_tones": (6, "LOADFILE：ファイルの無い一覧で呼んでも、鳴っている曲が、止まらずに後半（再生から 4 秒より後）へ進む（Galaxy Fight が、対戦中にこの形で呼ぶ）"),
           "user_tones": (0x40, "CD-DA：ユーザーモードから呼んだ再生と一時停止で、音が鳴って止まる"),
           "sector_max": (lambda n: 0 < n < 30000, "CD：1 セクターの処理の最大の長さ（12MHz のサイクル数。CPU で 1 バイトずつ写していた版は 55101、今は約 2500）。FBNeo は 3 倍速で、1 セクターが約 53300 サイクルしかない。"
                          "超えると、読み直しで 2 秒止まるか、次のセクターの中身が混ざる"),
           "stop_once": (lambda n: 2850 < n < 2900, "CD-DA：1 回だけの再生が止まる所（曲の終わりより前に止めるのは、本物と同じ。本物は 2869〜2883）")},
    "cd_player": {"silent_out": (0x01020A0A, "CD との通信：時間切れの回数を通り過ぎても、待つのをやめて先へ進む（直す前は、約 14 分待った）"),
                  "stalled": (1, "CD の読み込みを、途中で止めた"), "stall_ready": (1, "CD の読み込み：時間切れの回数を通り過ぎても、読み直して、ゲームが始まる"),
                  **{f"pl_toc_{name}": (0x00272500, "CD プレーヤーへ移る時は、いつも一覧を全部読み直す") for name, *_ in PLAYER_CASES},
                  **{f"pl_ok_{name}": (name not in ("noreply", "onereply", "nolength"), "CD プレーヤー：一覧を全部読めたかの記録") for name, *_ in PLAYER_CASES},
                  **{f"pl_out_{name}": (0x01020A0A, "CD プレーヤー：曲の数と横線") for name, *_ in PLAYER_CASES},
                  **{f"pl_time_{name}": (0x00010303, "CD プレーヤー：全体の長さ。1 分 33 秒（MAME は、本物の BIOS でも、ほかのエミュレーターより 2 秒短く出る）") for name, *_ in PLAYER_CASES},
                  **{f"re_ready_{name}": (1, "CD プレーヤーからゲームへ戻る：" + why) for name, _, _, why in PLAYER_CASES},
                  **{f"re_toc_{name}": (TOC5_BAD if same else 0x00272500, "CD プレーヤーからゲームへ戻る：" + why) for name, _, same, why in PLAYER_CASES}},
    "cd_card": {**{f"ask_{name}": (value, "CARD_ERROR：" + why) for name, _, value, why in ASKS},
                **{f"asking_{name}": (1 if keys else 0, "CARD_ERROR：" + ("ボタンを押すまで待つ" if keys else "ボタンを待たずに戻る")) for name, keys, *_ in ASKS},
                **{f"left_{name}": (0, "CARD_ERROR：ボタンを押すと戻る") for name, keys, *_ in ASKS if keys},
                **{f"lit_{name}": (lambda n: 30 < n < 600, "CARD_ERROR：黒い画面に字が出る") for name, keys, *_ in ASKS if keys},
                **{f"early_{wait}": (1, f"CARD_ERROR：画面が見える前（{wait} フレーム目）に押した A を、「はい」と受け取らない") for wait in ASK_EARLY},
                **{f"busy_{name}": (0, "CARD_ERROR：CD の読み込み中は、画面を出さずに戻る") for name in ASK_BUSY},
                "early_held": (1, "CARD_ERROR：画面が出る前から 1P が B を押したままの時は、2P の A を「はい」と受け取らない"),
                **{f"later_{wait}": (1, "CARD_ERROR：先に押していた A を離しても、「はい」と受け取らない") for wait in ASK_EARLY},
                **{f"kept_{name}": (ASK_KEPT, "CARD_ERROR：初期化せずに、失敗のまま戻る。データも残る") for name in [*ASK_EARLY, "held", *ASK_BUSY]},
                "ask_tones": (8, "CARD_ERROR：案内を出している間も、CD の曲が鳴り続ける")},
}


# まだ直していない不具合：{(場面, 名前): (その不具合で出る値の範囲, 説明)}。範囲の外の値は、ふつうの不合格になる。不合格に数えず、毎回表示する。直したら、ここから消す。
KNOWN = {}
# 本物の BIOS の値が、自作と違う物：{場面: {名前: 本物の値}}。どれも、動きの違いを知ったうえで残している。--real の時だけ使う。
#   D0〜D7 の値・表示命令とカードの後のレジスター … 自作は、ゲームが前の値に影響されないように、0 にするか元へ戻す
#   random … 自作は、16 個おきに読んでも 16 種類が必ず出る表にした。本物は、ばらばらに並べただけの表で、出ない値がある
#   blank … 本物の AES のアジア版（neo-epo.bin）は、空きの中に 1 ビットだけ 0 がある（$C0A981）。日本版には無い
#   init_a4・entry_a4 … 自作は、ゲームが決めずに使っても害が出ないように、ROM の中の番地にそろえた。本物の CD の init_a4 は、前の処理の残りで、ディスクによって変わる
#   n_start_playing とその後の 5 つ … 本物は、クレジットがあれば、プレイ中の人の開始ボタンもゲームへ知らせる（認められれば 1 減る）
#   down … 本物は、使いたい数を残す
#   hold_on・hold_off・again_on・sector_max・empty_state … この BIOS だけの変数を使うので、本物では調べない
#   tones … 本物は、くり返しの 2 回目で頭に戻るのが遅い時がある（始める位置で変わる）
#   ask_… … 本物の CARD_ERROR はレジスターを戻さない。ask_full_no は、本物には消す前の確認が無く、A を押すとすぐに消える。lit_… … 本物は、ゲームの FIX の絵（テストの模様）をそのまま字に使う
#   ht_… … 本物は、矢印とボタンの色を別の番号と値で持ち、レジスターを戻さない。コインの音の命令への返事も違う
#   card_blank … 本物の CD は、ゲームが頼むまで初期化しない。up_spr … 本物は、バンクの境目の後ろに、元のデータの先頭をもう 1 度書く
#   fix_mid … 本物は $20 で消す。sc_d0・fc_* … CD の自作は、呼ぶ前の値を残す。CD の本物は、FIX_CLEAR の後に 2 マスだけ別の値が残る
REAL = {
    "mvs_howto": {**{f"ht_{name}": lambda n: True for name in ("up1", "right1", "down1", "b1", "up2", "a2", "b2", "up3", "b3", "quiet", "coin", "key1", "key2")}, "ht_regs": lambda n: True},
    "mvs": {"random": 0, "init_a4": 0xd08000, "entry_a4": 0xd08000, "init_regs": 0xffff, "demo_regs": 0xffff, "fix_mid": 0x20, "m_regs": 13, "req_after": 5,
            "down": 0x0100, "n_start_playing": 3, "bits_forced": 2, "credits_forced": 1, "credits_bcd": 0x1011, "credits_wait": 0x0002},
    "aes": {"random": 0, "blank": 1, "init_a4": 0xc16aa4, "entry_a4": 0xc16aa4, "init_regs": 0xffffff, "demo_regs": 0xffff, "fix_mid": 0x20, "m_regs": 13},
    "cd": {"random": 0, "init_a4": lambda n: True, "entry_a4": 0xc0930c, "init_regs": 0xe1ffff, "demo_regs": 0xffff, "m_regs": 13, "fc_20": 0x3e, "card_blank": 0x81, "up_spr": byte_sum(DISC["MORE.PRG"][:512]),
           "tones": 0x46046f4606, "hold_on": lambda n: True, "again_on": lambda n: True, "hold_off": lambda n: True, "sector_max": lambda n: True, "empty_state": lambda n: True},
    "cd_card": {**{f"ask_{name}": value | 1 for name, _, value, _ in ASKS}, **{f"kept_{name}": ASK_KEPT | 1 for name in (*ASK_EARLY, *ASK_BUSY)},
                "early_held": 0, "kept_held": 0x83004001,      # 本物は、1P が B を押したままでも、2P の A を「はい」と受け取って初期化する
                "ask_full_no": 0x84007c01, **{f"lit_{name}": lambda n: n > 0 for name, *_ in ASKS}},
}
# 自作の BIOS だけの変数を、外から書き換えて調べる項目。本物では調べない
OWN_ONLY = {f"busy_{name}" for name in ASK_BUSY} | {"jp_cab_rate", "jp_cab_select", "jp_cab_timer", "jp_cab_demo", "jp_cab_continue", "js_merge", "lock_run", "lock_irq", "lock_end", "lock_ready", "left_held", "left_run"}
SKIP_REAL = OWN_ONLY | {"card_regs"} | {"m_bytes", "m_formats", "m_repeat", "m_call", "m_tall", "m_kana", "m_queue", "m_busy"}   # CD の本物では、上の 2 マスの分だけ合計が変わる


# ---- 組み立てと実行 ----
def linux(*args, cwd):
    """組み立ての道具（m68k-linux-gnu-as など）を動かす。Windows では WSL の中で動かす。失敗したら、出力を付けて止まる。"""
    first = SETTINGS.get("linux_shell", ["wsl", "-d", "Ubuntu", "--"] if os.name == "nt" else [])
    done = subprocess.run([*first, *args], cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if done.returncode:
        raise RuntimeError(f"{' '.join(args)} が失敗しました：{done.stdout}{done.stderr}")


def swap(data):
    """2 バイトごとに入れ替える。エミュレーターが読む本体の ROM の形。"""
    out = bytearray(data)
    out[0::2], out[1::2] = data[1::2], data[0::2]
    return bytes(out)


def assemble(folder, *options):
    """cart.s を組み立てて、プログラムの中身を返す。"""
    folder.mkdir(parents=True, exist_ok=True)
    for name in ("cart.s", "cart_cd.s"):
        shutil.copy(HERE / name, folder)
    linux("m68k-linux-gnu-as", "-m68000", *options, "-o", "cart.o", "cart.s", cwd=folder)
    linux("m68k-linux-gnu-ld", "-Ttext=0", "-o", "cart.elf", "cart.o", cwd=folder)
    linux("m68k-linux-gnu-objcopy", "-O", "binary", "-j", ".text", "cart.elf", "cart.bin", cwd=folder)
    return bytearray((folder / "cart.bin").read_bytes())


def build_disc(security=b"", extra=None):
    """テスト用のディスク（1 曲目＝データ、2 曲目から後＝音）を作る。ISO 9660 の、BIOS が読む部分だけを書く。
    security と extra は、本物の BIOS で動かす時だけ使う、正規のディスクの確認用の配列とファイル。"""
    folder = TMP / ("disc_real" if security else "disc")
    program = assemble(folder, "--defsym", "CD_DISC=1", *(("--defsym", "REAL_BIOS=1") if security else ()))
    at = int.from_bytes(program[0x182:0x186], "big")
    program[at:at + len(security)] = security
    files = {"TEST.PRG": bytes(program), "IPL.TXT": IPL.encode(), **DISC, **(extra or {})}
    both = lambda v: struct.pack("<I", v) + struct.pack(">I", v)          # 小さい桁が先の形と、大きい桁が先の形を並べる決まり
    def record(name, at, size, flags=0):
        body = both(at) + both(size) + bytes(7) + bytes([flags, 0, 0]) + struct.pack("<H", 1) + struct.pack(">H", 1) + bytes([len(name)]) + name
        body += b"\0" * (len(body) % 2)
        return bytes([len(body) + 2, 0]) + body
    names = sorted(files)
    at, places = 30, {}
    for n in names:
        places[n] = at
        at += (len(files[n]) + 2047) // 2048
    root = record(b"\0", 20, 2048, 2) + record(b"\1", 20, 2048, 2) + b"".join(record(n.encode() + b";1", places[n], len(files[n])) for n in names)
    volume = bytearray(2048)
    volume[0:7] = b"\1CD001\1"
    volume[8:72] = b"NEOGEO SELFTEST".ljust(64)
    volume[80:88], volume[120:124], volume[124:128], volume[128:132] = both(at), b"\1\0\0\1", b"\1\0\0\1", b"\0\x08\x08\0"
    volume[156:190] = record(b"\0", 20, 2048, 2)
    image = bytearray(2048 * 400)                # 1 曲目は 4 秒以上（300 セクター）にする決まり
    image[16 * 2048:17 * 2048] = volume
    image[17 * 2048:17 * 2048 + 7] = b"\xffCD001\1"
    image[20 * 2048:20 * 2048 + len(root)] = root
    for n in names:
        image[places[n] * 2048:places[n] * 2048 + len(files[n])] = files[n]
    (folder / "track1.iso").write_bytes(image)
    cue = 'FILE "track1.iso" BINARY\n  TRACK 01 MODE1/2048\n    INDEX 01 00:00:00\n'
    for i, tones in enumerate(TONES, 2):
        data = bytearray()
        for hertz, seconds in tones:
            wave = [int(8000 * math.sin(2 * math.pi * hertz * k / 44100)) for k in range(44100)]      # 1 秒分。どの高さも 1 秒で区切りが合う
            data += struct.pack(f"<{88200}h", *(v for v in wave for _ in (0, 1))) * seconds
        (folder / f"track{i}.bin").write_bytes(data)
        cue += f'FILE "track{i}.bin" BINARY\n  TRACK {i:02} AUDIO\n    PREGAP 00:02:00\n    INDEX 01 00:00:00\n'
    (folder / "test.cue").write_text(cue)
    return folder


def build_cart(security=b""):
    """テスト用のカートリッジを組み立てて、MAME のソフトの一覧（selftest 1 本だけ）と一緒に置く。
    security は、本物の BIOS で動かす時だけ使う、正規のカートリッジの確認用の配列。"""
    folder = TMP / ("cart_real" if security else "cart")
    roms = folder / "selftest"
    roms.mkdir(parents=True, exist_ok=True)
    program = assemble(folder)
    at = int.from_bytes(program[0x182:0x186], "big")
    program[at:at + len(security)] = security
    # FIX の絵：空白に使われる字だけを空にして、ほかは番号の模様にする（字が出たかを、画面の点の数で調べるため）
    fixed = b"".join(bytes(32) if n & 0xff in (0x20, 0xff) or n == 0 else bytes([n & 0xff | 0x11]) * 32 for n in range(4096))
    files = {"p1": ("maincpu", swap(program)), "s1": ("fixed", fixed), "m1": ("audiocpu", SOUND.ljust(0x20000, b"\0")),
             "v1": ("ymsnd", bytes(0x10000)), "c1": ("sprites", bytes(0x10000)), "c2": ("sprites", bytes(0x10000))}
    parts = {}
    for name, (area, data) in files.items():
        (roms / name).write_bytes(data)
        how = {"p1": 'loadflag="load16_word_swap" ', "c1": 'loadflag="load16_byte" ', "c2": 'loadflag="load16_byte" '}.get(name, "")
        parts.setdefault(area, []).append(f'<rom {how}name="{name}" offset="{1 if name == "c2" else 0}" size="{len(data)}" '
                                          f'crc="{zlib.crc32(data):08x}" sha1="{sha1(data).hexdigest()}"/>')
    sizes = {"maincpu": 0x100000, "fixed": 0x20000, "audiocpu": 0x20000, "ymsnd": 0x10000, "sprites": 0x20000}
    wide = {"maincpu": 'width="16" endianness="big" '}
    body = "".join(f'<dataarea name="{a}" {wide.get(a, "")}size="{sizes[a]}">{"".join(r)}</dataarea>'
                   for a, r in parts.items())
    (folder / "hash").mkdir(exist_ok=True)
    (folder / "hash" / "neogeo.xml").write_text(
        '<?xml version="1.0"?>\n<!DOCTYPE softwarelist SYSTEM "softwarelist.dtd">\n<softwarelist name="neogeo" description="self test">'
        '<software name="selftest"><description>BIOS self test</description><year>2026</year><publisher>homebrew</publisher>'
        '<sharedfeat name="release" value="MVS,AES"/><sharedfeat name="compatibility" value="MVS,AES"/>'
        f'<part name="cart" interface="neo_cart"><feature name="slot" value="rom"/>{body}</part></software></softwarelist>', encoding="utf-8")
    return folder


FILES = {"jp": ("neogeo", ["vs-bios.rom", "sm1.sm1", "000-lo.lo", "sfix.sfix"]), "mvs": ("neogeo", ["sp-s2.sp1", "sm1.sm1", "000-lo.lo", "sfix.sfix"]), "aes": ("aes", ["neo-epo.bin", "000-lo.lo"]),
         "cd": ("neocdz", ["neocd.bin", "000-lo.lo"])}          # MAME が探すフォルダの名前と、BIOS のファイル
SCENES = {"jp": [("jp", JAPAN, PLAYER), ("jp_separate", JAPAN_SEPARATE, PLAYER), ("jp_sum", JAPAN_SUM, PLAYER)], "mvs": [("mvs", MVS, PLAYER), ("mvs_again", AGAIN, PLAYER), ("mvs_howto", HOWTO_PLAY, PLAYER)], "aes": [("aes", AES, HOME), ("aes_nocard", NO_CARD, HOME), ("aes_menu", MENU, HOME)], "cd": [("cd", CD, HOME), ("cd_card", CD_ASK, HOME), ("cd_player", CD_PLAYER, HOME)]}


FPS = 59.1856                                   # MAME のネオジオの、1 秒あたりのフレーム数


def tones(path, start, end):
    """録音の start 秒から end 秒までの音の高さを、順に 1 桁ずつの 16 進の数にする：4＝440Hz、6＝660Hz、8＝880Hz、0＝無音、f＝ほか。
    高さは、0.25 秒ごとに、波が 0 をまたぐ回数から求める。0.5 秒に満たない物は、切り替わり目として数えない。
    2 つ目に、最初の音が消えるまでの秒数を返す。"""
    with wave.open(str(path)) as f:
        rate, channels = f.getframerate(), f.getnchannels()
        f.setpos(min(int(start * rate), f.getnframes()))
        sound = array.array("h", f.readframes(max(0, int(end * rate) - f.tell())))[::channels]
    kinds = []
    for i in range(0, len(sound) - rate // 4, rate // 4):
        part = sound[i:i + rate // 4]
        hertz = sum((a < 0) != (b < 0) for a, b in zip(part, part[1:])) * 2       # 0.25 秒の回数 × 4 ÷ 2
        kinds.append(0 if max(map(abs, part)) < 500 else next((h // 110 for h in (440, 660, 880) if abs(hertz - h) < 20), 15))
    first = next((i for i, k in enumerate(kinds) if k), 0)
    silent = next((i for i in range(first, len(kinds)) if not any(kinds[i:i + 2])), len(kinds))     # 0.5 秒続いた無音を、止まったとみなす
    result = []
    for kind, group in itertools.groupby(kinds):
        if len(list(group)) >= 2 and result[-1:] != [kind]:
            result.append(kind)
    return int("".join(f"{k:x}" for k in result) or "0", 16), silent / 4


def run_scene(system, scene, plan, bios, cart, out, real):
    """MAME を 1 回動かし、読み取った値を {名前: 値} で返す。同じ機種の前の場面の、保存データを引き継ぐ。"""
    (out / "plan.txt").write_text(plan, encoding="utf-8")
    (out / "result.txt").unlink(missing_ok=True)
    machine, bios_name = {"jp": ("neogeo", "japan"), "mvs": ("neogeo", "us" if real else "euro"), "aes": ("aes", "asia"), "cd": ("neocdz", "")}[system]
    media = (["-cdrm", str(TMP / ("disc_real" if real else "disc") / "test.cue"), "-rompath", str(bios), "-wavwrite", f"{scene}.wav", "-samplerate", "8000"] if system == "cd" else
             ["selftest", "-bios", bios_name, "-hashpath", str(cart / "hash"), "-rompath", f"{bios};{cart}",
              *(() if scene in ("mvs_again", "aes_nocard") else ("-memc", "card.neo"))])
    cmd = [place("mame"), machine, *media,
           "-noreadconfig", "-nowriteconfig", "-noplugins", "-window", "-video", "none", "-sound", "none", "-skip_gameinfo", "-nothrottle",
           "-seconds_to_run", "280", "-autoboot_delay", "0", "-autoboot_script", str(HERE / "selftest.lua"),
           "-nvram_directory", "nvram", "-cfg_directory", "cfg", "-snapshot_directory", "snap"]
    try:
        with open(out / f"{scene}.txt", "wb") as log:
            code = subprocess.run(cmd, cwd=out, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, timeout=300).returncode
    except subprocess.TimeoutExpired:
        code = -1
    values = {}
    if (out / "result.txt").exists():
        for line in (out / "result.txt").read_text(encoding="utf-8").splitlines():
            name, value = line.split()
            name = SLOTS[int(name[4:])] if re.fullmatch(r"slot\d+", name) and int(name[4:]) in SLOTS else name
            if name in values:
                values["error_twice"] = 1       # 同じ名前が 2 回あるのは、台本の間違い
            values[name] = int(value, 16)
    if code:
        values["mame_error"] = code
    if {"cal0", "cal1"} <= values.keys():
        values["clock"] = values["cal0"] << 32 | values["cal1"]
    if {"tick_a", "tick_b"} <= values.keys():
        values["cd_quiet"] = values["tick_b"] - values["tick_a"]
    if {"lock_a", "lock_b", "lock_c", "lock_t", "lock_u"} <= values.keys():
        values["lock_run"], values["lock_end"] = values["lock_b"] - values["lock_a"], values["lock_c"] - values["lock_b"]
        values["lock_irq"] = values["lock_u"] - values["lock_t"]
    if {"left_a", "left_b", "left_c", "left_d"} <= values.keys():
        values["left_held"], values["left_run"] = values["left_a"] - values["left_b"], values["left_c"] - values["left_d"]
    if {"frames_a", "frames_b"} <= values.keys():
        values["still"] = values["frames_b"] - values["frames_a"]
    if {"hold_a", "hold_b"} <= values.keys():
        values["hold_run"] = values["hold_b"] - values["hold_a"]
    if {"again_a", "again_b"} <= values.keys():
        values["again_run"] = values["again_b"] - values["again_a"]
    if scene == "cd_card" and {"done", "ready_frame"} <= values.keys():     # 1 つ目の場面の画面が出てから、最後の場面まで（約 1 分。曲は 15 秒なので、途中で何度も頭に戻る）
        values["ask_tones"] = tones(out / f"{scene}.wav", (values["ready_frame"] + ASK_FROM + 100) / FPS, (values["ready_frame"] + ASK_FROM + ASK_EVERY * len(ASKS)) / FPS)[0]
    if scene == "cd" and {"done", "ready_frame"} <= values.keys():
        values["tones"], silent = tones(out / f"{scene}.wav", (values["ready_frame"] + 2411) / FPS, (values["ready_frame"] + 5671) / FPS)
        values["empty_tones"] = tones(out / f"{scene}.wav", (values["ready_frame"] + 6610) / FPS, (values["ready_frame"] + 6800) / FPS)[0]   # 呼んだ後の音だけを聞く
        values["user_tones"] = tones(out / f"{scene}.wav", (values["ready_frame"] + 6001) / FPS, (values["ready_frame"] + 6382) / FPS)[0]
        values["stop_once"] = round(2411 + silent * FPS)
    return values


def run_system(system, source, name, real=False, security=b""):
    """1 つの機種の場面を順に動かし、{場面: {名前: 値}} を返す。source は BIOS のフォルダ、name は結果のフォルダの名前。"""
    out = TMP / "run" / name / system
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    folder, names = FILES[system]
    bios = Path(source)
    if not real:                                 # MAME が探す形に並べる
        bios = out / "rom"
        (bios / folder).mkdir(parents=True)
        for f in names:
            shutil.copy(Path(source) / f, bios / folder)
    (out / "card.neo").write_bytes(bytes(2048))  # 何も書いていないメモリーカード
    cart = TMP / ("cart_real" if real else "cart")
    symbols = Path(source) / "neocd.sym"         # 組み立てた時に出来る、名前と番地の一覧。配布の ZIP には無い
    def place_names(plan):                       # 「@名前」を番地に替える。一覧が無い時は、その場面の行（名前の終わりが _message）と一緒に除く。judge も、その結果を調べない
        table = {n: a for a, _, n in (x.split() for x in symbols.read_text().splitlines())} if symbols.exists() else {}
        return "\n".join(re.sub(r"@(\w+)", lambda m: table[m[1]], x) for x in plan.splitlines() if table or "@" not in x and "_message " not in x)
    skipped = {} if symbols.exists() else {"no_symbols": 1}
    return {scene: run_scene(system, scene, steps(keys, place_names(plan)), bios.resolve(), cart, out, real) | (skipped if scene == "cd_player" else {})
            for scene, plan, keys in SCENES[system] if not (real and scene == "cd_player")}      # プレーヤーの場面は、自作の BIOS の変数を見るので、本物では動かさない


def security_code():
    """本物の BIOS が調べる配列を、手元のゲーム（パズル de ポン！）から読む。リポジトリには入れず、その場で使うだけ。"""
    with zipfile.ZipFile(Path(place("mvs_roms")) / "puzzledp.zip") as z:
        rom = swap(z.read("202-p1.p1"))
    at = int.from_bytes(rom[0x182:0x186], "big")
    return rom[at:at + 0x100]


def disc_texts():
    """本物の CD の BIOS が、あるかどうかを調べる 3 つのファイルを、手元のディスク（設定の一覧の 1 枚目）から読む。その場で使うだけ。"""
    sys.path.insert(0, str(HERE.parent / "tools" / "cd"))
    from common import DISCS
    with tempfile.TemporaryDirectory(dir=TMP) as work:
        raw = Path(work) / "head.bin"            # 1 フレーム 2448 バイトの、先頭の 3000 フレーム
        subprocess.run([place("chdman"), "extractraw", "-i", DISCS[0], "-o", str(raw), "-f", "-isb", "0", "-ib", str(2448 * 3000)],
                       check=True, capture_output=True, stdin=subprocess.DEVNULL)
        data = raw.read_bytes()
    def read(at, size):                          # データの部分は 2048 バイト。生の形（先頭が 00 FF …）なら 16 バイト飛ばす
        out = b""
        for n in range(at, at + (size + 2047) // 2048):
            frame = data[n * 2448:n * 2448 + 2352]
            out += frame[16:2064] if frame[:4] == b"\0\xff\xff\xff" else frame[:2048]
        return out[:size]
    volume, found = read(16, 2048), {}
    root = read(*struct.unpack("<I4xI", volume[158:170]))
    at = 0
    while at < len(root) and root[at]:           # 1 枚目の目次は 1 セクターに収まるので、セクターの境目は見ない
        name = root[at + 33:at + 33 + root[at + 32]].decode("latin1").split(";")[0]
        if name in ("ABS.TXT", "BIB.TXT", "CPY.TXT"):
            found[name] = read(*struct.unpack("<I4xI", root[at + 2:at + 14]))
        at += root[at]
    if len(found) != 3:
        sys.exit(f"手元のディスクから、確認用のファイルを読めません：{sorted(found)}")
    return found


def judge(results, real=False):
    """1 つの機種の値を正しい値と比べ、(不合格の一覧 [(場面, 名前, 値, 正しい値, 説明)], 比べた項目の数) を返す。値が無いのも不合格。"""
    bad, total = [], 0
    for scene, values in results.items():
        for name, (want, why) in {"done": (1, "最後まで動いた"), "crash": (0, "予想していない例外が起きない"), **EXPECT[scene]}.items():
            if real:
                want = REAL.get(scene, {}).get(name, want)
                if name == "card_regs" or name in OWN_ONLY or scene == "cd" and name in SKIP_REAL:
                    continue
            got = values.get(name)
            if got is None and name.endswith("_message") and "no_symbols" in values:
                continue                         # 番地の一覧が無くて動かしていない場面。合格にも不合格にも数えない
            total += 1
            if got is None or not (want(got) if callable(want) else got == want):
                bad.append((scene, name, got, want, why))
        bad += [(scene, name, got, 0, "MAME か台本のエラー") for name, got in values.items() if "error" in name]
    return bad, total


def is_known(item):
    """不合格の 1 件（judge が返す形）が、載せてある既知の不具合と同じ物なら True。"""
    return item[:2] in KNOWN and item[2] is not None and item[2] in KNOWN[item[:2]][0]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("systems", nargs="*")
    parser.add_argument("--bios", default=str(HERE.parent / "out"))
    parser.add_argument("--real")
    parser.add_argument("--values", action="store_true")
    arg = parser.parse_args()
    systems = list(dict.fromkeys(arg.systems)) or list(SCENES)
    if unknown := set(systems) - set(SCENES):
        sys.exit(f"機種の名前は {'・'.join(SCENES)} のどれかです：{unknown}")
    security = security_code() if arg.real else b""
    if set(systems) & {"jp", "mvs", "aes"}:
        build_cart(security)
    if "cd" in systems:
        build_disc(security, disc_texts() if arg.real else None)
    with ThreadPoolExecutor(JOBS) as pool:
        runs = list(pool.map(lambda s: run_system(s, arg.real or arg.bios, "real" if arg.real else "own", bool(arg.real), security), systems))
    failed = 0
    for system, results in zip(systems, runs):
        if arg.values:
            for scene, values in results.items():
                print(f"== {scene}", *(f"{k}={v:x}" for k, v in values.items()))
        bad, total = judge(results, bool(arg.real))
        known = [] if arg.real else [b for b in bad if is_known(b)]
        bad = [b for b in bad if b not in known]
        failed += len(bad)
        print(f"{system}：{total} 項目。不合格 {len(bad)}" + (f"、既知の不具合 {len(known)}" if known else ""))
        for scene, name, got, *_ in known:
            print(f"  既知：{scene} の {name}（結果 {got}）：{KNOWN[scene, name][1]}")
        for scene, name, got, want, why in bad:
            print(f"  {scene} の {name}：{why}。正しい値 {'（範囲）' if callable(want) else hex(want)}、結果 {'なし' if got is None else hex(got)}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
