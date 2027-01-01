/* ネオジオMVS（業務用）の互換BIOSの本体（68000）。公開されているBIOSの呼び出しを、独自のコードで実装した物。 */
    .cpu 68000
    .text
    /* 番地はSNKの開発資料とNeoGeo Development Wikiのメモリーマップに従う。 */
    .equ STACK,0x10f300             /* ゲームへ渡す時のスタック */
    .equ BSTACK,0x10fb00            /* BIOSが保存データを読み書きする間のスタック。ゲームの保存領域は$10F2FFまで使えるため分ける */
    .equ LSPCMODE,0x3c0006          /* タイマー割り込みの許可と、自動アニメーションの速さ */
    .equ WD,0x300001
    .equ IRQACK,0x3c000c
    .equ VADDR,0x3c0000
    .equ VDATA,0x3c0002
    .equ VSTEP,0x3c0004
    .equ BG,0x401ffe
    /* このBIOSだけが使う変数は$10FB00から、スタック（BSTACK）はその手前に置く。
       MAMEで277セットを動かして記録した時、$10F628〜$10FBFFにはどのゲームも書き込まなかった。
       ほかの場所は、pnyaaなどが初期化で消したり、rbff2などのロゴの処理が作業用に使ったりするので、
       クレジットなどが書き換わる。 */
    .equ STATE,0x10fb00
    .equ REQ,0x10fdae
    .equ MODE,0x10fdaf
    .equ STAT,0x10fdac
    .equ FRAME,0x10fe88
    .equ V_CREDIT,0x10fb01          /* 1P のクレジット（0〜99。本物と同じく、10進数の1桁を4ビットで表すBCD） */
    .equ V_CREDIT2,0x10fb07         /* 2P のクレジット（同じ形）。日本版は 2 人とも V_CREDIT を使うので、ここは 0 のまま（shared_credit） */
    .equ COIN_LAST,0x10fb02         /* 前のフレームの $320001 の下位 3 ビット（0＝入っている） */
    .equ FLAGS,0x10fdb4
    .equ BK_BLOCK,0x10fb0a          /* 今のゲームが使うバックアップRAMのブロック番号（0〜7）。2バイト使うので、$10FB0Bには何も置かない */
    .equ DEMO_END,0x10fb04          /* 1＝デモ終了をゲームへ知らせるのを待っている */
    .equ START_SKIP,0x10fb05        /* 開始を認められた後、問い合わせを休む残りフレーム数 */
    .equ COIN_CALLS,0x10fb08        /* ゲームのコイン音の処理（COIN_SOUND）を、あと何回呼ぶか */
    .equ SERVICE,0x10fb0c           /* テストボタンで起動し直した印（4 バイト）。reset が読んで消す */
    .equ SERVICE_SIGN,0x54455354    /* その値。電源を入れた直後の RAM と重ならない値なら何でもよい */
    .equ TEST_LAST,0x10fb10         /* 1＝テストボタンが離れているのを見た後 */
    .equ COIN_PART,0xd00024         /* 1P・2P の、まだクレジットになっていないコインの数（1 バイトずつ）。本物と同じ場所で、起動時に消す */
    .equ BK_FIRST,0xd0000e          /* ブロックごとに 1 ビット。1＝設定画面で登録だけして、ゲームに初回の準備（要求0）をまださせていない。
                                       本物が使わない番地で、前の版の保存データでは 0 */
    .equ CARD_BUSY,0x10fb11         /* 0 以外＝メモリーカードの処理の途中 */
    .equ DIP_PTR,0x10fb14           /* 使っているソフトディップの欄の番地。0＝設定の無いゲーム */
    .equ TEST_IN,0x300081           /* ビット 7＝テストボタン（0＝押している） */
    .equ DIPSW,0x300001             /* 読むと、基板のディップスイッチ（0＝入）。書くと監視タイマーの更新（WD と同じ番地） */
    .equ PORT_OUT,0x380001          /* コントローラー端子の出力。値で、麻雀パネルの列や、パドルと十字キーのどちらを読むかを選ぶ */
    .equ PAD_MAHJONG,3              /* コントローラーの種別：麻雀パネル */
    .equ DEC1,0x10fdb0
    .long STACK, 0xc00402
    .rept 23
    .long fault
    .endr
    .long bios_irq1,bios_irq2,bios_irq3
    .rept 36
    .long fault
    .endr

    .macro ABS_JMP target
      .word 0x4ef9
      .long \target
    .endm
    /* ゲームが決められた番地から呼ぶための入口表。本体の処理は0xC11000から。 */
    .org 0x400,0xff
    .byte 0x80                      /* 基板の種類：業務用（MVS） */
region:
    .byte 1                         /* 国：1＝米国、0＝日本。作業RAMの$10FD83に入れる。build.sh は、組み立てた後にこの 1 バイトだけを 0 に替えて、
                                       日本版（vs-bios.rom）を作る。中のプログラムは、ここを読んで動きを変える */
    .rept 9
    ABS_JMP reset
    .endr
    .org 0x438,0xff
    ABS_JMP bios_irq1
    ABS_JMP bios_irq2
    ABS_JMP sys_return
    ABS_JMP sys_io
    ABS_JMP credit_check
    ABS_JMP credit_down
    ABS_JMP calendar
    ABS_JMP nothing
    ABS_JMP mvs_card        /* メモリーカード */
    ABS_JMP mvs_card_error
    ABS_JMP howto           /* 遊び方の説明の画面 */
    ABS_JMP reset
    .rept 11
    ABS_JMP nothing
    .endr
    .org 0x4c2,0xff
    ABS_JMP fix_clear
    ABS_JMP sprites_clear
    ABS_JMP mess_out
    ABS_JMP controller_setup
    ABS_JMP nothing

    .org 0x500,0xff
    /* $C11000 まで空ける。.org で一度に 32 KiB より先へ進めると、GNU as が、後ろの分岐の表（.word 番地-番地）を
       遠すぎると誤って判断し、余計な命令を足す。大きさを固定の数で書くと起きない。 */
    .fill 0x11000-0x500,1,0xff

/* 処理は、全部ここから後ろに置く。$C00500〜$C01FFF と $C04300〜$C10FFF は、本物と同じ空き（$FF）のままにする。
   表の範囲を越えた所まで読むゲームがあり（ティンクルスタースプライツは $C04300、ワールドヒーローズは $C04200〜$C081FF）、
   そこにプログラムを置くと、動きの速さなどが本物と変わる。 */
/* ゲームのPLAYER_STARTを呼ぶだけの処理。request_startから呼ぶ。壊すレジスターはゲームしだい。
   2020bb・2020bbaは、スタックに積まれた戻り先が$C11000〜$C11FFF（本物のBIOSの中で、ここを呼ぶ処理がある範囲）に
   無いと、開始の承認を取り消す（ゲームは始まるが、クレジットが減らない）。そのため、この番地に置く。
   本物と同じく、D0 に始めたい人（$10FDB4 と同じ値。上位は 0）、A5 に $10F300 を入れて呼ぶ。A5 は、呼び出し元が後で戻す。 */
ask_game:
    move.b FLAGS,%d0        /* 上位は、呼ぶ前に clear_data_regs が 0 にしている */
    lea STACK,%a5
    jsr 0x128
    rts

