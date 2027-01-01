"""BIOS をわざと 1 か所だけ壊した版を作り、run_tests.py が全部に気付くかを調べる（ミューテーションテスト）。
壊したのに合格したら、そこはテストが見ていないという事なので、run_tests.py か cart.s にテストを足す。

使い方（README.md のあるフォルダから。組み立ての道具は build.sh などと同じ物が要る）：
  python tests/mutate.py                … 一覧の全部。数分かかる
  python tests/mutate.py boot cd.s      … ファイルの名前か説明に、その言葉を含む物だけ
  python tests/mutate.py --list         … 壊し方の一覧を出すだけ

元のソースは変えない。一時フォルダに写して、そこで壊して組み立てる。始めに、壊していない版が合格する事を確かめる。
結果は 5 つに分ける。気付いた＝値の違いを見つけた。止まった＝壊した版が最後まで動かなかった（2 回とも）。これも気付いた事になる。
★見落とし＝全部合格した。不合格が 2 つ以下の時と止まった時は、たまたまでないかを見るため、もう 1 度動かし、不合格の項目が違えば「★不安定」にする。
★テスト異常＝MAME の異常終了・時間切れや、台本の間違い。BIOS の間違いに気付いた事にはしない。
★が 1 つでもあれば、終わりの番号が 1 になる。
"""
import shutil, sys, threading, queue
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

import run_tests as T

