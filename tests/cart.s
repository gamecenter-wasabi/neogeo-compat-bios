/* BIOS の機能のテストに使う、小さなプログラム（68000）。run_tests.py が組み立てて、MAME で BIOS と一緒に動かす。
   MVS・AES ではカートリッジ、CD（CD_DISC を定義した時）ではディスクの中のプログラムになる。市販のゲームのデータは使っていない。
   BIOS の関数を 1 つずつ呼び、返った値や、画面のメモリーの中身を「記録欄」に書く。正しいかどうかは、ここでは判断しない。
   正しい値は run_tests.py の表にあり、selftest.lua が記録欄を読んで渡す。
   ボタンやコインが要るテストは、selftest.lua が入力を動かし、CMD に番号を書いて、このプログラムに処理を頼む。 */
    .cpu 68000
    .text
    .equ WD,0x300001                /* 監視タイマー。更新し続けないと基板がリセットされる */
    .equ VADDR,0x3c0000
    .equ VDATA,0x3c0002
    .equ VSTEP,0x3c0004
    .equ IRQACK,0x3c000c
    /* ゲームと BIOS が共有する変数（公開資料の番地） */
    .equ SYSMODE,0x10fd80
    .equ REQ,0x10fdae
    .equ MODE,0x10fdaf
    .equ DEC1,0x10fdb0
    .equ FLAGS,0x10fdb4
    .equ PLAYERS,0x10fdb6
    .equ QUEUE_END,0x10fdbe
    .equ BUSY,0x10fdc2
    .equ QUEUE,0x10ff00
    /* このプログラムの変数。selftest.lua と run_tests.py も、同じ番地を使う */
    .equ MAGIC,0x101000             /* 起動してから変数を消した印 */
    .equ READY,0x101004             /* 1＝最初のテストが終わり、CMD を待っている */
    .equ CMD,0x101006               /* 頼まれた処理の番号。済んだら 0 に戻す */
    .equ FRAMES,0x101008            /* 垂直帰線の割り込みを、ゲームとして受けた回数 */
    .equ REQ_N,0x10100c             /* BIOS から渡された要求の回数と、その番号（最大 16 個） */
    .equ REQ_LOG,0x10100e
    .equ N_START,0x101020           /* PLAYER_START・DEMO_END・COIN_SOUND が呼ばれた回数 */
    .equ N_DEMO_END,0x101022
    .equ N_COIN,0x101024
    .equ START_BITS,0x101026        /* 最後の PLAYER_START の時の、始めたい人のビット */
    .equ ACCEPT,0x101028            /* 1＝開始を認める、0＝断る、2＝1P だけを認める */
    .equ N_PRESS,0x10102c           /* 1P の A が「押した瞬間」になったフレームの数 */
    .equ CARD_BAD,0x10102e          /* 成功するはずのカードの処理が、1 つでも失敗したら 0 以外 */
    .equ FAT_SAVE,0x107000          /* カードのつながりの表の控え */
    .equ REP_K,0x10102a             /* 自動連射の記録：A を押してからのフレーム数 */
    .equ REGS,0x101600              /* USER に渡されたレジスターの控え（D0〜D7） */
    .equ CRASH_AT,0x101620
    .equ ENTRY_A4,0x101630          /* USER に渡された A4 の控え */
    .equ START_D0,0x101634          /* 最後の PLAYER_START の時の D0・A5 */
    .equ START_A5,0x101638
    .equ HT_DONE,0x101640           /* 遊び方の説明（cmd_howto）から戻った回数と、戻った時の状態 */
    .equ HT_STATE,0x101642
    .equ HT_TEXT,0x101644
    .equ HT_FIX,0x101646
    .equ HT_REGS,0x101648
    .equ HT_SAVE,0x101650           /* 戻った時の D0〜A6（60 バイト） */
    .equ LOGS,0x101100              /* 記録欄。1 つ 4 バイト */
    .equ SAVE_AREA,0x104000         /* ハイスコアなどの保存領域。見出しの $10E で BIOS に知らせる */
    .equ SAVE_SIZE,0x40
    .equ CARD_BUF,0x105000
    .equ STACK,0x10f300
    /* 記録欄の番号。run_tests.py が、この「S_名前,番号」の行を読んで名前にする */
    .equ S_INIT_REGS,0
    .equ S_INIT_MODE,1
    .equ S_SOUND,2
    .equ S_COUNTRY,3
    .equ S_DIP0,4
    .equ S_DIP1,5
    .equ S_DIP2,6
    .equ S_DIP3,7
    .equ S_DEMO_REGS,8
    .equ S_DEMO_MODE,9
    .equ S_PAL,10
    .equ S_FIX_MID,11
    .equ S_SPR_Y,12
    .equ S_PLAYERS,13
    .equ S_SAVED,14
    .equ S_FC_D0,15
    .equ S_FC_D1,16
    .equ S_FC_A0,17
    .equ S_FC_20,18
    .equ S_FC_FF,19
    .equ S_FC_EDGE,20
    .equ S_SC_D0,21
    .equ S_SC_D1,22
    .equ S_SC_ZOOM,23
    .equ S_SC_Y,24
    .equ S_SC_X,25
    .equ S_SC_TILE,26
    .equ S_M_BYTES,27
    .equ S_M_FORMATS,28
    .equ S_M_REPEAT,29
    .equ S_M_CALL,30
    .equ S_M_TALL,31
    .equ S_M_KANA,32
    .equ S_M_QUEUE,33
    .equ S_M_BUSY,34
    .equ S_M_END,35
    .equ S_M_KEPT,36
    .equ S_M_REGS,37
    .equ S_SINE,38
    .equ S_SINE_TOP,39
    .equ S_ANGLE,40
    .equ S_DISTANCE,41
    .equ S_CAL0,42
    .equ S_CAL1,43
    .equ S_PAD_KIND,44
    .equ S_REP0,45
    .equ S_REP1,46
    .equ S_CHK_LOW,47
    .equ S_CHK_OK,48
    .equ S_DOWN,49
    .equ S_CARD_FORMAT,50
    .equ S_CARD_SAVE,51
    .equ S_CARD_LOAD,52
    .equ S_CARD_DATA,53
    .equ S_CARD_SEARCH,54
    .equ S_CARD_TITLE,55
    .equ S_CARD_OVER,56
    .equ S_CARD_DELETE,57
    .equ S_CARD_GONE,58
    .equ S_CARD_NAME,59
    .equ S_CARD_FULL,60
    .equ S_CARD_REGS,61
    .equ S_CARD_ERR,62
    .equ S_LOAD_A,63
    .equ S_LOAD_B,64
    .equ S_LOAD_REGS,65
    .equ S_LOAD_MODE,66
    .equ S_IPL_PRG,67
    .equ S_IPL_FIX,68
    .equ S_IPL_SPR,69
    .equ S_IPL_PCM,70
    .equ S_IPL_Z80,71
    .equ S_UP_PAL,72
    .equ S_UP_FIX,73
    .equ S_UP_SPR,74
    .equ S_UP_PCM,75
    .equ S_CARD_BLANK,76
    .equ S_UP_REGS,77
    .equ S_UP_DEST,78
    .equ S_UP_PAT,79
    .equ S_CARD_SAVE2,80
    .equ S_CARD_SAVE3,81
    .equ S_CARD_OTHER,82
    .equ S_CARD_MAX,83
    .equ S_CARD_NEXT,84
    .equ S_CARD_SEARCH2,85
    .equ S_CARD_FIX1,86
    .equ S_CARD_FIX2,87
    .equ S_CARD_BROKEN,88
    .equ S_CARD_MARK,89
    .equ S_CRASH,90                 /* 予想していない例外で止まった印 */
    .equ S_CARD_ANS,91              /* 成功するはずの処理の結果を、全部合わせた物 */
    .equ S_CARD_NEW,92
    .equ S_CARD_OTHER2,93
    .equ S_UP_SPR0,94
    .equ S_UP_PCM0,95
    .equ S_CARD_FAT1,96
    .equ S_CARD_FAT2,97
    .equ S_RANDOM,98
    .equ S_BLANK,99
    .equ S_ENTRY_A4,100
    .equ S_INIT_A4,101
    .equ S_ASK_FULL_YES,102         /* ここから 10 個は、cart_cd.s の cmd_ask。値の形と場面の順番は、その説明を見る */
    .equ S_ASK_FULL_NO,103
    .equ S_ASK_BROKEN_YES,104
    .equ S_ASK_BROKEN_NO,105
    .equ S_ASK_MARK_YES,106
    .equ S_ASK_MARK_NO,107
    .equ S_ASK_LOAD_BROKEN,108
    .equ S_ASK_LOAD_MARK,109
    .equ S_ASK_NOTHING,110
    .equ S_ASK_LOAD_NONE,111
    .equ N_LOGS,112                 /* 記録欄の数。selftest.lua の N_LOGS も同じにする */

    .macro LOG slot,from            /* レジスターか値を、記録欄へ書く */
      move.l \from,LOGS+4*\slot
    .endm
    .macro JMPL to
      .word 0x4ef9
      .long \to
    .endm

    /* 例外ベクター。使わない物は全部 crash へ */
    .long STACK,0xc00402
    .ifdef CD_DISC
    .rept 19
    .long crash
    .endr
    .long 0xc004f2,0xc004ec,0xc004e6,0xc004e0     /* ディスクの読み取り・ドライブ・予備 2 つ。ゲームの間も、BIOS が受け持つ */
    .else
    .rept 23
    .long crash
    .endr
    .endif
    .ifdef CD_DISC
    .long timer,vblank,cold         /* CD は、垂直帰線が $68 に来る */
    .else
    .long vblank,timer,cold         /* 垂直帰線・タイマー・電源投入 */
    .endif
    .rept 36
    .long crash
    .endr
    /* カートリッジの見出し（公開資料の形） */
    .org 0x100,0xff
    .ascii "NEO-GEO"
    .byte 0x10                      /* 使う BIOS の機能のバージョン。$10 以上なら、1P と 2P で別々のクレジットに対応している */
    .word 0x7e57                    /* ゲームの番号。市販のゲームに無い値なら何でもよい */
    .long 0x20000                   /* プログラムの大きさ */
    .long SAVE_AREA
    .word SAVE_SIZE
    .byte 2                         /* 起動画面：BIOS も自分も出さない */
    .byte 0
    .long dips_jp,dips,dips         /* 日本・米国・欧州の、設定の番地。どれを選んだかが分かるように、日本だけ別の値にする */
    .org 0x122,0xff
    JMPL user
    JMPL player_start
    JMPL demo_end
    JMPL coin_sound
    .org 0x13a,0xff
    .word 0                         /* CD：Z80 からの CD-DA の命令は使わない */
    .org 0x182,0xff
    .long security_code             /* 本物の BIOS が、正規のカートリッジかを調べる欄 */
    .org 0x200,0xff