/* 電源投入時に呼ばれる。入力はなし。基板・作業RAM・入力を整え、使えるカートリッジの処理へ渡す。戻らない。 */
reset:
    move.w #0x2700,%sr
    movea.l #STACK,%sp
    move.b #0,WD
    move.b #0,0x3a0003    /* 基板側の例外ベクター */
    move.b #0,0x3a000b    /* 基板側の文字面 */
    move.b #0,0x3a0001    /* 影を消す */
    move.b #0,0x3a000d    /* バックアップRAMを普段は書き込み禁止にする */
    move.b #0,0x3a0015    /* メモリーカードも */
    move.b #0,0x3a0007
    move.b #0,0x3a000f    /* 色テーブルのバンク0を選ぶ */
    move.b #0,0x380021  /* 1 番のスロットのカートリッジを選ぶ */
    move.b #0,0x380065  /* コイン投入口1を有効にする */
    move.b #0,0x380067  /* コイン投入口2を有効にする */
    move.w #0x4000,LSPCMODE
    move.w #7,IRQACK
    bsr.w fix_clear
    bsr.w sprites_clear
    move.l SERVICE,%d7              /* テストボタンの印。消す前に控える */
    lea 0x10f300,%a0
    move.w #831,%d0
1:  clr.l (%a0)+
    move.b #0,WD
    dbra %d0,1b
    /* 色テーブルを2つとも0（黒）にする。背景色を自分で書かないゲームは、ここで決めた色のまま表示される。 */
    move.b #0,0x3a001f      /* バンク1 */
    bsr.w palette_clear
    move.b #0,0x3a000f      /* バンク0。ゲームへはこちらを選んだまま渡す */
    bsr.w palette_clear
    /* 公開仕様のカートリッジ識別欄と、ゲーム側のUSER入口を確認する。 */
    cmpi.l #0x4e454f2d,0x100
    bne.w idle
    /* 識別欄はNEO-GEOの7バイトまで。次の1バイトは判定に入れない。 */
    cmpi.w #0x4745,0x104
    bne.w idle
    cmpi.b #0x4f,0x106
    bne.w idle
    /* 68000で使われる3種類のJMPから行き先を求める。番地を確かめた後、公開のUSER入口0x122へ進む。 */
    move.w 0x122,%d0
    cmpi.w #0x4ef9,%d0
    beq.s user_long
    cmpi.w #0x4ef8,%d0
    beq.s user_short
    cmpi.w #0x4efa,%d0
    bne.w idle
    move.w 0x124,%d0
    ext.l %d0
    addi.l #0x124,%d0
    bra.s user_validate
user_short:
    move.w 0x124,%d0
    ext.l %d0
    bra.s user_validate
user_long:
    move.l 0x124,%d0
user_validate:
    btst #0,%d0
    bne.w idle
    /* 入口は、例外ベクター（0x7Fまで）の後ろなら受け付ける。cthd2003は0xA0に置いている。拡張領域も受け付ける。 */
    cmpi.l #0x80,%d0
    blo.w idle
    cmpi.l #0xfffff,%d0
    bls.s user_valid
    cmpi.l #0x200000,%d0
    blo.w idle
    cmpi.l #0x2fefff,%d0
    bhi.w idle
user_valid:

    move.b #0x80,0x10fd82
    move.b region,0x10fd83
    move.b #1,STATE
    move.l #0x10ff00,0x10fdbe /* 表示命令の未登録位置 */
    bsr.w controller_setup
    bsr.w calendar
    bsr.w load_soft_dips
    move.b 0x320001,%d0
    andi.b #7,%d0
    move.b %d0,COIN_LAST
    bsr.w mirror_credit
    bsr.w sound_prepare
    /* ディップスイッチ 1（SETTING MODE）が入っているか、テストボタンで起動し直した時は、設定画面へ */
    btst #0,DIPSW
    beq.s 1f
    cmpi.l #SERVICE_SIGN,%d7
    bne.s 2f
1:  movea.l #BSTACK,%sp
    bsr.w backup_check
    bsr.w book_open
    tst.b %d0
    beq.s 4f
    bsr.w backup_load       /* 古い版が全部0で保存した設定を、初期値に直しておく。保存領域もRAMへ写るが、設定画面は使わない */
    bra.s 3f
4:  bsr.w bk_first          /* 今登録したばかり：次にゲームを始める時に、要求0を渡す印を付ける */
    bset %d2,(%a0)
    move.b #0,0x3a000d
3:  jmp settings
2:  move.b #0,0x3a001b    /* ゲーム側の文字と音源へ切り替える */
    bsr.w sound_init
    move.b #0,0x3a0013    /* ゲーム側の例外ベクターを選ぶ */
    movea.l #BSTACK,%sp
    bsr.w backup_check
    bsr.w book_open         /* 集計の表を、今日の日付で使えるようにする */
    tst.b %d0
    bne.w return_registered
new_game:                   /* 要求0：ゲームに、ハイスコアなどの保存領域の初期値を作ってもらう */
    bsr.w bk_first          /* 渡す前に印を消す。pulstar・samsho3・ssidekiは、要求0の途中で監視タイマーが切れて起動し直しになる
                               （本物のBIOSでも同じ）。もう1度要求0を渡すと、いつまでも繰り返して始まらない */
    bclr %d2,(%a0)
    move.b #0,0x3a000d
    bsr.w demo_sound
    move.b #0,REQ
    move.b #0,MODE
    move.b #0x80,0x10fd80
    bra.w enter_user
return_registered:
    bsr.w backup_load
    bsr.w demo_sound
    bsr.w bk_first
    move.b #0,0x3a000d
    btst %d2,(%a0)
    bne.s new_game          /* 初めての起動で設定画面に入り、ゲームが1度も動いていない */
    bra.w return_go

/* 起動時に呼ばれる。筐体の設定で「デモの音なし」なら、$D00046 を自分で見ないゲーム（番号 5 のマジシャンロード）の設定を「音なし」にする。
   ほかのゲームは $D00046 を自分で見る。本物も、このゲームだけをこうしている。レジスターは変えない。 */
demo_sound:
    cmpi.w #5,0x108
    bne.s 1f
    tst.b 0xd00046
    beq.s 1f
    move.b #1,0x10fd8a
1:  rts

/* ゲームが処理を返す時に呼ばれる。入力はRAM上のクレジット。デモか開始画面を指定してゲームへ戻す。 */
sys_return:
    move.w #0x2700,%sr
    movea.l #BSTACK,%sp
    move.b #0,0x3a0015      /* カードの処理の途中でゲームが戻ってきた時のために、カードを書き込み禁止にする */
    move.b #0,0x3a0007
    clr.b CARD_BUSY
    bsr.w backup_save
    bsr.w book_return       /* 遊んだ秒数を、集計の表に足す */
    /* MESS_OUTの途中か、ゲームが行列を書いている途中で割り込みから来た時は、BUSYを消す人がいなくなるので、ここで空にする。 */
    tst.b 0x10fdc2
    beq.s return_go
    move.l #0x10ff00,0x10fdbe
    clr.b 0x10fdc2
return_go:
    move.b #0,WD
    bsr.w wait_vblank
    bsr.w palette_clear     /* 前の場面の色・文字・スプライトを消してから渡す（本物も、ゲームから戻るたびに消している） */
    bsr.w fix_clear
    bsr.w sprites_clear
    bsr.w wait_vblank       /* 消すのに約半フレームかかる。フレームの途中で渡すと、b2b が準備の途中で割り込みを受けて止まる */
    clr.l 0x10fdb6          /* 4 人分の状態を「プレイしていない」に戻す。デモの中でプレイ中にするゲーム（zedblade）は、
                               残っているとスタートを受け付けない */
    move.b #2,STATE
    move.b #2,REQ
    move.b V_CREDIT,%d0
    or.b V_CREDIT2,%d0
    beq.s 1f
    tst.b 0xd00043          /* 1＝強制スタート無し。本物と同じく、クレジットがあってもデモを続け、スタートを押した時に始める */
    bne.s 1f
    move.b #3,REQ
    move.w 0xd00044,0x10fdda /* 開始画面の残り時間：秒（BCD）と、1秒の中のフレーム数59 */