SOURCE = T.HERE.parent
WORK = T.TMP / "mutate"
SCRIPT = {"mvs": "build.sh", "jp": "build.sh", "aes": "build_aes.sh", "cd": "build_cd.sh"}
# 壊し方：(ファイル, 調べる機種, 場所の目印, 元の文, 壊した文, 何を壊したか)。
# 目印（関数の名前など）より後ろで、最初に見つかった元の文だけを書き換える。"" はファイルの先頭から。見つからなければエラーで止まる。
# ソースを直して文が変わった時は、ここも直す。
NOP = "nop"
ALL, HOME, CART = "mvs aes cd", "aes cd", "mvs aes"
MUTANTS = [
    # 表示命令
    ("mess_out.s", ALL, "\nmess_out:", "beq.s 1f", "bra.s 1f", "行列を書いている途中でも読む"),
    ("mess_out.s", ALL, "\nmess_finish:", "move.l #0x10ff00,0x10fdbe", NOP, "行列を空に戻さない"),
    ("mess_out.s", ALL, "\nmess_finish:", "movem.l (%sp)+,%d0-%d7/%a0-%a6", "movem.l (%sp)+,%d0-%d7/%a0-%a6\n    moveq #0,%d3", "D3 を戻さない"),
    ("mess_out.s", ALL, "\nmess_end:", "movea.l %a1,%a0", NOP, "行列の中の命令の後を読み違える"),
    ("mess_out.s", ALL, "\nmess_step:", "move.w %d1,VSTEP", NOP, "書く間隔を変えない"),
    ("mess_out.s", ALL, "\nmess_move:", "add.w (%a1)+,%d3", "move.w (%a1)+,%d3", "番地を足さずに入れ替える"),
    ("mess_out.s", ALL, "\nmess_count:", "addq.b #1,%d2", "addq.w #1,%d2", "増える字が上のバイトへ繰り上がる"),
    ("mess_out.s", ALL, "\nmess_repeat:", "bne.s 1b", "nop", "くり返しを 1 回でやめる"),
    ("mess_out.s", ALL, "\nmess_call:", "move.l %a1,(%a5)+", "move.l %a4,(%a5)+", "サブリストの戻り先を間違える"),
    ("mess_out.s", ALL, "\nmess_row:", "addi.b #0x40,%d0", "addi.b #0x20,%d0", "かなの下段の番号を間違える"),
    ("mess_out.s", ALL, "\nmess_two_rows:", "addi.w #0x100,%d1", "addi.w #0x200,%d1", "縦 16 ドットの字の下段を間違える"),
    ("mess_out.s", ALL, "\nmess_align:", "addq.l #1,%d0", NOP, "詰め物の 1 バイトを飛ばさない"),
    ("mess_out.s", ALL, "\nmess_write:", "btst #1,%d4", "btst #2,%d4", "ワードの形式を見分けない"),
    ("mess_out.s", ALL, "\nmess_write:", "cmp.w %d2,%d6", "cmp.b %d2,%d6", "ワードの終わりの印を、1 バイトで見る"),
    # 画面を消す
    ("clear.s", CART, "\npalette_clear:", "#2047", "#1023", "色の表を半分しか消さない"),
    ("clear.s", CART, "\nfix_clear:", "#1215", "#1183", "FIX の面を 1 列消し残す"),
    ("clear.s", CART, "\nfix_clear:", "move.w #0x20,%d0", "move.w #0xff,%d0", "FIX の左端の列の字を間違える"),
    ("clear.s", CART, "\nsprites_clear:", "#511", "#380", "スプライトを 380 番までしか消さない"),
    ("clear.s", CART, "\nsprite_values:", "0xbe00", "0", "スプライトの横の位置を間違える"),
    ("clear.s", CART, "\nsprites_clear:", "move.l #0xff,%d0", "move.w #0xff,%d0", "D0 の上位に前の値を残す"),
    # 入力
    ("pads.s", HOME, "\nread_pads:", "lea 0x10fd9a,%a0", "lea 0x10fd94,%a0", "2P の入力を 1P へ書く"),
    ("pads.s", HOME, "\nread_pads:", "move.l 0x10fd94,0x10fee8", NOP, "入力の写しを作らない"),
    ("pads.s", HOME, "\nread_pads:", "move.b %d1,STAT+1", "move.b %d0,STAT+1", "スタートを押している間、ずっと知らせる"),
    ("pads.s", HOME, "\ncontroller_setup:", "move.b #1,0x10fd94", "move.b #0,0x10fd94", "コントローラーの種類を間違える"),
    ("capture_pad.s", ALL, "\ncapture_pad:", "#16,5(%a0)", "#15,5(%a0)", "自動連射が 1 フレーム早く始まる"),
    ("capture_pad.s", ALL, "\ncapture_pad:", "#8,5(%a0)", "#7,5(%a0)", "自動連射の間隔が 1 フレーム短い"),
    ("capture_pad.s", ALL, "\ncapture_pad:", "move.b %d1,1(%a0)", NOP, "前のフレームの入力を残さない"),
    ("capture_pad.s", ALL, "\ncapture_pad:", "not.b %d1", NOP, "「押した瞬間」の判定を逆にする"),
    # カード・バックアップ RAM
    ("card.s", ALL, "\ncard_check:", "C_COPY (%a0),CFAT-CFAT2(%a0)", NOP, "控えから表を戻さず、検査の値だけ直す"),
    ("card.s", ALL, "\ncard_sync:", "C_COPY (%a0),CFAT2-CFAT(%a0)", NOP, "表を控えに写さない"),
    ("card.s", ALL, "\ncard:", "beq 2f\n    move.w #0x81", "bra 2f\n    move.w #0x81", "初期化されていないカードに気付かない"),
    ("card.s", "aes", "\ncard:", "move.w #0x80,%d0", "move.w #0,%d0", "カードが無いのに成功を返す"),
    ("card.s", ALL, "\ncard:", "movem.l (%sp)+,%d0-%d7/%a0-%a6", "movem.l (%sp)+,%d0-%d7/%a0-%a6\n    moveq #0,%d5", "D5 を戻さない"),
    ("card.s", ALL, "\ncard_sync:", "C_WRITE %d0,CARD+0x1a", NOP, "検査の値を書かない"),
    ("card.s", ALL, "\ncard_find:", "cmp.b C_SUB,%d0", "cmp.b %d0,%d0", "保存の番号を見ない"),
    ("card.s", ALL, "\ncard_find:", "cmp.b C_GAME+1,%d0", "cmp.b %d0,%d0", "ゲームの番号を見ない"),
    ("card.s", ALL, "\ncard_search:", "cmp.b C_GAME+1,%d3", "cmp.b %d3,%d3", "検索で、ほかのゲームのデータも出す"),
    ("card.s", ALL, "\ncard_load:", "bhs 1b", NOP, "先頭の 64 バイトしか読まない"),
    ("card.s", ALL, "\ncard_load:", "move.w #0x82,%d0", "moveq #0,%d0", "データが無いのに成功を返す"),
    ("card.s", ALL, "\ncard_save:", "bsr card_free", NOP, "上書きの時に、古い区画を空けない"),
    ("card.s", "cd", "\ncard_save:", "bgt 8f", NOP, "空きが足りるかを見ない"),     # MVS・AES は、後ろにもう 1 度の確認があり、結果が同じになる
    ("card.s", ALL, "\ncard_save:", "C_COPY 6(%a2),6(%a0)", NOP, "上書きしても、中身が古いまま"),
    ("card.s", ALL, "\ncard_delete:", "C_WRITE #0xff,(%a0)", NOP, "一覧から消さない"),
    ("card.s", ALL, "\ncard_delete:", "bsr card_free", NOP, "消したデータの区画を空けない"),
    ("card.s", ALL, "\ncard_title:", "moveq #19,%d1", "moveq #9,%d1", "題名を半分しか読まない"),
    ("card.s", ALL, "\ncard_title:", "addq.w #1,C_SIZE", NOP, "題名の番号を進めない"),
    ("card.s", ALL, "\ncard_name_set:", "moveq #15,%d1", "moveq #7,%d1", "名前を半分しか書かない"),
    # CD 版：ゲーム中の、保存・読み込みの失敗の案内
    ("card_ask.s", "cd", "\nce_table:", ".byte -1,-1,-1, 4", ".byte -1,-1,-1,-1", "CARD_ERROR：満杯の時に、何もしない"),
    ("card_ask.s", "cd", "\nce_table:", ".byte -1,-1, 1, 3", ".byte -1,-1, 1,-1", "CARD_ERROR：表が壊れている時の保存で、初期化するかを聞かない"),
    ("card_ask.s", "cd", "\nce_table:", ".byte -1,-1, 0, 3", ".byte -1,-1,-1, 3", "CARD_ERROR：マークなしの読み込みで、案内を出さない"),
    ("card_ask.s", "cd", "\nce_card_error:", "movem.l (%sp)+,%d0-%d7/%a0-%a6", "movem.l (%sp)+,%d0-%d7/%a0-%a6\n    moveq #0,%d6", "CARD_ERROR：D6 を戻さない"),
    ("card_ask.s", "cd", "\nce_card_error:", "move.w (%sp)+,%sr", "addq.l #2,%sp", "CARD_ERROR：割り込みを止めたまま戻る"),
    ("card_ask.s", "cd", "\nce_close:", "move.b CE_MODE,SYSMODE", NOP, "CARD_ERROR：割り込みの受け持ちを、ゲームへ戻さない"),
    ("card_ask.s", "cd", "\nce_close:", "move.w (%a0)+,(%a1)\n    dbra %d1,1b", "move.w (%a0)+,(%a1)\n    subq.w #1,%d1\n    dbra %d1,1b", "CARD_ERROR：FIX の表を半分しか戻さない"),
    ("card_ask.s", "cd", "\nce_close:", "move.l CE_PAL+4,0x400000+1*32+2", NOP, "CARD_ERROR：赤の色を戻さない"),
    ("card_ask.s", "cd", "\nce_format:", "CE_CARD_END", "rts", "CARD_ERROR：初期化した後に、保存をやり直さない"),
    ("card_ask.s", "cd", "\nce_yes:", "eori.b #0x20,%d5", NOP, "CARD_ERROR：「はい」と「いいえ」を取り違える"),
    ("card_ask.s", "cd", "\nce_card_error:", "move.b CD_BUSY,%d1", "clr.b %d1", "CARD_ERROR：セクターを読んでいる間でも、画面を出す"),
    ("card_ask.s", "cd", "\nce_card_error:", "move.b CD_BUSY,%d1", "moveq #0,%d1", "CARD_ERROR：読み込み中の判定で、CD の読み込みを見ない"),
    ("card_ask.s", "cd", "\nce_card_error:", "or.b CD_LOAD,%d1", NOP, "CARD_ERROR：読み込み中の判定で、ゲームの読み込みを見ない"),
    ("card_ask.s", "cd", "\nce_card_error:", "or.b LOADING,%d1", NOP, "CARD_ERROR：読み込み中の判定で、ゲームが自分でする読み込みを見ない"),
    ("card_ask.s", "cd", "\nce_card_error:", "or.b LD_ON,%d1", NOP, "CARD_ERROR：読み込み中の判定で、ローディング画面を見ない"),
    ("card_ask.s", "cd", "\nce_card_error:", "tst.w CD_LEFT", "cmp.b %d1,%d1", "CARD_ERROR：読み込み中の判定で、残りのセクター数を見ない"),
    ("cd.s", "cd", "\ncdda_tick:", "tst.b AU_LOCK\n    bne 9f", NOP, "CD-DA の命令を処理している間も、垂直帰線の側で曲の処理をする"),
    ("cd.s", "cd", "CD_TX を書いている途中かもしれない", "bne 9f", NOP, "CD-DA の命令を処理している間も、割り込みがドライブと通信する"),
    ("card_ask.s", "cd", "\nce_card_error:", "or.b UP_BUSY,%d1", NOP, "CARD_ERROR：転送の途中でも、画面を出す"),
    ("card_ask.s", "cd", "\nce_card_error:", "or.b LOADING,%d1", NOP, "CARD_ERROR：ゲームが自分で読み込んでいる間でも、画面を出す"),
    ("card_ask.s", "cd", "\nce_card_error:", "tst.w CD_LEFT", "cmp.b %d0,%d0", "CARD_ERROR：読むセクターが残っていても、画面を出す"),
    ("card_ask.s", "cd", "\nce_card_error:", "1:  move.w (%sp)+,%sr", "1:  addq.l #2,%sp\n    clr.b C_ANS", "CARD_ERROR：読み込み中に呼ばれると、成功を返す"),
    ("card_ask.s", "cd", "\nce_card_error:", "or.b CD_LOAD,%d1", NOP, "CARD_ERROR：ファイルを読み込んでいる間でも、画面を出す"),
    ("card_ask.s", "cd", "\nce_yes:", "bne 1b", NOP, "CARD_ERROR：B を押したままの A を、「はい」と受け取る"),
    ("card_ask.s", "cd", "\nce_yes:", ".ifdef CE_CD\n1:", ".ifdef CE_NONE\n1:", "CARD_ERROR：画面が見える前に押した A を、「はい」と受け取る"),
    ("card_ask.s", "cd", "\nce_pick:", "move.w %d6,%d0                  /* 選んだ", "moveq #0,%d0                  /* 選んだ", "CARD_ERROR：選んでいないデータを消す"),
    ("card_ask.s", "cd", "\nce_again:", "bsr ce_params", NOP, "CARD_ERROR：消した後、ゲームの引数に戻さずに保存する"),
    ("card_ask.s", "cd", "\nce_cancel:", "move.b #0x84,C_ANS", "clr.b C_ANS", "CARD_ERROR：やめたのに、成功を返す"),
    ("card_ask_cd.s", "cd", "\nce_card:", "move.w #0x2000,%sr\n    jsr card", "move.w #0x2000,%sr\n    jsr card\n    moveq #0,%d6", "CARD_ERROR：カードの処理で、選んでいる番号を壊す"),
    ("card_ask_cd.s", "cd", "\nce_font_in:", "bsr ce_tiles_get", NOP, "CARD_ERROR：ゲームの字の絵を、取っておかない"),
    ("card_ask_cd.s", "cd", "\nce_font_out:", "jsr fix_upload", NOP, "CARD_ERROR：ゲームの字の絵を戻さない"),
    ("card_ask_cd.s", "cd", "\nce_font_last:", "jsr fix_upload", NOP, "CARD_ERROR：空白に使ったタイルを戻さない"),
    ("card_ask_cd.s", "cd", "\nce_font_last:", "move.l CE_UP+2,UP_DEST", NOP, "CARD_ERROR：UPLOAD の引数を戻さない"),
    ("card_ask_cd.s", "cd", "\nce_font_in:", "sub.l (%a0)+,%d0", "move.l (%a0)+,%d0", "CARD_ERROR：字の背景を黒にしない"),
    # 時計
    ("clock.s", "mvs", "\ncalendar:", "moveq #3,%d0", "moveq #0,%d0", "今の時刻を取り出す命令を送らない"),
    ("clock.s", "mvs", "\ncalendar:", "move.b %d0,5(%a1)", NOP, "分を入れない"),
    ("clock.s", "mvs", "\ncalendar:", "move.b %d2,3(%a1)", NOP, "曜日を入れない"),
    ("clock.s", "mvs", "\ncalendar:", "lsr.b #4,%d0\n", "\n", "月と曜日を分けない"),
    # MVS 版
    ("boot.s", "mvs", "", ".fill 0x11000-0x500,1,0xff", ".fill 0x10ffe-0x500,1,0xff\n    .word 0", "空きの最後に、プログラムがはみ出す"),
    ("aes.s", "aes", "", ".fill 0x11000-0x500,1,0xff", ".fill 0x10ffe-0x500,1,0xff\n    .word 0", "空きの最後に、プログラムがはみ出す"),
    ("boot.s", "mvs", "", "lea 0xc10000,%a4", "lea 0x100000,%a4", "ゲームへ渡す A4 が、作業 RAM を指す"),
    ("aes.s", "aes", "", "lea 0xc10000,%a4", "lea 0x100000,%a4", "ゲームへ渡す A4 が、作業 RAM を指す"),
    ("cd.s", "cd", "", "lea 0xc10000,%a4", "lea 0x100000,%a4", "ゲームへ渡す A4 が、作業 RAM を指す"),
    ("boot.s", "mvs", "\nuser_valid:", "move.b region,0x10fd83", "move.b #0,0x10fd83", "国を日本にする"),
    # 日本版（jp）
    ("build.sh", "jp", "", "b[0x400]=0;", "", "日本版の、国の 1 バイトを替えない"),
    ("boot.s", "jp", "\nload_soft_dips:", "beq.s 1f", NOP, "日本版：設定を米国の欄から読む"),
    ("boot.s", "mvs", "\nload_soft_dips:", "exg %d0,%d1", NOP, "米国版：設定を日本の欄から読む"),
    ("boot.s", "jp", "\nshared_credit:", "btst #1,DIPSW", "btst #2,DIPSW", "日本版：ディップスイッチ 2 を見ない"),
    ("boot.s", "jp", "\nshared_credit:", "cmpi.b #0x10,0x107", "cmpi.b #0x0f,0x107", "日本版：ゲームの対応バージョンの境目を間違える"),
    ("boot.s", "mvs", "\nshared_credit:", "beq.s 1f", "bra.s 1f", "米国版のクレジットを共通にする"),
    ("boot.s", "jp", "\ncredit_of_2p:", "bne.s 1f", NOP, "日本版：2P のクレジットを別にする"),
    ("boot.s", "jp", "/* サービスコイン。", "bne.s 2f", NOP, "日本版：サービスコインで 2 増える"),
    ("boot.s", "jp", "/* サービスコイン。", "bne.s 2f\n", "bra.s 2f\n", "日本版：合計を使う時に、サービスコインで 1 しか増えない"),
    ("boot.s", "jp", "\nrequest_start:", "moveq #3,%d1", NOP, "日本版：開始画面の 2P のスタートを、2P だけにする"),
    ("boot.s", "jp", "\nrequest_start:", "cmpi.b #1,MODE", "cmpi.b #2,MODE", "日本版：途中の 2P のスタートを、2 人にする"),
    ("boot.s", "jp", "\nrequest_start:", "moveq #2,%d0", "moveq #1,%d0", "日本版：1 クレジットで 2 人始められる"),
    ("boot.s", "jp", "\nrequest_start:", "bls.s 2f", "bra.s 2f", "日本版：クレジットが無くても始められる"),
    ("boot.s", "jp", "\nrequest_start:", "bsr.w credit_of_2p", "lea V_CREDIT2,%a0", "日本版：2 人目の分を引かない"),
    ("boot.s", "jp", "\ncoin_credit:", "beq.s 1f", NOP, "日本版：コンティニューの料金を別にする"),
    ("boot.s", "jp", "\ncredit_check:", "bne.s 5f", "bra.s 5f", "日本版：CREDIT_CHECK で、開始画面の 2P を 1 人分で見る"),
    ("boot.s", "jp", "\ncredit_check:", "cmpi.b #1,MODE", "cmpi.b #2,MODE", "日本版：CREDIT_CHECK で、途中の 2P を 2 人分で見る"),
    ("boot.s", "jp", "\ncheck_one:", "clr.b (%a0)", NOP, "日本版：CREDIT_CHECK で、足りない人を 0 にしない"),
    ("boot.s", "jp", "\ncheck_one:", "sbcd %d1,%d0", "cmp.b %d1,%d0", "日本版：CREDIT_CHECK で、1P の分を除かない"),
    ("boot.s", "jp", "\ncheck_one:", "moveq #0,%d0", NOP, "日本版：CREDIT_CHECK で、1P が足りない時の残りを 0 にしない"),
    ("boot.s", "jp", "\ncredit_use:", "clr.b (%a0)", NOP, "日本版：CREDIT_DOWN で、足りない時に 0 にしない"),
    ("boot.s", "jp", "\ncoin_and_start:", "abcd %d1,%d0", NOP, "日本版：途中で共通に切り替えた時に、2P の分を捨てる"),
    ("boot.s", "jp", "\ncredit_down:", "bsr.w credit_of_2p", "lea V_CREDIT2,%a0", "日本版：CREDIT_DOWN で、2P の分を引かない"),
    ("settings.s", "jp", "\nst_cabinet:", "move.w #3,ST_ONE", NOP, "日本版：設定画面に、コンティニューの行を出す"),
    ("settings.s", "jp", "\n1:  bsr st_cabinet_draw", "addq.w #1,%d6", NOP, "日本版：設定画面で、選んだ行と違う値を変える"),
    ("boot.s", "mvs", "\ndip_copy:", "lsr.b #4,%d1", NOP, "設定の初期値を取り出さない"),
    ("boot.s", "mvs", "\nload_soft_dips:", "moveq #5,%d0", "moveq #3,%d0", "設定の時間と回数を途中までしか読まない"),
    ("boot.s", "mvs", "\nsound_init:", "move.b #3,0x320000", "move.b #1,0x320000", "音源の初期化の命令を間違える"),
    ("boot.s", "mvs", "\nbk_found:", "moveq #1,%d0", "moveq #0,%d0", "登録済みのゲームを、新しいゲームとして扱う"),
    ("boot.s", "mvs", "\nbackup_save:", "move.b (%a0)+,(%a1)+", "addq.l #1,%a0", "ハイスコアなどを保存しない"),
    ("boot.s", "mvs", "\nbackup_load:", "move.b (%a1)+,(%a0)+", "addq.l #1,%a0", "ハイスコアなどを戻さない"),
    ("boot.s", "mvs", "\nreturn_go:", "bsr.w palette_clear", NOP, "色の表を消さない"),
    ("boot.s", "mvs", "\nreturn_go:", "bsr.w fix_clear", NOP, "FIX の面を消さない"),
    ("boot.s", "mvs", "\nreturn_go:", "bsr.w sprites_clear", NOP, "スプライトを消さない"),
    ("boot.s", "mvs", "\nreturn_go:", "clr.l 0x10fdb6", NOP, "PLAYER_MODE を消さない"),
    ("boot.s", "mvs", "\nreturn_go:", "move.b #3,REQ", NOP, "クレジットがあっても、開始画面へ進まない"),
    ("boot.s", "mvs", "\nreturn_go:", "move.w 0xd00044,0x10fdda", NOP, "残り時間を入れない"),
    ("boot.s", "mvs", "\nreturn_go:", "move.b #1,MODE", "move.b #0,MODE", "MODE を間違える"),
    ("boot.s", "mvs", "\nreturn_go:", "#0x8202", "#0x0202", "割り込みの受け持ちを、ゲームへ渡さない"),
    ("boot.s", "mvs", "\nenter_user:", "bsr.s clear_data_regs", NOP, "データレジスターを 0 にしない"),
    ("boot.s", "mvs", "\nbios_irq1:", "bsr.w sys_io", NOP, "垂直帰線で入力を処理しない"),
    ("boot.s", "mvs", "\nsys_io:", "lea 0x10fd9a,%a0", "lea 0x10fd94,%a0", "2P の入力を 1P へ書く"),
    ("boot.s", "mvs", "\nsys_io:", "move.l (%a0),0x10fee8", NOP, "入力の写しを作らない"),
    ("boot.s", "mvs", "\nsys_io:", "move.l #SERVICE_SIGN,SERVICE", NOP, "テストボタンの印を残さない"),
    ("boot.s", "mvs", "\ncoin_and_start:", "and.b %d0,%d2", "move.b %d0,%d2", "コインを、入っている間ずっと数える"),
    ("boot.s", "mvs", "\ncoin_and_start:", "moveq #1,%d1", "moveq #0,%d1", "コイン 2 を 1P へ足す"),
    ("boot.s", "mvs", "/* サービスコイン。", "bsr.w credit_of_2p", "lea V_CREDIT,%a0", "サービスコインを、1P だけに足す"),
    ("boot.s", "mvs", "\ncoin_and_start:", "move.b #1,DEMO_END", NOP, "コインが入っても、デモを続ける"),
    ("boot.s", "mvs", "\nstart_check:", "jsr 0x134", NOP, "COIN_SOUND を呼ばない"),
    ("boot.s", "mvs", "\nstart_check:", "jsr 0x12e", NOP, "DEMO_END を呼ばない"),
    ("boot.s", "mvs", "\nstart_check:", "beq.s force_start", NOP, "強制スタートをしない"),
    ("boot.s", "mvs", "\nstart_check:", "sbcd %d1,%d0", NOP, "残り時間を減らさない"),
    ("boot.s", "mvs", "\nforce_start:", "moveq #1,%d1", "moveq #2,%d1", "強制スタートの人を間違える"),
    ("boot.s", "mvs", "\nstart_button:", "addq.b #2,%d1", "addq.b #1,%d1", "2P のスタートを 1P と間違える"),
    ("boot.s", "mvs", "\nstart_button:", "bclr #0,%d1", NOP, "プレイ中の人のスタートを知らせる"),
    ("boot.s", "mvs", "\nrequest_start:", "bclr #1,%d1", NOP, "クレジットの無い 2P のスタートを知らせる"),
    ("boot.s", "mvs", "\nrequest_start:", "and.b FLAGS,%d1", "nop", "断られても、始まった事にする"),
    ("boot.s", "mvs", "\nrequest_start:", "bsr.w credit_use", NOP, "始まっても、1P のクレジットを引かない"),
    ("boot.s", "mvs", "\ncredit_up:", "abcd %d3,%d0", "add.b %d3,%d0", "クレジットを 2 進で足す"),
    ("boot.s", "mvs", "\nmirror_credit:", "move.b V_CREDIT2,0xd00035", NOP, "2P のクレジットを写さない"),
    ("boot.s", "mvs", "\ncredit_check:", "clr.b (%a0)", NOP, "CREDIT_CHECK：1P が足りない時に 0 にしない"),
    ("boot.s", "mvs", "\ncredit_check:", "clr.b 1(%a0)", NOP, "CREDIT_CHECK：2P が足りない時に 0 にしない"),
    ("boot.s", "mvs", "\ncredit_down:", "bsr.w credit_use", NOP, "CREDIT_DOWN：1P から引かない"),
    ("boot.s", "mvs", "\nmvs_card:", "move.b #0x80,C_ANS", "move.b #0,C_ANS", "カードが無いのに成功を返す"),
    # AES 版
    ("aes.s", "aes", "\nreset_ram:", "move.b #AES_REGION,COUNTRY", "move.b #1,COUNTRY", "国を間違える"),
    ("aes.s", "aes", "\nreset_ram:", "bne.s 1f\n    jmp aes_memory", "bra.s 1f\n    jmp aes_memory", "A・B・C・D の同時押しに気付かない"),
    ("aes.s", "aes", "/* 次の処理へ渡す前に", "bsr.w palette_clear", NOP, "色の表を消さない"),
    ("aes.s", "aes", "/* 次の処理へ渡す前に", "bsr.w fix_clear", NOP, "FIX の面を消さない"),
    ("aes.s", "aes", "/* 次の処理へ渡す前に", "bsr.w sprites_clear", NOP, "スプライトを消さない"),
    ("aes.s", "aes", "\nnext_demo:", "move.b #2,REQ_NEXT", "move.b #3,REQ_NEXT", "要求の番号を間違える"),
    ("aes.s", "aes", "\nenter_user:", "clr.l PLAYERS\n", "nop\n", "PLAYER_MODE を消さない"),
    ("aes.s", "aes", "\nenter_user:", "move.b #1,MODE", NOP, "MODE を入れない"),
    ("aes.s", "aes", "\nuser_ready:", "move.b #3,SOUND", "move.b #1,SOUND", "音源の初期化の命令を間違える"),
    ("aes.s", "aes", "\nuser_ready:", "bsr.w clear_data_regs", NOP, "データレジスターを 0 にしない"),
    ("aes.s", "aes", "\nuser_ready:", "ori.b #0x80,%d0", NOP, "割り込みの受け持ちを、ゲームへ渡さない"),
    ("aes.s", "aes", "\nplayer_start:", "lsr.w #1,%d0", NOP, "2P のビットを間違える"),
    ("aes.s", "aes", "\nplayer_start:", "jsr 0x128", NOP, "PLAYER_START を呼ばない"),
    ("aes.s", "aes", "\ndip_options:", "lsr.b #4,%d0", NOP, "設定の初期値を取り出さない"),
    # 角度・距離・正弦の表
    ("tables.py", ALL, "", "128 / pi + 0.5", "128 / pi", "角度を切り捨てる"),
    ("tables.py", ALL, "", "hypot(x, y) + 0.5", "hypot(x, y)", "距離を切り捨てる"),
    ("tables.py", ALL, "", "* 65536 + 0.5", "* 65535 + 0.5", "正弦の倍率を間違える"),
    ("tables.py", ALL, "", "1 if i == 64", "65535 if i == 64", "正弦の頂点の値を変える"),
    ("tables.py", ALL, "", "low = [columns[c][r]", "low = [columns[r][c]", "乱数の表で、16 個おきに読むと出ない値がある"),
    # CD 版：要求と入力
    ("player.s", "cd", "まだ何もしていない：曲の数と", "addi.l #150,%d5", NOP, "CD プレーヤーの全体の長さに、先頭の 2 秒を足さない"),
    ("player.s", "cd", "", "jmp reset_same_disc", "jmp reset_quick", "CD プレーヤーから戻る時に、いつも曲の一覧を全部読み直す"),
    ("cd.s", "cd", "\nreset_same_disc:", "tst.b TOC_OK\n    beq 1f", NOP, "CD プレーヤーから戻る時に、読めなかった曲がある一覧も使い回す"),
    ("cd.s", "cd", "\ncd_wait_seq:", "beq 2f\n    bpl 1b", "bne 1b", "CD との通信で、時間切れの回数を通り過ぎると、待ち続ける"),
    ("cd.s", "cd", "\ncd_read:", "beq 1b\n    bpl 3b", "bne 3b", "CD の読み込みで、時間切れの回数を通り過ぎると、待ち続ける"),
    ("cd.s", "cd", "\nreset_quick:", "bra 1f", "bra reset_same_disc", "CD プレーヤー：案内の画面だけが、曲の一覧を使い回す入り口へ進む"),
    ("cd.s", "cd", "\n1:  moveq #5,%d3", "beq 3f\n    clr.b TOC_OK", "seq TOC_OK", "曲の一覧で、前の曲の失敗の記録を、後の曲の成功で消す"),
    ("cd.s", "cd", "\nreset_same_disc:", "clr.b TOC\n", NOP + "\n", "CD プレーヤー：案内の画面から起動し直す時も、曲の一覧を使い回す"),
    ("cd.s", "cd", "\nreset_same_disc:", "move.b TOC_DATA,TOC+1", NOP, "CD プレーヤーから戻る時に、データの曲の番号を引き継がない"),
    ("cd.s", "cd", "\ntoc_same:", "cmp.b TOC,%d0\n    bne 8f", NOP, "CD プレーヤーから戻る時に、最後の曲の番号を比べない"),
    ("cd.s", "cd", "\ntoc_same:", "cmp.b (%a1)+,%d0\n    bne 8f", "cmp.b (%a1)+,%d0", "CD プレーヤーから戻る時に、全体の長さを比べない"),
    ("cd.s", "cd", "\ntoc_same:", "move.b TOC,TOC_LAST", NOP, "CD プレーヤーから戻る時に、最後の曲の番号を戻さない"),
    ("cd.s", "cd", "\n1:  moveq #5,%d3", "clr.b TOC_OK", NOP, "曲の一覧で、曲の位置の返事が来なかった事を残さない"),
    ("cd.s", "cd", "\n2:  moveq #3,%d3", "clr.b TOC_OK", NOP, "曲の一覧で、全体の長さの返事が来なかった事を残さない"),
    ("cd.s", "cd", "\ntoc_read:", "move.b #1,TOC_OK", NOP, "曲の一覧を全部読めても、読めた事を残さない"),
    ("cd.s", "cd", "\nstart_game:", "lsr.b #4,%d0", NOP, "設定の初期値を取り出さない"),
    ("cd.s", "cd", "\nenter_user:", "moveq #2,%d0", "moveq #3,%d0", "要求の番号を間違える"),
    ("cd.s", "cd", "\nenter_user:", "move.b #1,MODE", NOP, "MODE を入れない"),
    ("cd.s", "cd", "\nenter_user:", "clr.l 0x10fdb6", NOP, "PLAYER_MODE を消さない"),
    ("cd.s", "cd", "\nenter_user:", "move.b #3,0x320000", "move.b #1,0x320000", "音源の初期化の命令を間違える"),
    ("cd.s", "cd", "\nenter_user:", "bsr clear_data_regs", NOP, "データレジスターを 0 にしない"),
    ("cd.s", "cd", "\nenter_user:", "VEC_GAME", NOP, "割り込みを、ゲームのベクターへ切り替えない"),
    ("cd.s", "cd", "\nsys_return:", "move.b #2,REQ_NEXT", "clr.b REQ_NEXT", "戻った後に、また初期化を頼む"),
    ("cd.s", "cd", "\nsys_return:", "bsr vector_release", NOP, "預かった垂直帰線のベクターを、BIOS へ戻る時に返さない"),
    ("cd.s", "cd", "\nsys_return:", "bsr vector_release", "clr.l AU_VEC", "預かった垂直帰線のベクターを、戻さずに消す"),
    ("cd.s", "cd", "\nstart_game:", "bsr vector_release", "clr.l AU_VEC", "ゲームを始めからやり直す時に、預かった垂直帰線のベクターを、戻さずに消す"),
    ("cd.s", "cd", "\ncd_send:", "beq 1f", NOP, "ユーザーモードで呼ばれた時も、特権命令で割り込みを止める"),
    ("cd.s", "cd", "\ncdda_command:", "move.b #1,AU_LOCK", "ori.w #0x700,%sr", "CD-DA の命令の入口に、特権命令を置く（Viewpoint が起動しなくなった直し方）"),
    ("cd.s", "cd", "\ncdda_command:", "clr.b AU_LOCK", NOP, "CD-DA の命令が済んでも、処理中の目印を消さない"),
    ("loading.s", "cd", "\nloading_put:", "jsr dma_start", "move.l %d2,%d3\n5: move.b (%a0)+,(%a1)+\n    subq.w #1,%d3\n    bne 5b\n    suba.l %d2,%a0", "読み込んだ FIX の絵を、CPU で 1 バイトずつ控えに写す（FBNeo で次のセクターに間に合わない）"),
    ("cd.s", "cd", "\nstart_check:", "addq.b #2,%d1", "addq.b #1,%d1", "2P のスタートを 1P と間違える"),
    ("cd.s", "cd", "\nstart_check:", "jsr 0x128", NOP, "PLAYER_START を呼ばない"),
    ("cd.s", "cd", "\nstart_check:", "move.b START_FLAG,%d0", NOP, "PLAYER_START に、始める人を D0 で渡さない"),
    ("cd.s", "cd", "\nstart_check:", "lea 0x108000,%a5", NOP, "PLAYER_START の A5 を決めない"),
    ("aes.s", "aes", "\nplayer_start:", "move.b START_FLAG,%d0", NOP, "PLAYER_START に、始める人を D0 で渡さない"),
    ("aes.s", "aes", "\nplayer_start:", "lea STACK,%a5", NOP, "PLAYER_START の A5 を決めない"),
    # 遊び方の説明の画面
    ("howto.s", "mvs", "\nht_hold:", "move.b #0x14,0x320000", NOP, "説明：コインの音を頼まない"),
    ("howto.s", "mvs", "\nht_hold:", "tst.b COIN_CALLS", "cmpi.b #255,COIN_CALLS", "説明：コインが無くても音を頼む"),
    ("sm1.s", "mvs", "push af", "cp 0x15", "cp 0x14", "説明：音の CPU がコインの音の命令を無視する"),
    ("howto.s", "mvs", "\nht_hold:", "subq.b #1,COIN_CALLS", NOP, "説明：コインの音を毎フレーム鳴らす"),
    ("sm1.s", "mvs", "\ncoin:", "call send", "nop", "説明：コインの音を鳴らさない"),
    ("sm1.s", "mvs", "\nchime:", "db 0x28,0xf1", "db 0x28,0x01", "説明：コインの音を鳴らし始めない"),
    ("sm1.s", "mvs", "\nchime:", "0xb5,0xc0", "0xb5,0x00", "説明：コインの音を左右のどちらにも出さない"),
    ("sm1.s", "mvs", "\nchime:", "0x9d,0 ", "0x9d,8 ", "説明：コインの音の SSG-EG をやめない"),
    ("howto.s", "mvs", "\nhowto:", "bclr #7,0x10fd80", NOP, "説明：垂直帰線を BIOS が受け持たない"),
    ("howto.s", "mvs", "\nhowto:", "move.w #0x2000,%sr", NOP, "説明：割り込みを許可しない"),
    ("howto.s", "mvs", "\nht_value:", "move.l %d0,(%a0)+", "clr.l (%a0)+", "説明：文の番地を待ち行列に入れない"),
    ("howto.s", "mvs", "\nht_value:", "clr.b 0x10fdc2", NOP, "説明：待ち行列を使用中のままにする"),
    ("howto.s", "mvs", "\nht_hold:", "move.b 0x10feeb,%d0", "moveq #0,%d0", "説明：1P のボタンを見ない"),
    ("howto.s", "mvs", "\nht_hold:", "or.b 0x10fd9d,%d0", NOP, "説明：2P のボタンを見ない"),
    ("howto.s", "mvs", "\nht_hold:", "bhi 1b", NOP, "説明：待つフレーム数を守らない"),
    ("howto.s", "mvs", "\nht_repeat:", "movea.l %a1,%a3", NOP, "説明：くり返しの始まりを覚えない"),
    ("howto.s", "mvs", "\nht_repeat:", "beq ht_next", "bra ht_next", "説明：くり返さない"),
    ("howto.s", "mvs", "\nht_lever:", "lsr.b #1,%d0", "lsl.b #1,%d0", "説明：矢印を逆の順に点灯させる"),
    ("howto.s", "mvs", "\nht_button:", "swap %d3", NOP, "説明：消えているボタンも点灯の色にする"),
    ("howto.s", "mvs", "\nht_more:", "bra ht_hold", "bra ht_next", "説明：矢印とボタンの後のフレーム数を読まない"),
    ("howto.s", "mvs", "\nht_end:", "dbra %d1,1b", NOP, "説明：終わりに文字の面を消さない"),
    ("howto.s", "mvs", "\nht_end:", "clr.b 0x10fdc2", NOP, "説明：終わりに待ち行列を使用中のままにする"),
    ("howto.s", "mvs", "\nht_end:", "move.b #0,0x3a0013", NOP, "説明：例外ベクターをゲームへ戻さない"),
    ("howto.s", "mvs", "\nht_end:", "bset #7,0x10fd80", NOP, "説明：垂直帰線をゲームへ返さない"),
    ("howto.s", "mvs", "\nht_end:", "movem.l (%sp)+,%d0-%d7/%a0-%a6", "movem.l (%sp)+,%d0-%d7/%a0-%a6\n    moveq #0,%d3", "説明：D3 を戻さない"),
    ("boot.s", "mvs", "\nask_game:", "move.b FLAGS,%d0", NOP, "PLAYER_START に、始める人を D0 で渡さない"),
    ("boot.s", "mvs", "\nask_game:", "lea STACK,%a5", NOP, "PLAYER_START の A5 を決めない"),
    # CD 版：転送
    ("cd.s", "cd", "\nupload:", "movem.l (%sp)+,%d0-%d7/%a0-%a6", "movem.l (%sp)+,%d0-%d7/%a0-%a6\n    moveq #0,%d6", "UPLOAD：D6 を戻さない"),
    ("cd.s", "cd", "\ncopy_pal:", "lea PALETTE,%a1", "lea PALETTE+2,%a1", "色の表の先を間違える"),
    ("cd.s", "cd", "\ncopy_ram:", "add.l %d1,UP_DEST", NOP, "転送先を進めない"),
    ("cd.s", "cd", "\ncopy_fix:", "add.l %d0,%d0", NOP, "FIX の転送先を半分しか進めない"),
    ("cd.s", "cd", "\ncopy_spr:", "adda.l %d2,%a0", NOP, "スプライトの境目の後ろで、元を進めない"),
    ("cd.s", "cd", "\ncopy_pcm:", "adda.l %d2,%a0", NOP, "PCM の境目の後ろで、元を進めない"),
    ("cd.s", "cd", "\nnext_bank:", "addq.b #1,UP_BANK", NOP, "次のバンクへ進まない"),
    ("cd.s", "cd", "\npat_pair:", "moveq #1,%d2", "moveq #0,%d2", "PCM の終わりの番地を 1 引かない"),
    ("cd.s", "cd", "\ncopy_pat:", "addq.l #2,%a1", NOP, "2 つ目の音の番地を、違う所へ書く"),
    # CD 版：読み込み
    ("cd.s", "cd", "\nhex_read:", "subq.b #7,%d0", NOP, "IPL.TXT の A〜F を読み違える"),
    ("cd.s", "cd", "\nipl_parse:", "exg %d3,%d4", NOP, "IPL.TXT のバンクと転送先を取り違える"),
    ("cd.s", "cd", "\nfile_sectors:", "addi.l #2047,%d0", NOP, "半端の最後のセクターを読まない"),
    ("cd.s", "cd", "\nload_file:", "beq 9f", NOP, "無いファイルを飛ばさない"),
    ("cd.s", "cd", "\nloadfilex:", "VEC_GAME", NOP, "読み込みの後、割り込みをゲームへ戻さない"),
    ("cd.s", "cd", "\nloadfilex:", "move.w (%sp)+,SYSMODE", "addq.l #2,%sp", "読み込みの後、SYSTEM_MODE を戻さない"),
    ("cd.s", "cd", "\nloadfilex:", "movem.l (%sp)+,%d0-%d7/%a0-%a6", "movem.l (%sp)+,%d0-%d7/%a0-%a6\n    moveq #0,%d6", "LOADFILEX：D6 を戻さない"),
    ("cd.s", "cd", "\nloadfile:", "beq loadfile_none", NOP, "LOADFILE：ファイルの無い一覧で、鳴っている曲を止める"),
    ("cd.s", "cd", "\nloadfilex:", "beq loadfile_none", NOP, "LOADFILEX：ファイルの無い一覧で、鳴っている曲を止める"),
    ("cd.s", "cd", "\next_table:", "FIX\\0SPR", "FIX\\0SQR", "スプライトの拡張子を間違える"),
    # CD 版：CD-DA
    ("cd.s", "cd", "\ncdda_play:", "moveq #6,%d0 ", "moveq #0,%d0 ", "一時停止の命令を間違える"),
    ("cd.s", "cd", "\ncdda_play:", "moveq #7,%d0 ", "moveq #0,%d0 ", "再開の命令を間違える"),
    ("cd.s", "cd", "\ncdda_play:", "clr.b AU_READY", NOP, "頭出しの間の印を付けない"),
    ("cd.s", "cd", "\ncdda_tick:", "move.b #1,AU_READY", NOP, "鳴り始めた印を付けない"),
    ("cd.s", "cd", "\ncdda_tick:", "beq 7f", "bra 7f", "1 回だけの再生を、くり返す"),
    ("cd.s", "cd", "\ncdda_tick:", "bsr cdda_play", NOP, "くり返しの時に、頭へ戻らない"),
    ("cd.s", "cd", "\ncdda_tick:", "tst.b CD_TAIL", "cmp.b %d0,%d0", "命令を送った直後に、ドライブとの通信を止める"),
    ("cd.s", "cd", "\nirq_drive:", "subq.b #1,%d2", NOP, "通信の残りの回数を減らさない"),
    ("cd.s", "cd", "\nirq_drive:", "moveq #2,%d2", "moveq #0,%d2", "命令を送った後の通信の回数を入れない"),
    ("cd.s", "cd", "\ntrack_entry:", "sub.w %d1,%d0", NOP, "トラックの番号の 10 進を読み違える"),
    ("cd.s", "cd", "\ntrack_length:", "subi.w #570,%d2", NOP, "くり返しの間隔を間違える"),
]