/* 本物の BIOS は、見出しの $182 が指す所に決まった配列があるかを調べる。自作の BIOS は見ないので、ここは空けておく。
   本物で動かす時だけ、run_tests.py が、手元のゲームから読んだ配列を、組み立てた後のファイルへ入れる。 */
security_code:
    .space 0x100,0
/* 設定の表：名前 16 文字、時間 2 つと回数 2 つ、選ぶ項目 10 個（上位 4 ビット＝初期値、下位 4 ビット＝選べる数） */
dips_jp:
    .ascii "SELF TEST JAPAN "
    .word 0x0131,0x0246
    .byte 4,0x65
    .byte 0x12,0,0,0,0,0,0,0,0,0
    .ascii "ITEM 1      A           B           "
dips:
    .ascii "SELF TEST       "
    .word 0x0130,0x0245
    .byte 3,0x64
    .byte 0x12,0x23,0x34,0x02,0x13,0x24,0,0,0,0
    .ascii "ITEM 1      A           B           "
    .ascii "ITEM 2      A           B           C           "
    .ascii "ITEM 3      A           B           C           D           "
    .ascii "ITEM 4      A           B           "
    .ascii "ITEM 5      A           B           C           "
    .ascii "ITEM 6      A           B           C           D           "
    .even

/* 予想していない例外。印を残して止まる。印は、selftest.lua が最後に読み、0 でなければ不合格になる */
crash:
    move.l #0xdead,LOGS+4*S_CRASH
    move.w #0,READY
    lea CRASH_AT,%a0                /* その時のスタックの先頭 16 バイト。調べる時に、止まった場所が分かる */
    move.l (%sp)+,(%a0)+
    move.l (%sp)+,(%a0)+
    move.l (%sp)+,(%a0)+
    move.l (%sp)+,(%a0)+