1:  clr.b DEMO_END
    move.b #1,MODE
    /* $10FD80のビット7は、垂直帰線をゲームが受け持つ時に1。本物は、要求2と3を渡す時に$10FD80を$82、$10FD81を2にする
       （動きを記録した値。下位の2は、デモと開始画面の段階を表すと見られる）。
       kf10thepは、片方だけを直しても題名の絵が変わらず、両方を本物に合わせると同じ絵になった。 */
    move.w #0x8202,0x10fd80
    bra.w enter_user        /* 割り込みは止めたまま渡す。許可する時機はゲームが決める */

/* ゲームのUSER入口へ進む。D0はREQの値、ほかのデータレジスターは0にする。
   ゲームの中のスロットを数える処理は、D6の下位8ビットだけに数を入れて16ビットで数えるので、
   上位に前の値が残っていると、無いスロットまで選び続ける。A5はBIOSの作業RAMの先頭（$10F300）。 */
enter_user:
    move.w #0x4000,LSPCMODE /* 前の処理が使ったタイマー割り込みを止める */
    move.w #7,IRQACK
    bsr.s clear_data_regs
    movea.l #STACK,%sp      /* 保存領域を壊さないように、最後のサブルーチン呼び出しの後で切り替える */
    move.b REQ,%d0
    lea 0x10f300,%a5
    /* 餓狼伝説は、A4 を決めないうちに clr.b $1F(a4) を行う。前の処理の値が残っていると、ゲームの作業 RAM が変わるので、
       A4 には BIOS の ROM の中の番地を入れておく。(a4) からの差で届く範囲（前後 32 KiB）も、全部 ROM の中。
       本物も、デモへ渡す時の A4 は、作業 RAM の外を指す（MVS・AES・CD で測った）。 */
    lea 0xc10000,%a4
    jmp 0x122
/* ゲームへ戻す前に呼ばれる。次の垂直帰線（1フレームの区切り）まで待つ。D0〜A6は変えない。
   待つ間だけBIOSの例外ベクターを使い、$10FD80のビット7を0にして、割り込みの中からゲームの処理を呼ばないようにする。
   終わったら、割り込みを止め、ゲームの例外ベクターに戻す。$10FD80のビット7は0のままなので、呼んだ側が必要な値を入れる。 */
wait_vblank:
    move.w #0x2700,%sr
    move.b #0,0x3a0003
    bclr #7,0x10fd80
    move.b #1,0x10fe8c      /* bios_irq1が、垂直帰線の処理の最後に0へ戻す */
    move.w #7,IRQACK
    move.w #0x2000,%sr
1:  tst.b 0x10fe8c
    bne.s 1b
    move.w #0x2700,%sr
    move.b #0,0x3a0013
    rts
/* ゲームの処理を呼ぶ直前に呼ばれる。D0〜D7を0にする。下位8ビットだけに値を入れて16ビットで使うゲームがあるため。 */
clear_data_regs:
    moveq #0,%d0
    moveq #0,%d1
    moveq #0,%d2
    moveq #0,%d3
    moveq #0,%d4
    moveq #0,%d5
    moveq #0,%d6
    moveq #0,%d7
    rts

/* 起動時に呼ばれる。今のゲーム（見出しの$108の番号）を、バックアップRAMの登録表から探す。
   登録表は$D00124から8組の{ゲームの番号, ブロックの番号}で、空きはブロックの番号が$FFFF。
   登録済みならD0=1、新しく登録したならD0=0を返し、使うブロックの番号をBK_BLOCKに入れる。 */
backup_check:
    move.b #0,0x3a001d
    lea bk_sign(%pc),%a0
    lea 0xd00010,%a1
    moveq #3,%d1
1:  cmpm.l (%a0)+,(%a1)+
    dbne %d1,1b
    beq.s 2f
    bsr.w bk_format                 /* 印が無い：初めて使うか、中身が壊れている */
2:  clr.w COIN_PART                 /* 半端のコインは、起動のたびに消す（本物と同じ） */
    move.w 0x108,%d0
    lea 0xd00124,%a0
    moveq #7,%d1
3:  move.w (%a0)+,%d3
    move.w (%a0)+,%d2
    cmp.w %d0,%d3
    bne.s 4f
    cmpi.w #8,%d2
    blo.s bk_found
4:  dbra %d1,3b
    /* 登録が無い。使われているブロックをD4のビットに、最初の空きの組の番地をA1に集める。 */
    moveq #0,%d4
    suba.l %a1,%a1
    lea 0xd00124,%a0
    moveq #7,%d1
5:  move.w 2(%a0),%d2
    cmpi.w #8,%d2
    bhs.s 6f
    bset %d2,%d4
    bra.s 7f
6:  move.l %a1,%d3
    bne.s 7f
    movea.l %a0,%a1
7:  addq.l #4,%a0
    dbra %d1,5b
    move.l %a1,%d3
    bne.s 8f
    lea 0xd00140,%a1                /* 8組とも埋まっている：最後の組を今のゲームに使う */
    move.w 2(%a1),%d2
    bclr %d2,%d4
8:  moveq #0,%d2                    /* 使われていないブロックの中で、いちばん小さい番号を選ぶ */
9:  btst %d2,%d4
    beq.s 1f
    addq.w #1,%d2
    bra.s 9b
1:  move.w %d0,(%a1)+
    move.w %d2,(%a1)
    move.w %d2,BK_BLOCK
    bsr.s bk_data                   /* 前のゲームのデータが残っている事があるので、ブロックを消す */
    move.w #0x3ff,%d1
2:  clr.l (%a1)+
    move.b #0,WD
    dbra %d1,2b
    bsr.s bk_dips
    lea 0x10fd84,%a0
    moveq #3,%d1
3:  move.l (%a0)+,(%a1)+
    dbra %d1,3b
    moveq #0,%d0
    bra.s bk_end
bk_found:
    move.w %d2,BK_BLOCK
    moveq #1,%d0
bk_end:
    move.b #0,0x3a000d
    rts
/* A1に、今のゲームのデータの番地（$D00320から$1000ごと）を返す。D2を壊す。 */
bk_data:
    move.w BK_BLOCK,%d2
    andi.w #7,%d2
    lsl.w #8,%d2
    lsl.w #4,%d2
    lea 0xd00320,%a1
    adda.w %d2,%a1
    rts
/* A1に、今のゲームのソフトディップの番地（$D00220から16バイトごと）を返す。D2を壊す。 */
bk_dips:
    move.w BK_BLOCK,%d2
    andi.w #7,%d2
    lsl.w #4,%d2
    lea 0xd00220,%a1
    adda.w %d2,%a1
    rts
/* 今のゲームの、BK_FIRSTの印の場所を返す：A0＝番地、D2＝ビットの番号。書き込みを許可したまま戻るので、呼んだ側が禁止へ戻す。 */
bk_first:
    move.w BK_BLOCK,%d2
    andi.w #7,%d2
    lea BK_FIRST,%a0
    move.b #0,0x3a001d
    rts