def broken(text, mark, old, new, name):
    """text の mark より後ろの 80 行までで、最初の old を new に替えた文を返す。見つからなければ止まる（遠くの別の関数を壊さないため、80 行で切る）。"""
    start = text.find(mark)
    begin = start + len(mark)
    end = begin + sum(map(len, text[begin:].splitlines(True)[:80])) if mark else len(text)
    at = text.find(old, begin, end) if start >= 0 else -1
    if at < 0:
        raise SystemExit(f"壊し方の一覧が、今のソースと合いません：{name}（{mark.strip()} の後の {old!r}）")
    return text[:at] + new + text[at + len(old):]


def main():
    words = [w for w in sys.argv[1:] if not w.startswith("--")]
    jobs = [(system, m) for m in MUTANTS for system in m[1].split() if not words or any(w in m[0] or w in m[5] for w in words)]
    if not jobs:
        sys.exit("その言葉に当てはまる壊し方がありません")
    texts = {name: (SOURCE / name).read_text(encoding="utf-8") for name in {m[0] for m in MUTANTS}}
    for name, _, mark, old, new, why in MUTANTS:             # 動かす前に、全部の一覧が今のソースと合うかを見る
        broken(texts[name], mark, old, new, f"{name}：{why}")
    if "--list" in sys.argv:
        print(*(f"{s}\t{m[0]}\t{m[5]}" for s, m in jobs), f"{len(jobs)} 種類", sep="\n")
        return 0
    T.build_cart()
    T.build_disc()
    free = queue.Queue()                                     # 同時に動かす数だけの、ソースの写し。書き込みを減らすため、使い回す
    for n in range(T.JOBS):
        folder = WORK / str(n)
        shutil.rmtree(folder, ignore_errors=True)
        folder.mkdir(parents=True)
        for f in SOURCE.iterdir():
            if f.suffix in (".s", ".py", ".dat", ".sh") or f.name == "kana.txt":
                shutil.copy(f, folder)
        free.put(folder)

    base = {}                                                # 壊していない版の BIOS の中身

    def run(system, mutant):
        """1 つ壊して組み立て、テストにかける。(結果の種類, 不合格の (場面, 名前) の一覧) を返す（既知の不具合は除く）。mutant が None なら、壊さない。"""
        folder = free.get()
        try:
            if mutant:
                name, _, mark, old, new, why = mutant
                (folder / name).write_text(broken(texts[name], mark, old, new, why), encoding="utf-8", newline="\n")
            if (folder / "out").exists():
                shutil.rmtree(folder / "out")               # 前の版が残っていると、組み立ての失敗に気付けない
            T.linux("sh", SCRIPT[system], cwd=folder)
            made = [(folder / "out" / f).read_bytes() for f in T.FILES[system][1]]
            if not mutant:
                base[system] = made
            elif made == base[system]:
                raise RuntimeError(f"壊した版の BIOS が、元の版と同じです：{name}：{why}")
            def test():
                return sorted(b[:2] for b in T.judge(T.run_system(system, folder / "out", f"mutant{folder.name}"))[0] if not T.is_known(b))
            bad = test()
            if any("error" in n for _, n in bad):
                return "★テスト異常", bad
            stopped = any(n in ("done", "crash") for _, n in bad)
            if mutant and bad and (stopped or len(bad) <= 2) and test() != bad:
                return "★不安定", bad
            return "止まった" if stopped else "気付いた" if bad else "★見落とし", bad
        finally:
            if mutant:                                       # 次の人のために、元へ戻す
                (folder / name).write_text(texts[name], encoding="utf-8", newline="\n")
            free.put(folder)

    with ThreadPoolExecutor(T.JOBS) as pool:
        systems = sorted({s for s, _ in jobs})
        for system, (_, bad) in zip(systems, pool.map(lambda s: run(s, None), systems)):
            print(f"{system}：壊していない版の不合格 {len(bad)}", *bad, flush=True)
            if bad:
                sys.exit("壊していない版が不合格なので、止めます。先に run_tests.py で調べてください")
        kinds, finders = Counter(), Counter()
        for (system, m), (kind, bad) in zip(jobs, pool.map(lambda j: run(*j), jobs)):
            finders.update((system, b) for b in bad)
            kinds[kind] += 1
            print(f"{kind}\t{system}\t{m[0]}\t{m[5]}\t{len(bad)}\t{' '.join(n for _, n in bad[:6])}", flush=True)
    print(f"\n壊した版 {len(jobs)}：", *(f"{k} {n}" for k, n in kinds.items()))
    if not words:                                            # 1 度も役に立たなかったテストも、念のために出す
        idle = [f"{s}:{n}" for s in systems for scene, *_ in T.SCENES[s] for n in T.EXPECT[scene] if not finders[s, (scene, n)]]
        print(f"どの壊し方でも不合格にならなかった項目 {len(idle)}：", *idle)
    return 1 if any("★" in k for k in kinds) else 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