1:  move.b #0,WD
    bra 1b
timer:
    move.w #2,IRQACK
    rte
cold:
    move.w #1,IRQACK
    rte
/* 垂直帰線の割り込み。公開資料の作法どおり、SYSMODE のビット 7 が 0 の間は BIOS に任せる */
vblank:
    btst #7,SYSMODE
    bne 1f
    jmp 0xc00438
1:  movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.w #4,IRQACK
    move.b #0,WD
    addq.l #1,FRAMES
    lea 0x5a5a5a,%a5                /* 目印の値。BIOS が PLAYER_START の前に A5 を決めているかを、start_a5 で見る */
    jsr 0xc0044a                    /* 入力。ここから PLAYER_START などが呼ばれる */
    btst #4,0x10fd97
    beq 5f
    addq.w #1,N_PRESS
5:  /* 自動連射：A を押し始めてから 64 フレームの、「押した瞬間と連射」のビットを残す */
    move.w REP_K,%d1
    bne 2f
    btst #4,0x10fd96
    beq 4f
2:  cmpi.w #64,%d1
    bhs 4f
    addq.w #1,REP_K
    btst #4,0x10fd98
    beq 4f
    lea LOGS+4*S_REP0,%a0
    cmpi.w #32,%d1
    blo 3f
    addq.l #4,%a0
3:  move.l (%a0),%d0
    bset %d1,%d0                    /* ビット n＝n フレーム後 */
    move.l %d0,(%a0)
4:  movem.l (%sp)+,%d0-%d7/%a0-%a6
    rte

/* BIOS が呼ぶ：開始ボタン。認めない時は、FLAGS を 0 にして返す */
player_start:
    move.l %d0,START_D0
    move.l %a5,START_A5
    addq.w #1,N_START
    move.b FLAGS,START_BITS
    tst.b ACCEPT
    bne 1f
    clr.b FLAGS
    rts
1:  btst #1,ACCEPT                  /* 2＝1P だけを認める */
    beq 4f
    andi.b #1,FLAGS
4:  move.b #2,MODE                  /* プレイ中 */
    move.b FLAGS,%d0
    btst #0,%d0
    beq 2f
    move.b #1,PLAYERS
2:  btst #1,%d0
    beq 3f
    move.b #1,PLAYERS+1
3:  rts
demo_end:
    addq.w #1,N_DEMO_END
    rts
coin_sound:
    addq.w #1,N_COIN
    rts

/* BIOS が呼ぶ：REQ の番号の処理をして、SYSTEM_RETURN（$C00444）で返す */
user:
    move.l %a4,ENTRY_A4              /* ゲームへ渡された A4 */
    movem.l %d0-%d7,REGS            /* 渡されたレジスターを、壊す前に控える */
    move.b #0,WD
    cmpi.l #0x54455354,MAGIC
    beq 2f
    lea MAGIC,%a0                   /* 起動して最初：変数を消す */
    move.w #0x500/4-1,%d0
1:  clr.l (%a0)+
    dbra %d0,1b
    lea LOGS,%a0                    /* 記録欄には「まだ書いていない」印を入れる。0 のままだと、処理を呼び忘れても、正しい値の 0 に見えるため */
    moveq #N_LOGS-1,%d0
4:  move.l #0x5a5a5a5a,(%a0)+
    dbra %d0,4b
    clr.l LOGS+4*S_REP0             /* この 3 つは、後からビットや印を足していく */
    clr.l LOGS+4*S_REP0+4
    clr.l LOGS+4*S_CRASH
    move.l #0x54455354,MAGIC
2:  lea REQ_LOG,%a0
    move.w REQ_N,%d0
    cmpi.w #16,%d0
    bhs 3f
    move.b REQ,(%a0,%d0.w)
    addq.w #1,REQ_N
3:  move.l REGS,%d0             /* 渡されたレジスターの、0 であるはずのビットを全部合わせる（D0 の下位 1 バイトは要求の番号） */
    andi.l #0xffffff00,%d0
    or.l REGS+4,%d0
    or.l REGS+8,%d0
    or.l REGS+12,%d0
    or.l REGS+16,%d0
    or.l REGS+20,%d0
    or.l REGS+24,%d0
    or.l REGS+28,%d0
    move.b REQ,%d1
    beq request0
    cmpi.b #1,%d1
    beq go_return                   /* 起動画面：何もしない */
    bra request2
/* 要求 0：初期化。渡された状態を記録し、画面と変数にわざとごみを書いて返す（BIOS が消すかを、次の要求で見る） */
request0:
    LOG S_INIT_REGS,%d0
    LOG S_INIT_A4,ENTRY_A4
    moveq #0,%d0
    move.b MODE,%d0
    swap %d0
    move.b SYSMODE,%d0
    LOG S_INIT_MODE,%d0
    moveq #0,%d0
    move.b 0x320000,%d0             /* 音の CPU は、最後に受け取った命令をそのまま返す */
    LOG S_SOUND,%d0
    moveq #0,%d0
    move.b 0x10fd83,%d0
    LOG S_COUNTRY,%d0
    lea 0x10fd84,%a0
    LOG S_DIP0,(%a0)+
    LOG S_DIP1,(%a0)+
    LOG S_DIP2,(%a0)+
    LOG S_DIP3,(%a0)+
    lea SAVE_AREA,%a0               /* 保存されるはずのデータ：1、2、3 … */
    moveq #SAVE_SIZE-1,%d0
    moveq #1,%d1