/* バックアップRAMを全部消し、印・空の登録表・筐体の設定の初期値を書く。書き込みは呼び出し元が許可しておく。 */
bk_format:
    lea 0xd00000,%a1
    move.w #0x3fff,%d1
2:  clr.l (%a1)+
    move.b #0,WD
    dbra %d1,2b
    lea bk_sign(%pc),%a0
    lea 0xd00010,%a1
    moveq #3,%d1
3:  move.l (%a0)+,(%a1)+
    dbra %d1,3b
    lea 0xd00124,%a1
    moveq #7,%d1
4:  move.l #0x0000ffff,(%a1)+
    dbra %d1,4b
    /* 筐体の設定の初期値（公開資料の$D0003A〜$D00047）。コイン1枚で1クレジット、強制スタート30秒、1スロットの基板（値は2） */
    lea bk_cabinet(%pc),%a0
    lea 0xd0003a,%a1
    moveq #6,%d1
6:  move.w (%a0)+,(%a1)+
    dbra %d1,6b
    move.b #35,0xd00122     /* 集計の今日の行（BK_ROW）。この後のbook_openが1つ進めて、0番から使い始める */
    rts
bk_cabinet:
    .byte 0x01,0x01,0x01,0x02   /* 始める時の枚数・クレジット（1P・2P共通）と、本物の欧州版がコイン2に使う枚数・クレジット（ここでは使わない） */
    .byte 0x01,0x01,0x01,0x03   /* コンティニューの枚数・クレジットと、使っていない2つ（本物の値を記録した物） */
    .byte 0x00,0x00,0x30,0x3b   /* ゲーム選択・強制スタート有効・30秒・フレーム */
    .byte 0x00,0x02             /* デモの音あり・スロットの数 */
bk_sign:
    .ascii "BACKUP RAM OK !"
    .byte 0x80
/* ゲームの保存領域（見出しの$10Eが番地、$112が大きさ）の範囲を調べる。A0=番地、D1=大きさ。使えない時はD1=0。 */
backup_area:
    moveq #0,%d1
    move.l 0x10e,%d0
    cmpi.l #0x100000,%d0
    blo.s 1f
    cmpi.l #0x10f300,%d0
    bhs.s 1f
    movea.l %d0,%a0
    move.w 0x112,%d1
    cmpi.l #0x1000,%d1
    bhi.s 2f
    add.l %d1,%d0
    cmpi.l #0x10f300,%d0
    bls.s 1f
2:  moveq #0,%d1
1:  rts
/* バックアップRAMから、ゲームの設定と保存領域を戻す。D0〜D2・A0・A1を壊す。
   設定が全部0なら、戻さずに、カートリッジから読んだ初期値を書き直す。v1.1までの版は、設定を$200より前に置いている
   ゲーム（lresort・samsho4kなど）で全部0を保存していたので、そのままでは、BIOSを新しくしても残機などが0になる。 */
backup_load:
    bsr.w bk_dips
    lea 0x10fd84,%a0
    move.l (%a1),%d0
    or.l 4(%a1),%d0
    or.l 8(%a1),%d0
    or.l 12(%a1),%d0
    bne.s 1f
    exg %a0,%a1             /* 書く向きを逆にする */
    move.b #0,0x3a001d
1:  moveq #3,%d1
2:  move.l (%a1)+,(%a0)+
    dbra %d1,2b
    move.b #0,0x3a000d
    bsr.s backup_area
    bsr.w bk_data
    bra.s 3f
2:  move.b (%a1)+,(%a0)+
    subq.l #1,%d1
3:  tst.l %d1
    bne.s 2b
    rts
/* ゲームの保存領域をバックアップRAMへ書く。 */
backup_save:
    move.b #0,0x3a001d
    bsr.w backup_area
    bsr.w bk_data
    bra.s 3f
2:  move.b (%a0)+,(%a1)+
    move.b #0,WD
    subq.l #1,%d1
3:  tst.l %d1
    bne.s 2b
    move.b #0,0x3a000d
    rts

/* 有効なカートリッジがない時と異常時に入る。何も返さず、監視タイマーだけを更新して待つ。 */
idle:
    move.w #0x50bc,BG       /* 水色：カートリッジを認識できなかった印 */
idle_loop:
    move.b #0,WD
    bra.s idle_loop
/* 未処理の例外から呼ばれる。割り込みを止め、背景色を変えて待機に入る。 */
fault:
    move.w #0x2700,%sr
    move.b #0,0x3a0003
    move.b #0,0x3a000f
    move.w #0x4f00,BG       /* 赤：例外が起きた印 */
    bra.s idle_loop

/* 垂直帰線割り込みから呼ばれる。表示命令と入力を処理し、割り込んだ場所へ戻る。 */
bios_irq1:
    move.w #4,IRQACK
    tst.b 0x10fee3
    bne.s 9f
    bsr.w mess_out
9:  bsr.w sys_io
    clr.b 0x10fe8c          /* ゲームは、ここに1を書いて0に戻るのを待つ事で、次の垂直帰線を待つ */
    rte
/* 第2割り込み（タイマー）の入口。タイマー割り込みを止めてから要求を消し、割り込んだ場所へ戻る。 */
bios_irq2:
    move.w #0x4000,LSPCMODE
    move.w #2,IRQACK
    rte
/* 第3割り込みの入口。対応する要求を消し、割り込んだ場所へ戻る。 */
bios_irq3:
    move.w #1,IRQACK
    rte
/* 割り込みやゲームから呼ばれる。コントローラーと開始ボタンを読み、押した瞬間と保持状態を作業RAMへ記録する。レジスターは戻す。
   読む前に、端子の出力PORT_OUTで読む物を選ぶ（値と順番は、本物の動きを記録して調べた）：
   $1B＝ふつうの十字キーとボタン。パドル付きの筐体（popbounc）では、ビット0が1の時に十字キーとボタン、0の時にパドルが読める。
   $09・$12・$24＝麻雀パネルの A〜G・H〜N・ポン／チー／カン／ロン／リーチ の列。
   最後に0へ戻す。popbouncは、戻した後にゲームが自分でパドルを読む。 */
sys_io:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    lea PORT_OUT,%a2
    move.b #0x1b,(%a2)
    move.b 0x380000,%d6
    move.b 0x300000,%d0
    move.b 0x340000,%d7
    lea 0x10fd94,%a0
    cmpi.b #PAD_MAHJONG,(%a0)
    beq.s 1f
    bsr.w capture_pad
    move.l (%a0),0x10fee8   /* 同じ内容の写し（公開資料の新しい形式の入力） */
    move.w 4(%a0),0x10feec
    bra.s 2f
1:  bsr.w capture_mahjong
2:  lea 0x10fd9a,%a0
    move.b %d7,%d0
    bsr.w capture_pad
    move.l (%a0),0x10feee
    move.w 4(%a0),0x10fef2
    move.b #0,(%a2)
    /* 開始とセレクト。ビット0・1＝1P、2・3＝2P。STATには開始だけを、写しの$10FEDCには両方を入れる。 */
    not.b %d6
    andi.b #15,%d6
    move.b 0x10fedc,%d1
    move.b %d6,0x10fedc
    not.b %d1
    and.b %d6,%d1
    move.b %d1,0x10fedd
    andi.b #5,%d6
    move.b %d6,STAT
    andi.b #5,%d1
    move.b %d1,STAT+1
    addq.l #1,FRAME
    move.b #0,WD
    /* 毎フレーム、バックアップRAMを書き込み禁止へ戻す。kof95などは、この禁止で$D00100への書き込みが
       無効になる事を利用して、正規の基板かを調べている。 */
    move.b #0,0x3a000d
    cmpi.b #3,STATE         /* 設定画面では、コインもスタートも数えない */
    beq.s 3f
    btst #7,TEST_IN         /* テストボタン。離れているのを 1 度見てから押された時だけ（いつも 0 が読めるエミュレーターで、
                               設定画面から出られなくなるのを防ぐ） */
    beq.s 4f
    move.b #1,TEST_LAST