1:  move.b %d1,(%a0)+
    addq.b #1,%d1
    dbra %d0,1b
    move.w #0x7fff,0x400002         /* 色の表の、2 番目と最後 */
    move.w #0x7fff,0x401ffe
    move.w #0x7000,%d0
    move.w #0x500,%d1
    bsr junk
    move.w #0x8200,%d0
    move.w #0x200,%d1
    bsr junk
    move.l #0x02020202,PLAYERS
    .ifndef CD_DISC
    tst.b 0x10fd82                  /* MVS だけ：筐体の設定を「強制スタートあり・30 秒」にそろえる（本物は、地域で初めの値が違う） */
    beq go_return
    move.b #0,0x3a001d              /* バックアップ RAM への書き込みを許可 */
    move.b #0,0xd00043
    move.w #0x303b,0xd00044
    move.b #0,0x3a000d
    .endif
go_return:
    jmp 0xc00444
/* 要求 2・3：デモと開始画面。最初の 1 回だけ、関数のテストを行う */
request2:
    tst.w READY
    bne main_loop
    LOG S_DEMO_REGS,%d0
    LOG S_ENTRY_A4,ENTRY_A4
    moveq #0,%d0
    move.b MODE,%d0
    swap %d0
    move.b SYSMODE,%d0
    andi.b #0x80,%d0
    LOG S_DEMO_MODE,%d0
    moveq #0,%d0
    move.w 0x400002,%d0
    or.w 0x401ffe,%d0
    LOG S_PAL,%d0
    move.w #0x7210,%d0
    bsr peek
    LOG S_FIX_MID,%d0
    move.w #0x8205,%d0
    bsr peek
    LOG S_SPR_Y,%d0
    LOG S_PLAYERS,PLAYERS
    LOG S_SAVED,SAVE_AREA+4
    moveq #0,%d0
    move.b 0x10fd94,%d0
    LOG S_PAD_KIND,%d0
    bsr test_clear
    bsr test_mess
    bsr test_tables
    .ifndef CD_DISC
    move.l #0xffffffff,0x10fdd2     /* 時計としてありえない値。書かれない欄があれば分かる */
    move.l #0xffffff00,0x10fdd6
    jsr 0xc0045c                    /* CALENDAR */
    .endif
    LOG S_CAL0,0x10fdd2
    LOG S_CAL1,0x10fdd6
    .ifdef CD_DISC
    bsr test_ipl
    .endif
    move.w #1,READY
main_loop:
    movea.l #STACK,%sp
    bset #7,SYSMODE
    move.w #0x2000,%sr
1:  move.b #0,WD
    move.w CMD,%d0
    beq 1b
    cmpi.w #(commands_end-commands)/2,%d0
    bhs 2f
    add.w %d0,%d0
    move.w commands(%pc,%d0.w),%d0
    jsr commands(%pc,%d0.w)
2:  clr.w CMD
    bra 1b
/* 頼まれる処理の表。番号は run_tests.py の CHECK_LOW, CHECK_OK … と同じ順 */
commands:
    .word nothing-commands,cmd_check_low-commands,cmd_check_ok-commands,cmd_down-commands
    .word cmd_return-commands,cmd_card-commands,cmd_load-commands,cmd_upload-commands,cmd_cdda-commands,cmd_restart-commands,cmd_user-commands,cmd_empty-commands,cmd_ask-commands
    .word cmd_howto-commands,cmd_check-commands,cmd_spend-commands
commands_end:
nothing:
    rts

/* ---- 部品 ---- */
/* 画面のメモリーの D0 番地を読み、D0 に返す。 */
peek:
    move.w %d0,VADDR
    nop
    nop
    moveq #0,%d0
    move.w VDATA,%d0
    rts
/* 画面のメモリーの D0 番地から D1 語を $1234 で埋める。 */
junk:
    move.w #1,VSTEP
    move.w %d0,VADDR
    subq.w #1,%d1
1:  move.w #0x1234,VDATA
    move.b #0,WD
    dbra %d1,1b
    rts
/* D0 番地から D1 語のうち、値が D2 の物の数を D3 に返す。D0・D1・D4 を壊す。 */
count:
    moveq #0,%d3
    subq.w #1,%d1
1:  move.w %d0,VADDR
    move.b #0,WD
    nop
    move.w VDATA,%d4
    cmp.w %d2,%d4
    bne 2f
    addq.l #1,%d3
2:  addq.w #1,%d0
    dbra %d1,1b
    rts
/* FIX の面（$7000〜$74FF）の全部を 1 つの数にまとめ、D0 に返す：33 倍してから、語を足す。
   （足してビットを回すだけの計算だと、32 個離れた 2 つが入れ替わっても同じ数になり、間違いに気付けない）
   run_tests.py が、書かれるはずの字から同じ計算をして比べる。 */
fix_sum:
    moveq #0,%d0
    move.w #0x7000,%d1
    move.w #0x4ff,%d2
1:  move.w %d1,VADDR
    move.b #0,WD
    moveq #0,%d3
    move.w VDATA,%d3
    move.l %d0,%d4
    lsl.l #5,%d0
    add.l %d4,%d0
    add.l %d3,%d0
    addq.w #1,%d1
    dbra %d2,1b
    rts
/* A0 から D1 バイトを、同じ計算で 1 つの数にする（1 バイトずつ）。D2・D4 も壊す。 */
byte_sum:
    moveq #0,%d0
    moveq #0,%d2
1:  move.b (%a0)+,%d2
    move.l %d0,%d4
    lsl.l #5,%d0
    add.l %d4,%d0
    add.l %d2,%d0
    move.b #0,WD
    subq.l #1,%d1
    bne 1b
    rts

/* ---- 画面を消す関数 ---- */
test_clear:
    move.w #0x7000,%d0
    move.w #0x500,%d1
    bsr junk
    move.l #0x55667788,%d0
    move.l #0x11223344,%d1
    jsr 0xc004c2                    /* FIX_CLEAR */
    andi.l #0xffff,%d0
    andi.l #0xffff,%d1
    LOG S_FC_D0,%d0
    LOG S_FC_D1,%d1
    LOG S_FC_A0,%a0
    move.w #0x7000,%d0
    move.w #0x500,%d1
    move.w #0x20,%d2
    bsr count
    LOG S_FC_20,%d3
    move.w #0x7000,%d0
    move.w #0x500,%d1
    move.w #0xff,%d2
    bsr count
    LOG S_FC_FF,%d3
    move.w #0x74e0,%d0
    bsr peek
    LOG S_FC_EDGE,%d0
    move.w #0x8000,%d0
    move.w #0x600,%d1
    bsr junk
    move.w #0,%d0
    move.w #0x40,%d1
    bsr junk
    move.l #0x55667788,%d0
    move.l #0x11223344,%d1
    jsr 0xc004c8                    /* LSP_1st */
    LOG S_SC_D0,%d0
    LOG S_SC_D1,%d1
    move.w #0x8000,%d0
    move.w #0x200,%d1
    move.w #0x0fff,%d2
    bsr count
    LOG S_SC_ZOOM,%d3
    move.w #0x8200,%d0
    move.w #0x200,%d1
    move.w #0,%d2
    bsr count
    LOG S_SC_Y,%d3
    move.w #0x8400,%d0
    move.w #0x200,%d1
    move.w #0xbe00,%d2
    bsr count
    LOG S_SC_X,%d3
    move.w #0,%d0
    move.w #0x40,%d1
    move.w #0xff,%d2
    bsr count
    LOG S_SC_TILE,%d3
    rts

/* ---- 表示命令（MESS_OUT） ---- */
    .macro MESS list,slot           /* 面を消し、命令の列を 1 つ実行して、面の中身をまとめた数を記録する */
      jsr 0xc004c2
      lea \list(%pc),%a0
      move.l %a0,QUEUE
      move.l #QUEUE+4,QUEUE_END
      clr.b BUSY
      jsr 0xc004ce
      bsr fix_sum
      LOG \slot,%d0
    .endm
test_mess:
    MESS mess_1,S_M_BYTES
    MESS mess_2,S_M_FORMATS
    MESS mess_3,S_M_REPEAT
    MESS mess_4,S_M_CALL
    MESS mess_5,S_M_TALL
    MESS mess_6,S_M_KANA
    /* 命令の列を、行列の中に直接書いた時。その後ろに、番地で指す列がもう 1 つ続く */
    jsr 0xc004c2
    lea mess_7(%pc),%a0
    lea QUEUE,%a1
    clr.l (%a1)+
    moveq #(mess_7_end-mess_7)/2-1,%d0
1:  move.w (%a0)+,(%a1)+
    dbra %d0,1b
    lea mess_1(%pc),%a0
    move.l %a0,(%a1)+
    move.l %a1,QUEUE_END
    movem.l registers(%pc),%d0-%d7/%a0-%a5
    jsr 0xc004ce
    movem.l %d0-%d7/%a0-%a5,CARD_BUF
    lea registers(%pc),%a0          /* レジスターが全部元のままか：違う数を数える */
    lea CARD_BUF,%a1
    moveq #13,%d0
    moveq #0,%d1
2:  cmpm.l (%a0)+,(%a1)+
    beq 3f
    addq.l #1,%d1
3:  dbra %d0,2b
    LOG S_M_REGS,%d1
    bsr fix_sum
    LOG S_M_QUEUE,%d0
    LOG S_M_END,QUEUE_END           /* 済んだら、行列は空に戻る */
    /* 書いている途中の印がある間は、何もしない */
    jsr 0xc004c2
    lea mess_1(%pc),%a0
    move.l %a0,QUEUE
    move.l #QUEUE+4,QUEUE_END
    move.b #1,BUSY
    jsr 0xc004ce
    bsr fix_sum
    LOG S_M_BUSY,%d0
    LOG S_M_KEPT,QUEUE_END
    clr.b BUSY
    move.l #QUEUE,QUEUE_END
    rts
registers:
    .long 0x10101010,0x21212121,0x32323232,0x43434343,0x54545454,0x65656565,0x76767676,0x87878787
    .long 0x100000,0x100002,0x100004,0x100006,0x100008,0x10000a
/* 同じ中身を run_tests.py の MESSAGES にも書いてある。変える時は両方を直す */
mess_1:                             /* バイト・終わりの印：番地で指す字、次の行へ動いて続き、すぐ後ろに書いた字 */
    .word 0x0001,0x11ff,0x2002,0x0003,0x7043,0x0004
    .long text_1
    .word 0x0005,0x0001,0x0006,0x0003,0x7046,0x0007
    .byte 'I','N',0xff,0
    .word 0
mess_2:                             /* 残りの 3 つの形式：バイト・個数、ワード・終わりの印、ワード・個数 */
    .word 0x2002,0x0101,0x2203,0x0003,0x7048,0x0004
    .long text_1
    .word 0x0201,0xffff,0x0003,0x704a,0x0004
    .long words_1
    .word 0x0301,0x0002,0x0003,0x704c,0x0004
    .long words_1
    .word 0
mess_3:                             /* 同じ字のくり返しと、1 ずつ増える字。間隔は 1（縦） */
    .word 0x0102,0x0003,0x7084,0x050c,0x3341,0x0003,0x70a4,0x040d,0x33fe,0x0000
mess_4:                             /* サブリスト（2 段） */
    .word 0x0001,0x44ff,0x2002,0x0003,0x7052,0x000a
    .long mess_4a
    .word 0x0005,0x0002,0x0004
    .long text_1
    .word 0x0000
mess_4a:
    .word 0x0004
    .long text_1
    .word 0x0005,0x0001,0x000a
    .long mess_4b
    .word 0x000b
mess_4b:
    .word 0x0007
    .byte 'S','U','B',0xff
    .word 0x000b
mess_5:                             /* 縦 16 ドットの字。奇数個なので、次の命令の前に詰め物が入る */
    .word 0x0003,0x7054,0x5308
    .byte 'A','B',0xff,0
    .word 0x0003,0x7057,0x5308
    .byte 'C',0xff
    .word 0x0000
mess_6:                             /* その日本語版：かな（$00〜$1F と $60〜$7F）と、ふつうの字 */
    .word 0x0003,0x7059,0x5309
    .byte 0x01,0x65,'Z',0x81,0xff,0
    .word 0x0000
mess_7:
    .word 0x0001,0x66ff,0x2002,0x0003,0x7060,0x0007
    .byte 'Q','U','E','U','E',0xff
    .word 0x0000
mess_7_end:
text_1:
    .byte 'A','B','C',0xff,'D','E',0xff,'F','G',0xff