5:  bsr.w coin_and_start
    bsr.w book_tick         /* 集計のための時刻と秒数 */
3:  movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
4:  tst.b TEST_LAST
    beq.s 5b
    tst.b CARD_BUSY         /* カードに書いている途中なら、終わった後のフレームで設定画面へ進む */
    bne.s 5b
/* テストボタンが押された。ゲームは続けず、印を残して起動し直す。reset が基板を整えてから設定画面へ進む。 */
    move.w #0x2700,%sr
    movea.l #BSTACK,%sp
    bsr.w sound_prepare     /* 音の CPU を、ROM を切り替えてもよい状態にする */
    move.l #SERVICE_SIGN,SERVICE
    bra.w reset

/* 入力を読んだ後に毎フレーム呼ばれる。コインの変化と、1P・2Pのスタートを見て、必要ならクレジットを更新し、
   ゲームに開始を問い合わせる。レジスターは呼び出し元が保存する。 */
coin_and_start:
    /* 2人別々に数えていた途中で、ディップスイッチ2を切にした時：2Pの残りを、共通のクレジットに足す（上限は99）。
       そのままでは、2Pの残りが使えなくなる。共通で使っている間、V_CREDIT2はいつも0なので、ふだんは最初の1行だけで終わる。 */
    tst.b V_CREDIT2
    beq.s 1f
    bsr.w shared_credit
    beq.s 1f
    move.b V_CREDIT,%d0
    move.b V_CREDIT2,%d1
    andi.b #0xef,%ccr
    abcd %d1,%d0
    bcc.s 2f
    move.b #0x99,%d0
2:  move.b %d0,V_CREDIT
    clr.b V_CREDIT2
    bsr.w mirror_credit
1:
    /* $320001のビット0＝コイン1、1＝コイン2、2＝サービスコイン（どれも0の時に入っている）。
       前のフレームは1、今は0になったビットだけを、新しく入ったコインとして数える。
       本物の米国の設定と同じく、コイン1は1P、コイン2は2Pのクレジットを、筐体の設定の枚数と割合で増やす。
       サービスコインは、設定に関係なく両方を1増やす。
       日本版は、どのコインも、2人で使う1つのクレジットを増やす。たまったコインの枚数は、日本版でも投入口ごとに数える（本物と同じ）。 */
    move.b 0x320001,%d0
    andi.b #7,%d0
    move.b COIN_LAST,%d2
    move.b %d0,COIN_LAST
    not.b %d0
    and.b %d0,%d2
    beq.s 4f
    moveq #0,%d1
    btst #0,%d2             /* コイン1 */
    beq.s 1f
    bsr.w coin_in
1:  moveq #1,%d1
    btst #1,%d2             /* コイン2 */
    beq.s 1f
    bsr.w coin_in
1:  btst #2,%d2             /* サービスコイン。コイン1と同じフレームに入れば、本物と同じく両方を数える */
    beq.s 4f
    lea V_CREDIT,%a0
    bsr.w credit_up
    tst.b region            /* 日本版でディップスイッチ2が切なら、1つのクレジットを1だけ増やす */
    bne.s 1f
    btst #1,DIPSW
    bne.s 2f
1:  bsr.w credit_of_2p      /* 2人分の合計を1つのクレジットとして使う時は、ここで2つ目が増える */
    bsr.w credit_up
2:  moveq #2,%d1
    bsr.w book_coin
4:  tst.w COIN_PART         /* たまったコインを、2人分ともクレジットに変える。新しいコインが無いフレームでも、半端が残っていれば、
                               コンティニュー待ちになって料金が変わった時のために調べ直す（本物と同じ） */
    beq.s 1f
    lea V_CREDIT,%a0
    moveq #0,%d1
    bsr.w coin_credit
    bsr.w credit_of_2p
    moveq #1,%d1
    bsr.w coin_credit
    bra.s 3f
1:  tst.b %d2
    beq.w start_check
3:  bsr.w mirror_credit
    tst.b %d2
    beq.w start_check
    addq.b #1,COIN_CALLS    /* 同じフレームに何枚入っても、音は1回 */
    cmpi.b #3,REQ           /* 開始画面で待っている間のコインは、残り時間を初めに戻す（本物と同じ） */
    bne.s 1f
    cmpi.b #1,MODE
    bne.s 1f
    move.w 0xd00044,0x10fdda
1:  cmpi.b #2,REQ
    bne.s start_check
    cmpi.b #2,MODE          /* プレイ中のコインはデモ終了の扱いにしない */
    beq.s start_check
    tst.b 0xd00043          /* 強制スタート無しなら、デモを続ける */
    bne.s start_check
    /* 本物は、デモの途中でコインが入ると$10FD81を一時的に6にし、ゲームから戻った後に2へ戻す。
       この値を使うゲームは見つかっていないので、6は書かない。 */
    move.b #1,DEMO_END
start_check:
    /* $10FD80のビット7が0の間は、ゲームが初期化などのために割り込みをBIOSに任せている。
       この間にゲームの処理を呼ぶと、準備の出来ていない変数を使ってしまうので、待つ。 */
    btst #7,0x10fd80
    beq.w end_keys
    /* コインが入ったフレームの数だけ、1フレームに1回ずつ、ゲームのCOIN_SOUND（$134）を呼ぶ。
       $10FD81が2以上（ゲームに要求2か3を渡した後）で、開始を認めた直後でない時だけ。
       続けてDEMO_ENDやPLAYER_STARTを呼ぶ事があるので、アドレスレジスターは戻しておく。 */
    tst.b COIN_CALLS
    beq.s 1f
    tst.b START_SKIP
    bne.s 1f
    cmpi.b #2,0x10fd81
    blo.s 1f
    subq.b #1,COIN_CALLS
    movem.l %a0-%a6,-(%sp)
    bsr.w clear_data_regs
    jsr 0x134
    movem.l (%sp)+,%a0-%a6
1:  tst.b DEMO_END
    beq.s 1f
    tst.b CARD_BUSY         /* カードの処理の途中なら、次のフレームまで待つ。ここからは元の場所へ戻らず、書きかけのまま打ち切ってしまうため */
    bne.s 1f
    clr.b DEMO_END
    cmpi.b #2,MODE          /* 待っている間にプレイが始まった時は知らせない */
    beq.s 1f
    bsr.w clear_data_regs
    jsr 0x12e               /* ゲームへデモ終了を知らせる */
    bra.w sys_return        /* デモを抜けてMVSの開始画面へ進む */
1:  tst.b START_SKIP
    beq.s 2f
    subq.b #1,START_SKIP
    bra.w end_keys
2:
    /* 開始画面にいる間、残り時間を減らす。0になったら、ゲームが認めるまで毎フレーム、
       スタートを押した時と同じ問い合わせをする（公開資料の強制スタート）。 */
    cmpi.b #3,REQ
    bne.s start_button
    cmpi.b #1,MODE
    bne.s start_button
    tst.b 0x10fdda
    beq.s force_start
    subq.b #1,0x10fddb
    bcc.s start_button
    move.b #0x3b,0x10fddb
    move.b 0x10fdda,%d0
    moveq #1,%d1
    andi.b #0xef,%ccr       /* SBCDは桁借りの印も引くので、先に消す */
    sbcd %d1,%d0
    move.b %d0,0x10fdda
    bne.s start_button