words_1:
    .word 0x7701,0x77ff,0x7703,0xffff     /* 2 つ目は、下位のバイトだけが終わりの印と同じ */
    .even

/* ---- ゲームが直接読む表 ---- */
test_tables:
    move.w 0xc04002,%d0
    swap %d0
    move.w 0xc04040,%d0             /* 32 番：sin 45 度 */
    LOG S_SINE,%d0
    move.w 0xc04080,%d0
    swap %d0
    move.w 0xc04180,%d0             /* 頂点の 2 か所 */
    LOG S_SINE_TOP,%d0
    lea 0xc02000,%a0
    move.l #0x1000,%d1
    bsr byte_sum
    LOG S_ANGLE,%d0
    move.l #0x1000,%d1
    bsr byte_sum
    LOG S_DISTANCE,%d0

    /* 乱数の表（$C04200 から 256 個）。16 個おきに読んだ時に出る、下 4 ビットの種類を調べる。
       始める位置 16 通りの、どれでも出る値のビットだけが残る。16 種類が全部出れば $FFFF。
       天外魔境 真伝は、下 4 ビットが望みの値になるまで引き直すので、出ない値があると、対戦の途中で止まる事がある */
    lea 0xc04200,%a0
    moveq #-1,%d5                   /* D5＝どの位置から始めても出る値 */
    moveq #15,%d1                   /* D1＝始める位置 */
1:  moveq #0,%d4                    /* D4＝この位置から始めて出た値 */
    move.w %d1,%d2
2:  move.b (%a0,%d2.w),%d3
    andi.w #15,%d3
    bset %d3,%d4
    addi.w #16,%d2
    cmpi.w #256,%d2
    blo 2b
    and.l %d4,%d5
    dbra %d1,1b
    LOG S_RANDOM,%d5

    /* カートリッジ版だけ：$C00500〜$C01FFF と $C04300〜$C10FFF が空き（$FF）か。空きでない所の数（4 バイト単位）を数える。
       表の後ろまで読むゲーム（ティンクルスタースプライツなど）が、本物と同じ値を読めるように、空けておく所 */
    .ifndef CD_DISC
    moveq #0,%d5
    lea 0xc00500,%a0
    move.w #(0x2000-0x500)/4-1,%d1
    bsr 3f
    lea 0xc04300,%a0
    move.w #(0x11000-0x4300)/4-1,%d1
    bsr 3f
    LOG S_BLANK,%d5
    rts
3:  move.b #0,WD
    cmpi.l #-1,(%a0)+
    beq 4f
    addq.l #1,%d5
4:  dbra %d1,3b
    .endif
    rts

/* ---- クレジット ---- */
cmd_check_low:                      /* 足りない人は 0 になる：1P は 99、2P は 1 を使いたい */
    move.l #0x99010101,DEC1
    jsr 0xc00450
    LOG S_CHK_LOW,DEC1
    rts
cmd_check_ok:
    move.l #0x01010000,DEC1
    jsr 0xc00450
    LOG S_CHK_OK,DEC1
    rts
/* 使いたい数（DEC1）を、台本から先に書いておいて呼ぶ。結果も台本が DEC1 とクレジットを見る（日本版の場面） */
cmd_check:
    jmp 0xc00450
cmd_spend:
    jmp 0xc00456
cmd_down:                           /* 1P だけ 1 つ使う。戻った後の、使いたい数の欄も見る */
    move.w #0x0100,DEC1
    jsr 0xc00456
    moveq #0,%d0
    move.w DEC1,%d0
    LOG S_DOWN,%d0
    rts
/* 遊び方の説明（HOW_TO_PLAY）を呼ぶ。手順を $10F300 に置き、全部のレジスターに目印を入れてから呼ぶ。
   手順：「上下の矢印を 10 フレーム → B ボタンと文を 10 フレーム」を 2 回。その後、600 フレーム待つ（ボタンで飛ばす所） */
cmd_howto:
    lea ht_script(%pc),%a0
    lea 0x10f300,%a1
    moveq #(ht_script_end-ht_script)/2-1,%d0
1:  move.w (%a0)+,(%a1)+
    dbra %d0,1b
    move.w #0x2100,%sr              /* 割り込みを止めて呼んでも、許可した状態で戻るはず */
    movem.l ht_marks(%pc),%d0-%d7/%a0-%a6
    jsr 0xc00474
    movem.l %d0-%d7/%a0-%a6,HT_SAVE
    move.w %sr,%d0
    andi.w #0x0700,%d0              /* 割り込みの許可・ビット 7・待ち行列の 3 つが正しければ、$0080 になる */
    or.b SYSMODE,%d0
    andi.w #0x0780,%d0
    or.b 0x10fdc2,%d0
    or.b 0x10fdc1,%d0
    move.w %d0,HT_STATE
    lea HT_SAVE,%a0
    lea ht_marks(%pc),%a1
    moveq #14,%d0
    moveq #0,%d1
2:  move.l (%a0)+,%d2
    cmp.l (%a1)+,%d2
    beq 3f
    addq.w #1,%d1
3:  dbra %d0,2b
    move.w %d1,HT_REGS              /* 変わっていたレジスターの数 */
    move.l FRAMES,%d1               /* ゲームの垂直帰線の割り込みが、また動き出すまで待つ */
4:  move.b #0,WD
    cmp.l FRAMES,%d1
    beq 4b
    move.w #0x0540,%d0
    bsr peek
    move.w %d0,HT_TEXT
    move.w #0x7210,%d0
    bsr peek
    move.w %d0,HT_FIX
    addq.w #1,HT_DONE
    rts
ht_marks:
    .long 0xd0d0d0d0,0xd1d1d1d1,0xd2d2d2d2,0xd3d3d3d3,0xd4d4d4d4,0xd5d5d5d5,0xd6d6d6d6,0xd7d7d7d7
    .long 0xa0a0a0a0,0xa1a1a1a1,0xa2a2a2a2,0xa3a3a3a3,0xa4a4a4a4,0xa5a5a5a5,0xa6a6a6a6
ht_script:
    .long 2,0x111,0
    .word 10
    .long 0x100,0x202,ht_message
    .word 10
    .long 0xff,0x200,0
    .word 600
    .long 0
ht_script_end:
ht_message:                         /* 画面を消しても残る所（スプライトの絵の番号の表）へ、1 語書く */
    .word 0x0003,0x0540,0x010c,0x5678,0
cmd_return:                         /* ゲームを終えて、BIOS へ返す */
    clr.w CMD
    move.w #0x0303,PLAYERS          /* 3＝ゲームオーバー。BIOS が 0 に戻す */
    move.b #1,MODE
    jmp 0xc00444

/* ---- メモリーカード・内蔵バックアップ RAM ---- */
    .macro CARD_CALL cmd,ptr,size,slot,sub=3,game=0x7e57
      move.b #\cmd,0x10fdc4
      move.l #\ptr,0x10fdc8
      move.w #\size,0x10fdcc
      move.w #\game,0x10fdce
      move.w #\sub*256,0x10fdd0      /* 保存の番号は、上位のバイト */
      move.b #0xee,0x10fdc6         /* BIOS が結果を書き忘れたら、この値が残る */
      jsr 0xc00468
      moveq #0,%d0
      move.b 0x10fdc6,%d0
      LOG \slot,%d0
    .endm
    .macro CARD_GOOD                /* 直前の処理が成功したはずの時：失敗の番号があれば、残しておく。D0 を壊す */
      move.b 0x10fdc6,%d0
      or.b %d0,CARD_BAD
    .endm
    .macro CARD_FLIP at             /* カードの 1 バイト（ワードの下位）の、最下位のビットを反対にする。D0 を壊す */
      move.b %d0,0x3a0005           /* 書き込みを許可する */
      move.b %d0,0x3a0017
      move.w \at,%d0
      eori.w #1,%d0
      move.w %d0,\at
      move.b %d0,0x3a0015           /* 禁止に戻す */
      move.b %d0,0x3a0007
    .endm
    .equ C_LEN,150                  /* 3 区画に分かれる大きさ */
    .ifdef CD_DISC
    .equ T_FAT,0x800480             /* つながりの表の場所と個数。控えは、すぐ後ろにある */
    .equ T_FATS,128
    .equ C_MAX,115*64               /* 空の時に保存できる、いちばん大きなデータ */
    .else
    .equ T_FAT,0x800180
    .equ T_FATS,64
    .equ C_MAX,27*64
    .endif
cmd_card:
    clr.w CARD_BAD
    CARD_CALL 1,CARD_BUF,0,S_CARD_BLANK     /* 初期化する前 */
    CARD_CALL 0,CARD_BUF,0,S_CARD_FORMAT
    lea CARD_BUF,%a0                /* 保存するデータ：先頭 20 文字が題名、残りは番号×7 */
    lea card_name(%pc),%a1
    moveq #19,%d0
1:  move.b (%a1)+,(%a0)+
    dbra %d0,1b
    move.w #C_LEN-21,%d0
    moveq #0,%d1
2:  move.b %d1,(%a0)+
    addq.b #7,%d1
    dbra %d0,2b
    /* 紛らわしいデータを 2 つ、先に入れておく：同じゲームの番号 5 と、別のゲームの番号 3 */
    CARD_CALL 3,registers,48,S_CARD_SAVE2,5
    CARD_CALL 3,registers+4,48,S_CARD_SAVE3,3,0x7e58
    move.w %sr,-(%sp)               /* レジスターが戻るかも、ここで見る。割り込みで変わらないように止める */
    move.w #0x2700,%sr
    move.l #0x12345678,%d5
    movea.l #0x100abc,%a4
    CARD_CALL 3,CARD_BUF,C_LEN,S_CARD_SAVE
    subi.l #0x12345678,%d5
    move.l %a4,%d0
    subi.l #0x100abc,%d0
    or.l %d0,%d5
    LOG S_CARD_REGS,%d5
    move.w (%sp)+,%sr
    bsr card_wipe
    CARD_CALL 2,CARD_BUF,C_LEN,S_CARD_LOAD
    lea CARD_BUF,%a0
    move.l #C_LEN,%d1
    bsr byte_sum
    LOG S_CARD_DATA,%d0
    addq.b #1,CARD_BUF+40           /* 1 バイトだけ変えた、短いデータ */
    CARD_CALL 3,CARD_BUF,64,S_CARD_OVER     /* 同じ番号へもう 1 度保存：上書きになる */
    bsr load_sum
    LOG S_CARD_NEW,%d0
    CARD_CALL 1,CARD_BUF,0,S_CARD_SEARCH
    CARD_GOOD
    moveq #0,%d0
    move.w 0x10fdd0,%d0             /* 見つかった保存の番号のビット */
    LOG S_CARD_SEARCH,%d0
    CARD_CALL 1,CARD_BUF,0,S_CARD_SEARCH2,3,0x7e58  /* 別のゲームの番号で検索 */
    CARD_GOOD
    moveq #0,%d0
    move.w 0x10fdd0,%d0
    LOG S_CARD_SEARCH2,%d0
    /* わざと壊す：つながりの表と、その控えに付いている検査の値を 1 ビットずつ変える。片方だけなら直して読める。両方なら $83 */
    CARD_FLIP 0x80001c
    bsr load_sum
    LOG S_CARD_FIX1,%d0
    CARD_FLIP 0x80001a
    bsr load_sum
    LOG S_CARD_FIX2,%d0
    CARD_FLIP 0x80001a
    CARD_FLIP 0x80001c
    CARD_CALL 2,CARD_BUF,64,S_CARD_BROKEN
    CARD_FLIP 0x80001a
    CARD_FLIP 0x80001c
    /* 今度は表の中身を壊す。読めて、表も控えも元の中身に戻る事を見る */
    lea T_FAT,%a0
    bsr fat_test
    LOG S_CARD_FAT1,%d0
    lea T_FAT+2*T_FATS,%a0
    bsr fat_test
    LOG S_CARD_FAT2,%d0
    CARD_FLIP 0x800040              /* 初期化済みの目印の 1 文字目 */
    CARD_CALL 1,CARD_BUF,0,S_CARD_MARK
    CARD_FLIP 0x800040
    bsr card_wipe
    CARD_CALL 5,CARD_BUF,2,S_CARD_TITLE     /* 3 件目（0 から数えて 2）の題名 */
    CARD_GOOD
    moveq #0,%d0
    move.w 0x10fdcc,%d0             /* 次の番号へ進む */
    LOG S_CARD_NEXT,%d0
    lea CARD_BUF,%a0
    moveq #20,%d1
    bsr byte_sum
    LOG S_CARD_TITLE,%d0
    CARD_CALL 6,card_name,0,S_CARD_NAME
    CARD_GOOD
    bsr card_wipe
    CARD_CALL 7,CARD_BUF,0,S_CARD_NAME
    CARD_GOOD
    lea CARD_BUF,%a0
    moveq #16,%d1
    bsr byte_sum
    LOG S_CARD_NAME,%d0
    CARD_CALL 4,CARD_BUF,0,S_CARD_DELETE
    CARD_CALL 2,CARD_BUF,C_LEN,S_CARD_GONE
    bsr card_wipe
    CARD_CALL 2,CARD_BUF,48,S_CARD_OTHER,5  /* 残りの 2 つは消えていない */
    lea registers(%pc),%a1
    bsr same48
    LOG S_CARD_OTHER,%d0
    bsr card_wipe
    CARD_CALL 2,CARD_BUF,48,S_CARD_OTHER2,3,0x7e58
    lea registers+4(%pc),%a1
    bsr same48
    LOG S_CARD_OTHER2,%d0
    CARD_CALL 4,CARD_BUF,0,S_CARD_MAX,5
    CARD_GOOD
    CARD_CALL 4,CARD_BUF,0,S_CARD_MAX,3,0x7e58
    CARD_GOOD
    lea CARD_BUF,%a0                /* 空き容量ちょうどのデータ：1、3、5 …（256 個ごとに 1 ずつずれる） */
    move.w #C_MAX-1,%d0