force_start:                /* 時間切れ：クレジットのある人で始める。両方にあれば1P */
    moveq #5,%d0            /* このフレームでスタートが押されていれば、押した人を先にする（本物と同じ）。 */
    and.b STAT+1,%d0        /* ゲームが2Pだけの開始を断る時に、1Pのスタートまで効かなくなるのを防ぐ */
    bne.s start_button
    tst.w 0x10fdb6
    bne.w end_keys
    moveq #1,%d1
    tst.b V_CREDIT
    bne.w request_start
    tst.b region            /* 日本版は、2人ともクレジットが無ければ、時間が切れても何もしない（フリープレイでも。本物と同じ） */
    bne.s 1f
    tst.b V_CREDIT2
    beq.w end_keys
1:  moveq #2,%d1
    bra.s request_start     /* 2Pのクレジットも0なら、request_startが$10FDB4を0にするだけで終わる（フリープレイの時は2Pで問い合わせる） */
start_button:
    /* STAT+1は新しく押されたボタン。ビット0＝1Pのスタート、2＝2Pのスタート。
       D1に、ビット0＝1P、ビット1＝2Pの形（$10FDB4と同じ）で集める。 */
    moveq #1,%d1
    and.b STAT+1,%d1
    btst #2,STAT+1
    beq.s 1f
    addq.b #2,%d1
1:  tst.b %d1
    beq.w end_keys
    cmpi.b #2,MODE
    bne.s start_from_title
    /* プレイ中：もうプレイしている人（PLAYER_MODE＝1）のスタートは、ゲームの一時停止などに使われるので問い合わせない。
       それ以外（0＝未参加、2＝コンティニュー待ち、3＝ゲームオーバー）は、参加してよいかをゲームが決める。 */
    cmpi.b #1,0x10fdb6
    bne.s 1f
    bclr #0,%d1
1:  cmpi.b #1,0x10fdb7
    bne.s request_start
    bclr #1,%d1
    bra.s request_start
start_from_title:
    cmpi.b #3,REQ
    beq.s 1f
    tst.b 0xd00043          /* 強制スタート無しの時と、フリープレイの時は、開始画面へ進まないので、デモの途中でも始められる */
    bne.s 2f
    btst #6,DIPSW
    bne.w end_keys
2:
    cmpi.b #1,MODE
    bne.w end_keys
1:  tst.w 0x10fdb6          /* どちらかのPLAYER_MODEが0以外なら、開始を受け付けない */
    bne.w end_keys
/* D1の人（ビット0＝1P、1＝2P）が始めてよいかをゲームに問い合わせ、認められた人のクレジットを1ずつ引く。
   クレジットの無い人は、問い合わせる前に外す。フリープレイの時は、クレジットを見ないし、引かない。
   本物と同じく、ゲームがCREDIT_DOWNを呼んだかは見ないで、認められた後に引く。
   日本版は、クレジットが1つなので、人数の分だけあるかを見る。開始画面での2Pのスタートは「2人で始める」の意味で、2クレジット要る。
   足りなければ、1人分に減らさずに、問い合わせない（1クレジットで1P・2Pを同時に押しても始まらない。本物と同じ）。 */
request_start:
    bsr.w shared_credit
    beq.s 4f
    btst #1,%d1             /* 2P。プレイの途中（MODE＝2）なら、2Pだけが加わる */
    beq.s 3f
    cmpi.b #1,MODE
    bne.s 3f
    moveq #3,%d1
3:  btst #6,DIPSW
    beq.s 2f
    moveq #1,%d0            /* 要るクレジット：1人なら1、2人なら2 */
    cmpi.b #3,%d1
    bne.s 3f
    moveq #2,%d0
3:  cmp.b V_CREDIT,%d0
    bls.s 2f
    moveq #0,%d1
    bra.s 2f
4:  btst #6,DIPSW
    beq.s 2f
    tst.b V_CREDIT
    bne.s 1f
    bclr #0,%d1
1:  tst.b V_CREDIT2
    bne.s 2f
    bclr #1,%d1
2:  move.b %d1,FLAGS
    beq.w end_keys
    bsr.w clear_data_regs   /* flipshotは、D0の上位が0でないと開始を受け付けない */
    jsr ask_game            /* ゲームのPLAYER_START。認めない人のビットを、ゲームが$10FDB4から消す */
    moveq #3,%d1
    and.b FLAGS,%d1
    beq.w end_keys
    move.b #1,START_SKIP
    move.b #3,0x10fd81      /* 本物も、ゲームが開始を認めた後に3を書く（プレイ中の段階と見られる） */
    clr.w 0x10fdda          /* 開始を認めたら残り時間を0にする。sdodgebなどは、0になるのを待って始める */
    move.w %d1,%d4          /* 始めた人を、集計に1回ずつ足す（フリープレイでも数える。本物と同じ） */
    moveq #0,%d1
    btst #0,%d4
    beq.s 1f
    bsr.w book_play
1:  moveq #1,%d1
    btst #1,%d4
    beq.s 1f
    bsr.w book_play
1:  move.w %d4,%d1
    btst #6,DIPSW
    beq.w end_keys
    moveq #1,%d0
    btst #0,%d1
    beq.s 3f
    lea V_CREDIT,%a0
    bsr.w credit_use        /* 問い合わせの中でゲームが使い切っていたら、0のまま */
3:  btst #1,%d1
    beq.s 4f
    bsr.w credit_of_2p
    bsr.w credit_use
4:  bsr.w mirror_credit
end_keys:
    rts
/* 1Pと2Pが、同じ1つのクレジットを使うかを調べる。Z＝0なら共通、Z＝1なら別々。コインやスタートの処理と、設定画面から呼ぶ。レジスターは変えない。
   本物の日本版と同じ決め方：日本版（region＝0）で、ディップスイッチ2（EXTRA CHUTES）が切なら共通。入なら、見出しの$107（ゲームが
   使うBIOSの機能のバージョン）が$10以上のゲームだけ別々にする。それより古いゲームは、2人分の合計を共通で使う。米国版は、いつも別々。 */
shared_credit:
    tst.b region
    beq.s 1f
    cmp.w %d0,%d0           /* 米国版：Z＝1にする */
    rts
1:  btst #1,DIPSW           /* 切なら1が読めて、Z＝0になる */
    bne.s 2f
    cmpi.b #0x10,0x107
    blo.s 2f                /* より小さい時は、Z＝0のまま */
    cmp.w %d0,%d0
2:  rts
/* 2Pが使うクレジットの場所をA0に入れる。日本版は1Pと同じ場所。ほかのレジスターは変えない。 */
credit_of_2p:
    lea V_CREDIT,%a0
    bsr.s shared_credit
    bne.s 1f
    lea V_CREDIT2,%a0
1:  rts

/* コインが1枚入った。D1＝0なら1P、1なら2P。たまった枚数と集計に1を足す。coin_and_startから呼ぶ。D3・A1を壊す。 */
coin_in:
    lea COIN_PART,%a1
    adda.w %d1,%a1
    move.b #0,0x3a001d
    addq.b #1,(%a1)
    move.b #0,0x3a000d
    bra.w book_coin
/* たまったコインをクレジットに変える。D1＝0なら1P、1なら2P、A0＝その人のクレジットの場所。coin_and_startから呼ぶ。D0・D3〜D7・A1を壊す。
   筐体の設定の枚数がたまっている間、その枚数を引いて、決めた数のクレジットを増やす。コンティニュー待ち（PLAYER_MODE＝2）の人には、
   別の設定を使う（日本版には、コンティニューの設定が無い。いつも同じ枚数とクレジットを使う。本物と同じ）。
   設定が1〜9でない時（壊れたバックアップRAM）は1とみなす。 */
coin_credit:
    lea 0xd0003a,%a1
    tst.b region
    beq.s 1f
    lea 0x10fdb6,%a1
    cmpi.b #2,(%a1,%d1.w)
    lea 0xd0003a,%a1        /* leaはフラグを変えない */
    bne.s 1f
    addq.l #4,%a1           /* アドレスレジスターの足し算もフラグを変えない */
1:  move.b (%a1)+,%d4
    bsr.s coin_value
    move.w %d4,%d5          /* D5＝必要な枚数 */
    move.b (%a1),%d4
    bsr.s coin_value        /* D4＝増やすクレジット */
    lea COIN_PART,%a1
    adda.w %d1,%a1
    move.b (%a1),%d6        /* D6＝たまった枚数 */
2:  cmp.b %d5,%d6
    blo.s 4f                /* 足りない分は、次のコインまで残す */
    sub.b %d5,%d6
    move.w %d4,%d7
3:  bsr.s credit_up
    subq.w #1,%d7
    bne.s 3b
    bra.s 2b
4:  move.b #0,0x3a001d
    move.b %d6,(%a1)
    move.b #0,0x3a000d
    rts
/* D4の下位8ビットが1〜9でなければ1にする。結果は1語（ビット16から上は決まっていない）。 */
coin_value:
    andi.w #0xff,%d4
    beq.s 1f
    cmpi.w #9,%d4
    bls.s 2f
1:  moveq #1,%d4
2:  rts
/* A0の場所のクレジットを1増やす。上限は99。coin_and_startから呼ぶ。D0・D3を壊す。 */
credit_up:
    cmpi.b #0x99,(%a0)
    beq.s 1f
    move.b (%a0),%d0
    moveq #1,%d3
    andi.b #0xef,%ccr       /* ABCDは前の桁上がりも足すので、先に消す */
    abcd %d3,%d0
    move.b %d0,(%a0)
1:  rts
/* A0の場所のクレジットから、D0（BCD）を引く。足りない時は、米国版は何もしない。日本版は0にする（本物と同じ）。D3を壊す。 */
credit_use:
    move.b (%a0),%d3
    cmp.b %d0,%d3
    bhs.s 2f
    tst.b region
    bne.s 1f
    clr.b (%a0)
    rts
2:  andi.b #0xef,%ccr
    sbcd %d0,%d3
    move.b %d3,(%a0)
1:  rts
/* クレジット変更時に呼ばれる。バックアップRAMの2バイトだけを更新し、書き込み禁止へ戻す。 */
mirror_credit:
    /* バックアップRAMの$D00034（1Pのクレジット）と$D00035（2Pのクレジット）へ、残りを写す。ゲームはここを読んで表示する。 */
    move.b #0,0x3a001d
    move.b V_CREDIT,0xd00034
    move.b V_CREDIT2,0xd00035
    move.b #0,0x3a000d
    rts
    .include "capture_pad.s"
/* 麻雀パネルを読む。sys_ioから、A0＝1Pの記録（$10FD94）、A2＝PORT_OUTで呼ばれる。D0〜D2・A0・A1を壊す。
   記録の形（本物と同じ）：+1＝A〜G、+2＝H〜N、+3＝ポン・チー・カン・ロン・リーチ。押した瞬間は、12番地後ろの同じ並び（$10FDA1〜$10FDA3）。
   新しい形式の写し（$10FEE8〜）には、十字キーとボタンに置き換えた物を入れる。 */
capture_mahjong:
    lea mahjong_columns(%pc),%a1
    moveq #2,%d2
1:  addq.l #1,%a0
    move.b (%a1)+,(%a2)     /* 列を選んでから読む */
    move.b 0x300000,%d0
    not.b %d0
    move.b (%a0),%d1
    not.b %d1
    and.b %d0,%d1
    move.b %d0,(%a0)
    move.b %d1,12(%a0)
    dbra %d2,1b
    move.b #1,0x10fee8
    move.b 0x10fd95,%d0
    move.b 0x10fd96,%d1
    bsr.s mahjong_as_pad
    move.b %d0,0x10fee9
    move.b %d0,0x10feea
    move.b 0x10fda1,%d0
    move.b 0x10fda2,%d1
    bsr.s mahjong_as_pad
    move.b %d0,0x10feeb
    move.b %d0,0x10feec
    rts
/* D0＝A〜G、D1＝H〜N を、十字キーとボタンの形にしてD0に返す：A〜Dをボタン A〜D（ビット4〜7）、E〜Hを上下左右（ビット0〜3）へ。 */
mahjong_as_pad:
    andi.b #0x7f,%d0
    lsl.b #7,%d1            /* H（D1のビット0）を、Gの次のビット7へ */
    or.b %d1,%d0
    rol.b #4,%d0
    rts
mahjong_columns:
    .byte 0x09,0x12,0x24
    .even
/* 起動時とゲームから呼ばれる。コントローラーの種別を決める。
   ディップスイッチ3（ビット2）が入なら、1Pは麻雀パネル。それ以外は0（本物の業務用は、ふつうの十字キーとボタンでも0を入れる）。 */
controller_setup:
    clr.b 0x10fd94
    clr.b 0x10fd9a
    btst #2,DIPSW
    bne.s 1f
    move.b #PAD_MAHJONG,0x10fd94
1:  rts
/* ゲームが、クレジットが足りるかを確認する時に呼ぶ（CREDIT_CHECK）。$10FDB0＝1P、$10FDB1＝2P の使いたい数（BCD）。
   足りない人の数を0にして返す。フリープレイの時は、そのまま返す。3P・4P（$10FDB2・B3）は無いので0にする。
   日本版は、1つのクレジットから、1Pの分、残りから2Pの分の順に見る。開始画面で2Pの数だけが入っている時は、2人分として2倍で見る。
   足りない人がいたら、残りを0として続ける（本物と同じ）。 */
credit_check:
    movem.l %d0-%d1/%a0,-(%sp)
    btst #6,DIPSW
    beq.s 2f
    lea DEC1,%a0
    move.b V_CREDIT,%d0
    bsr.w shared_credit
    beq.s 4f
    move.b (%a0)+,%d1
    bne.s 3f
    cmpi.b #1,MODE
    bne.s 5f
    move.b (%a0),%d1
    andi.b #0xef,%ccr       /* ABCDは前の桁上がりも足すので、先に消す */
    abcd %d1,%d1            /* 50以上を2倍にすると100の位が消えるが、本物も同じ（1度に50も使うゲームは無い） */
    bra.s 6f
3:  subq.l #1,%a0
    bsr.s check_one
    addq.l #1,%a0
5:  move.b (%a0),%d1
6:  bsr.s check_one
    bra.s 2f
4:
    cmp.b (%a0),%d0
    bhs.s 1f
    clr.b (%a0)
1:  move.b V_CREDIT2,%d0
    cmp.b 1(%a0),%d0
    bhs.s 2f
    clr.b 1(%a0)