1:  move.w %d0,%d1
    lsr.w #8,%d1
    add.b %d0,%d1
    add.b %d0,%d1
    move.b %d1,(%a0)+
    move.b #0,WD
    dbra %d0,1b
    CARD_CALL 3,CARD_BUF,C_MAX+1,S_CARD_FULL        /* 全部消したので、1 バイト多いと入らず、ちょうどなら入る */
    CARD_CALL 3,CARD_BUF,C_MAX,S_CARD_MAX
    CARD_GOOD
    lea CARD_BUF,%a0                /* 消してから読み直し、違うバイトの数を記録する */
    move.w #C_MAX-1,%d0
2:  clr.b (%a0)+
    dbra %d0,2b
    CARD_CALL 2,CARD_BUF,C_MAX,S_CARD_MAX
    moveq #0,%d2
    move.b 0x10fdc6,%d2
    lea CARD_BUF,%a0
    move.w #C_MAX-1,%d0
3:  move.w %d0,%d1
    lsr.w #8,%d1
    add.b %d0,%d1
    add.b %d0,%d1
    move.b #0,WD
    cmp.b (%a0)+,%d1
    beq 4f
    addq.l #1,%d2
4:  dbra %d0,3b
    LOG S_CARD_MAX,%d2
    clr.b 0x10fdc6
    jsr 0xc0046e                    /* CARD_ERROR：成功の時は、すぐ戻る */
    move.l #0x600d,%d0
    LOG S_CARD_ERR,%d0
    moveq #0,%d0
    move.b CARD_BAD,%d0
    LOG S_CARD_ANS,%d0
    rts
/* A0 が指すつながりの表（T_FATS 個。1 番地おきに 1 バイト）の全部の値を壊してから、番号 3 を読む。
   読んだ中身をまとめた数に、元と違う値（表と控えの両方）の数を足して D0 に返す。ほかのレジスターも壊す。 */
fat_test:
    lea T_FAT,%a1                   /* 壊す前の表を控える */
    lea FAT_SAVE,%a2
    moveq #T_FATS-1,%d1
1:  move.w (%a1)+,(%a2)+
    dbra %d1,1b
    move.b %d0,0x3a0005             /* 書き込みを許可する */
    move.b %d0,0x3a0017
    moveq #T_FATS-1,%d1
2:  move.w (%a0),%d0
    eori.w #1,%d0
    move.w %d0,(%a0)+
    dbra %d1,2b
    bsr load_sum
    lea T_FAT,%a1
    moveq #1,%d2                    /* 表、控えの順に 2 回 */
3:  lea FAT_SAVE,%a2
    moveq #T_FATS-1,%d1
4:  move.w (%a1)+,%d3
    cmp.b 1(%a2),%d3                /* 値があるのは、ワードの下位だけ */
    beq 5f
    addq.l #1,%d0
5:  addq.l #2,%a2
    dbra %d1,4b
    dbra %d2,3b
    rts
/* 番号 3 のデータを 64 バイト読み直し、中身を 1 つの数にして D0 に返す。D1・D2・D4・A0 も壊す。 */
load_sum:
    bsr card_wipe
    CARD_CALL 2,CARD_BUF,64,S_CARD_ANS
    CARD_GOOD
    lea CARD_BUF,%a0
    moveq #64,%d1
    bra byte_sum
/* D0（読んだ結果の番号）に、A1 からの 48 バイトと CARD_BUF の違う数を足して返す。D1・A0・A1 を壊す。 */
same48:
    lea CARD_BUF,%a0
    moveq #47,%d1
1:  cmpm.b (%a0)+,(%a1)+
    beq 2f
    addq.l #1,%d0
2:  dbra %d1,1b
    rts
/* 読む前に、受け取る場所を消す。D0・A0 を壊す。 */
card_wipe:
    lea CARD_BUF,%a0
    move.w #C_LEN-1,%d0
1:  clr.b (%a0)+
    dbra %d0,1b
    rts
card_name:
    .ascii "TITLE OF SAVE DATA  "

    .ifdef CD_DISC
    .include "cart_cd.s"
    .else
cmd_load:
cmd_upload:
cmd_cdda:
cmd_restart:
cmd_user:
cmd_empty:
cmd_ask:
    rts
    .endif
    .ifdef CD_DISC
    .org 0x4000,0xff
    .else
    .org 0x20000,0xff
    .endif