2:  clr.w DEC1+2
    movem.l (%sp)+,%d0-%d1/%a0
    rts
/* 残りのクレジットD0（BCD）から、使いたい数D1（BCD）を引く。足りなければ、D0とA0の場所を0にする。credit_checkから呼ぶ。 */
check_one:
    andi.b #0xef,%ccr
    sbcd %d1,%d0
    bcc.s 1f
    moveq #0,%d0
    clr.b (%a0)
1:  rts
/* ゲームが、クレジットを使う時に呼ぶ（CREDIT_DOWN）。$10FDB0・B1 の数（BCD）を、足りる人からだけ引き、数を0に戻す。
   フリープレイの時は引かない。 */
credit_down:
    move.w %sr,-(%sp)
    ori.w #0x700,%sr        /* 途中で垂直帰線の割り込みが入ると、バックアップRAMが書き込み禁止に戻り、コインの加算も消えるので止める */
    movem.l %d0-%d1/%d3/%a0,-(%sp)
    moveq #0,%d1            /* 数が0でない人を、集計に1回ずつ足す。クレジットが足りたかは見ない（本物と同じ） */
    tst.b DEC1
    beq.s 2f
    bsr.w book_play
2:  moveq #1,%d1
    tst.b DEC1+1
    beq.s 2f
    bsr.w book_play
2:
    btst #6,DIPSW
    beq.s 1f
    move.b DEC1,%d0
    lea V_CREDIT,%a0        /* 日本版は、2人とも同じクレジットから引く */
    bsr.w credit_use
    move.b DEC1+1,%d0
    bsr.w credit_of_2p
    bsr.w credit_use
    bsr.w mirror_credit
1:  clr.w DEC1
    movem.l (%sp)+,%d0-%d1/%d3/%a0
    move.w (%sp)+,%sr
/* 未実装または処理不要の入口。状態を変えずに戻る。 */
nothing:
    rts
/* 起動時に、音源のROMを切り替える前に呼ばれる。命令1を送り、音のCPUがRAMで待つ状態になって1を返すまで待つ。
   待たずに切り替えると、音のCPUが命令の途中で別のROMを読み、止まる事がある。待つ時間には上限がある。 */
sound_prepare:
    move.b #1,0x320000
    move.w #8191,%d1
1:  move.b #0,WD
    cmpi.b #1,0x320000
    dbeq %d1,1b
    rts
/* 起動時に呼ばれる。カートリッジ音源へ公開仕様の初期化命令3を送り、時間に上限を設けて応答を待つ。 */
sound_init:
    /* 公開の開発資料にあるとおり、ゲーム側へ渡す前にカートリッジ音源を初期化する。 */
    move.b #3,0x320000
    move.w #8191,%d1
1:  move.b #0,WD
    cmpi.b #3,0x320000
    dbeq %d1,1b
    rts
/* 起動時に呼ばれる。公開されたカートリッジ情報から使用可能な16項目の設定を選び、作業RAMへ入れる。 */
load_soft_dips:
    /* カートリッジの公開ヘッダーで、BIOSの国に合う欄（$116＝日本、$11A＝米国、$11E＝欧州）を優先し、使えなければほかの地域の設定を試す。
       選んだ欄の番地はDIP_PTRに残す（設定画面が使う）。 */
    movem.l 0x116,%d0-%d1   /* D0＝日本、D1＝米国 */
    tst.b region
    beq.s 1f
    exg %d0,%d1
1:  bsr.s validate_dip_ptr
    bcc.s dip_copy
    move.l %d1,%d0
    bsr.s validate_dip_ptr
    bcc.s dip_copy
    move.l 0x11e,%d0
    bsr.s validate_dip_ptr
    bcs.s dip_done
dip_copy:
    move.l %d0,DIP_PTR
    movea.l %d0,%a0
    lea 16(%a0),%a0
    lea 0x10fd84,%a1
    moveq #5,%d0
1:  move.b (%a0)+,(%a1)+
    dbra %d0,1b
    moveq #9,%d0
2:  move.b (%a0)+,%d1       /* 上位4ビット＝初期値、下位4ビット＝選べる数。初期値だけを、確かめずにそのまま入れる（本物と同じ） */
    lsr.b #4,%d1
    move.b %d1,(%a1)+
    dbra %d0,2b
dip_done:
    rts
/* 設定読み込みから呼ばれる。D0の先頭番地から32バイトが許可範囲ならC=0、範囲外ならC=1を返す。
   下限の$122は、設定の番地が3つ並ぶ欄（$116〜$121）のすぐ後ろ。lresort・samsho4kなどは、$200より前に設定を置いている。 */
validate_dip_ptr:
    cmpi.l #0x122,%d0
    blo.s 4f
    cmpi.l #0xfffe0,%d0
    bls.s 5f
    /* 公開の設定欄32バイトが、すでに見えているプログラム領域内に収まるか確認する。領域の切り替えは行わない。 */
    cmpi.l #0x200000,%d0
    blo.s 4f
    cmpi.l #0x2fefe0,%d0
    bhi.s 4f
5:  andi #0xfe,%ccr
    rts
4:  ori #1,%ccr
    rts
    .include "clock.s"
    .include "clear.s"
    .include "mess_out.s"           /* MESS_OUT（CD 版と共有） */
    .include "text16.s"             /* 縦 16 点の字（AES 版と共有） */
    .include "settings.s"           /* 設定画面 */
    .include "books.s"              /* コインとプレイの集計 */
    .include "hwtest.s"             /* ハードウェアテスト */
    /* メモリーカード（AES 版と共有）。2 KiB で、1 番地おきに 1 バイト。値の意味は card.s の頭 */
    .equ CARD,0x800000
    .equ CDIR,CARD+2*0x40
    .equ CFAT,CARD+2*0xc0
    .equ CFAT2,CARD+2*0x100
    .equ C_BYTES,2048
    .equ C_LAST,31
    .equ C_FIRST,5
    .equ C_FATS,64
    .equ C_KIND,0
    .equ C_RANGE,0x10
    .equ C_VER,0
    .equ CARD_LOCK,1
    .equ C_CMD,0x10fdc4             /* ゲームが決める物：命令・データの番地・大きさ・ゲームの番号・保存の番号。C_ANS に結果を返す */
    .equ C_ANS,0x10fdc6
    .equ C_PTR,0x10fdc8
    .equ C_SIZE,0x10fdcc
    .equ C_GAME,0x10fdce
    .equ C_SUB,0x10fdd0
    .include "card.s"
/* ゲームが呼ぶ（CARD）。結果などは card.s の card と同じ。カードが無い時は、スタックをほとんど使わずに $80 を返す
   （カードを使わないゲームの動きを変えないため）。処理の途中は CARD_BUSY を立て、テストボタンとデモの終了で打ち切られないようにする。 */
mvs_card:
    move.w %d0,-(%sp)
    move.b 0x380000,%d0             /* ビット 4・5＝カードが無い */
    andi.b #0x30,%d0
    beq.s 1f
    move.w (%sp)+,%d0
    move.b #0x80,C_ANS
    rts
1:  move.w (%sp)+,%d0
    move.b #1,CARD_BUSY
    bsr card
    clr.b CARD_BUSY
    rts
    .include "card_ask_mvs.s"       /* カードの失敗の後始末（mvs_card_error） */
    .include "howto.s"              /* 遊び方の説明の画面 */

    /* $2000〜$42FF は、組み立てた後に tables.py が表を入れる（角度・距離・正弦と、$4200 から乱数の表）。 */
    .org 0x20000,0xff
