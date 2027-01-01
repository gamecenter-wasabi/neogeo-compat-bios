/* CD 版の CD プレーヤーの画面。cd.s が .include で読み込む。音楽 CD で起動した時、ゲーム中に A+B+C+スタートを押した時、
   ゲームが $C0055E を呼んだ時に来る。絵と表は tools/cd/make_player.py が作る。セーブデータの管理画面は memory.s。
   動きは、本物の BIOS を調べた結果（docs/ネオジオCD_CDプレーヤーの動き.md）に合わせ、コードは自分で書いた。
   この画面の間、ゲームは動いていない。メモリーは自由に使い、ゲームを始める時は reset_quick でディスクを読み直す。
   位置は全部、セクターの番号（1 秒＝75）で数える。曲の番号と時間は、ドライブに聞いた「今の絶対位置」と目次から計算する。
   ディスクの終わりを見分ける時だけ、ドライブに曲の番号も聞く。 */
    .include "player_data.s"

    /* 変数。ゲームの作業 RAM の中に置く。reset が全部 0 にする */
    .equ PL_VARS,0x101000
    .equ PL_TOC,PL_VARS             /* 曲の始まりの位置（長い語）。番号×4。最後の曲の次は、ディスクの終わり */
    .equ PL_LIST,PL_VARS+0x200      /* PROGRAM で登録した曲の番号（1 バイトずつ、最大 99） */
    .equ PL_POS,PL_VARS+0x300       /* 今の位置（長い語） */
    .equ PL_RES,PL_VARS+0x304       /* 停止した位置。次の再生はここから（長い語） */
    .equ PL_SUM,PL_VARS+0x308       /* 登録した曲の長さの合計（長い語） */
    .equ PL_ABS,PL_VARS+0x30c       /* ドライブが返した位置。分・秒・フレーム（BCD）・0。通信の割り込みが書く */
    .equ PL_TIME,PL_VARS+0x310      /* 垂直帰線の回数（1 語）。点滅と動く絵に使う */
    .equ PL_SEQ,PL_VARS+0x312       /* 再生の命令を送った時の CD_SEQ（1 語） */
    .equ PL_LAST,PL_VARS+0x314      /* 最後の曲の番号（1 語。2 進） */
    .equ PL_FIRST,PL_VARS+0x316     /* 鳴らせる最初の曲の番号（1 語。2 進） */
    .equ PL_TRK,PL_VARS+0x318       /* 今の曲の番号（1 語。2 進） */
    .equ PL_BAD,PL_VARS+0x31a       /* 「再生中」でない返事が続いた回数（1 語。垂直帰線で数える） */
    .equ PL_CNT,PL_VARS+0x31c       /* 登録した曲の数（1 語） */
    .equ PL_STEP,PL_VARS+0x31e      /* 今が登録の何番目か（0 から。1 語） */
    .equ PL_CUR,PL_VARS+0x320       /* カーソルのあるボタンの番号（1 語） */
    .equ PL_TENS,PL_VARS+0x322      /* +10 で選んだ十の位（1 語）。負＝選んでいない */
    .equ PL_STATE,PL_VARS+0x324     /* 0＝停止、1＝再生、2＝一時停止 */
    .equ PL_HOLD,PL_VARS+0x325      /* 1＝再生の命令を送って、鳴り始めるのを待っている */
    .equ PL_REP,PL_VARS+0x326       /* 1＝繰り返す */
    .equ PL_PROG,PL_VARS+0x327      /* 1＝PROGRAM が入っている */
    .equ PL_EDIT,PL_VARS+0x328      /* 1＝曲を登録している（表示窓を点滅させる） */
    .equ PL_FRESH,PL_VARS+0x329     /* 1＝まだ何もしていない。曲の数と全体の長さを出す */
    .equ PL_PAD,PL_VARS+0x32a       /* 1＝番号の小窓を開いている */
    .equ PL_MSG,PL_VARS+0x32b       /* 登録した曲を出しておく残り（垂直帰線の回数） */
    .equ PL_SCAN,PL_VARS+0x32c      /* 早送りの間 1、早戻しの間 2 */
    .equ PL_ROB,PL_VARS+0x32d       /* 今出しているロボットの絵の番号＋1。0＝まだ描いていない */
    .equ PL_NOW,PL_VARS+0x32e       /* ドライブが返した今の曲の番号（BCD）。PL_ON＝2 の間だけ聞く */
    .equ PL_DCNT,PL_VARS+0x338      /* 踊りの始めからのフレーム数（1 語）。1 周で 0 に戻る */
    .equ PL_SPIN,PL_VARS+0x33a      /* CD の色を、いくつずらしているか（1 語。0〜11）。PL_VARS+0x340 からは memory.s が使う */
    .equ PL_OUT,PL_VARS+0x330       /* 表示窓の 8 桁（TRACK 2・INDEX 2・分 2・秒 2）。0〜9、10＝横線、11＝空白 */

    /* スプライトの番号（奥から）と色の組 */
    .equ PS_SCREEN,1
    .equ PS_ROBOT,21
    .equ PS_DISC,PS_ROBOT+PL_RW     /* CD は首の軸より手前 */
    .equ PS_PAD,PS_DISC+PL_DW
    .equ PS_HAND,PS_PAD+6
    .equ PC_WALL,0x1000             /* 色の組 16。スプライトの 2 語目の形（組×256） */
    .equ PC_PANEL,0x1100
    .equ PC_RED,0x1200
    .equ PC_HAND,0x1300
    .equ PC_DISC,0x1400
    .equ PC_ROBOT,0x1500
    .equ PF_DIGIT,0x1080            /* FIX の数字の先頭：色の組 1（緑）、タイル $80 */
    .equ PF_ICON,0x2080+48          /* 同じく印の先頭：色の組 2（赤） */
    .equ PL_BEAT,6                  /* 踊りの 1 枚を出しておくフレーム数。約 0.1 秒で、元の動画と同じ */
    .equ PL_PADX,96                 /* 小窓の位置（ドット） */
    .equ PL_PADY,96
    .equ PL_BLINK,5                 /* 点滅：PL_TIME のこのビット（32 フレームごと） */
    .equ PL_SKIP,80                 /* 早送り・早戻しで 1 回に動く量（セクター）。5 フレームに 1 回で、1 秒に約 13 秒分。本物を測った値 */
    .equ PL_BACK,3*75               /* 「前の曲」：曲の頭から 3 秒までなら前の曲、過ぎていれば今の曲の頭 */

    .macro FIXAT col,row,to         /* FIX の表の番地。見える所の左上が 0,0 */
    move.w #0x7002+\col*32+\row,\to
    .endm

/* 画面を用意して、操作を受け付け始める。目次（TOC）を読んだ後に、cd.s から jmp で来る。戻らない。 */
player_main:
    move.w #0x2700,%sr
    movea.l #STACK,%sp
    move.b #0,VIDEO_ON
    move.b #1,0x10fdc2              /* 垂直帰線の表示命令（MESS_OUT）を止める。VRAM を使うのを、この画面の処理だけにするため */
    lea pl_tiles_z(%pc),%a0         /* 圧縮した絵を RAM に戻して、スプライトのメモリーの先頭へ転送する */
    lea SP_BUF,%a1
    bsr pl_unpack
    move.b #2,UP_KIND
    clr.b UP_BANK
    clr.l UP_DEST
    move.l #SP_BUF,UP_SRC
    move.l #PL_BYTES,UP_SIZE
    jsr upload
    bsr pl_font
    lea pl_pal(%pc),%a0             /* 色の組 16〜21 */
    lea PALETTE+16*32,%a1
    moveq #5,%d3
1:  jsr sp_pal
    dbra %d3,1b
    move.w #0x7fff,PALETTE+2        /* FIX の色の組 0＝白、1＝緑、2＝赤、3＝黄 */
    move.w #0x25f6,PALETTE+32+2
    move.w #0x4f21,PALETTE+64+2
    move.w #0x6fe2,PALETTE+96+2
    move.w #0x8000,BG
    bsr pl_toc
    move.w #2,PL_CUR
    move.w #-1,PL_TENS
    move.b #1,PL_FRESH
    bsr pl_draw
    move.b #1,PL_ON                 /* ここから、ドライブに今の位置を聞き続ける */
    move.w #0x2000,%sr
    jsr wait_vblank
    move.b #0,FIX_OFF
    move.b #0,SPR_OFF
    move.b #1,VIDEO_ON
    bra pl_loop
/* 圧縮した絵を戻す。A0＝圧縮した絵（形は tools/cd/lz.py の頭に書いてある。単位は 2 バイト）、A1＝先。A0〜A2・D0〜D2 を壊す。 */
pl_unpack:
1:  move.b #0,WD
    moveq #0,%d0
    move.b (%a0)+,%d0               /* D0＝そのまま写す数、D1＝前の所から写す数 */
    moveq #0,%d1
    move.b (%a0)+,%d1
    tst.w -2(%a0)
    beq 9f
    bra 3f
2:  move.w (%a0)+,(%a1)+
3:  dbra %d0,2b
    tst.w %d1
    beq 1b
    moveq #0,%d2
    move.w (%a0)+,%d2               /* 何バイト前から写すか */
    movea.l %a1,%a2
    suba.l %d2,%a2
    subq.w #1,%d1
4:  move.w (%a2)+,(%a1)+            /* 書いたばかりの所を続けて読む事もある（同じ模様のくり返し） */
    dbra %d1,4b
    bra 1b
9:  rts
/* 1 フレームに 1 回まわる。 */
pl_loop:
    jsr wait_vblank
    addq.w #1,PL_TIME
    bsr pl_input                    /* 押した結果を、同じフレームの表示に入れるため、先に行う */
    bsr pl_drive
    bsr pl_show
    bra pl_loop

/* 字と、数字・印の絵を FIX のメモリーへ転送する。レジスターは全部壊す。割り込みを止めて呼ぶ。 */
pl_font:
    move.l #0x20*64,%d0             /* 字は、タイルの番号＝文字コード */
    lea font_tiles,%a0
    move.l #96*32,%d1
    jsr fix_upload
    move.l #0xff*64,%d0             /* 空白（fix_clear が使う） */
    lea font_tiles,%a0
    moveq #32,%d1
    jsr fix_upload
    move.l #0x180*64,%d0            /* 仮名（128 枚）は、タイル $180〜 */
    lea kana_tiles(%pc),%a0
    move.l #128*32,%d1
    jsr fix_upload
    move.l #0x80*64,%d0
    lea pl_fix(%pc),%a0
    move.l #PL_FIXN*32,%d1
    jmp fix_upload

/* 目次を、セクターの番号の表（PL_TOC）に直す。最初と最後の曲の番号と、始める位置も決める。D0〜D5・A0・A2・A3 を壊す。
   目次が壊れていても、表の外へ書かず、曲の長さが負にならないようにする。 */
pl_toc:
    move.b TOC_LAST,%d0
    jsr from_bcd
    andi.w #0xff,%d0
    cmpi.w #99,%d0                  /* CD の曲は 99 まで */
    bls 2f
    moveq #99,%d0
2:  move.w %d0,PL_LAST
    moveq #0,%d5                    /* D5＝1 つ前の曲の位置 */
    moveq #1,%d1
    add.b TOC_DATA,%d1              /* 1 曲目がデータなら、2 曲目から */
    move.w %d1,PL_FIRST
    move.w %d0,%d4                  /* 曲の数＋1 回（最後はディスクの終わり） */
    lea TOC+4,%a2
    lea PL_TOC+4,%a3
1:  move.l %a2,%d0
    movea.l %d0,%a0
    bsr pl_lba
    cmp.l %d5,%d3
    bge 3f
    move.l %d5,%d3
3:  move.l %d3,%d5
    move.l %d3,(%a3)+
    addq.l #4,%a2
    dbra %d4,1b
    move.w PL_FIRST,%d0
    bsr pl_start_of
    move.l %d1,PL_RES
    rts
/* A0 の分・秒・フレーム（BCD）を、セクターの番号 D3 に直す。D0・D1 を壊す。 */
pl_lba:
    move.b (%a0),%d0
    jsr from_bcd
    mulu #60*75,%d0
    move.l %d0,%d3
    move.b 1(%a0),%d0
    jsr from_bcd
    mulu #75,%d0
    add.l %d0,%d3
    move.b 2(%a0),%d0
    jsr from_bcd
    ext.l %d0
    add.l %d0,%d3
    subi.l #150,%d3                 /* 0 番のセクターは 2 秒の位置 */
    rts
/* D0＝曲の番号（2 進。最後の曲＋1 も可）の始まりの位置を D1 に返す。A0 を壊す。 */
pl_start_of:
    lea PL_TOC,%a0
    move.w %d0,%d1
    add.w %d1,%d1
    add.w %d1,%d1
    move.l (%a0,%d1.w),%d1
    rts

/* ---- ドライブ ---- */
/* 通信の割り込みが、正しい返事を受け取るたびに呼ぶ（PL_ON が 0 でない間）。返事が「再生中」の絶対位置なら PL_ABS に、曲の番号なら PL_NOW に入れる。D0・D1・A0・A3 を壊す。 */
player_rx:
    cmpi.b #1,CD_RX
    bne 9f
    tst.b CD_RX+1                   /* 種類 0＝絶対位置、2＝曲の番号 */
    beq 2f
    cmpi.b #2,CD_RX+1
    bne 9f
    move.b CD_RX+2,%d0
    lsl.b #4,%d0
    or.b CD_RX+3,%d0
    move.b %d0,PL_NOW
    rts
2:
    lea CD_RX+2,%a0
    lea PL_ABS,%a3
    moveq #2,%d1
1:  move.b (%a0)+,%d0
    lsl.b #4,%d0
    or.b (%a0)+,%d0
    move.b %d0,(%a3)+
    dbra %d1,1b
9:  rts
/* D1 の位置から再生する。D0〜D2・A0 を壊す。 */
pl_play_at:
    move.l %d1,PL_POS
    jsr lba_to_msf
    move.l %d2,%d1
    lsr.l #8,%d1
    moveq #3,%d0                    /* 命令 3：この位置から再生 */
/* D0・D1 の命令を送り、鳴り始めるのを待つ状態にする。一時停止からの再開（命令 7）でも使う。 */
pl_begin:
    jsr cd_send
    move.b #1,PL_STATE
    move.b #1,PL_HOLD
    clr.b PL_EDIT
    clr.b PL_FRESH
    move.w #-1,PL_TENS
    clr.w PL_BAD
    move.w CD_SEQ,PL_SEQ
    move.b #1,PL_ON
    move.b TOC_LAST,PL_NOW
    rts
/* D0 の曲を頭から再生する。D0〜D2・A0 を壊す。 */
pl_play_track:
    move.w %d0,PL_TRK               /* 次に pl_drive が計算するまでの間も、表示と操作を今の曲に合わせる */
    bsr pl_start_of
    bra pl_play_at
/* 登録の PL_STEP 番目の曲を再生する。D0〜D2・A0 を壊す。 */
pl_play_step:
    lea PL_LIST,%a0
    move.w PL_STEP,%d1
    moveq #0,%d0
    move.b (%a0,%d1.w),%d0
    bra pl_play_track
/* 止める。D1＝次に再生を始める位置。D0・D1・A0 を壊す。 */
pl_halt:
    move.l %d1,PL_RES
    clr.b PL_STATE
    clr.b PL_HOLD
    clr.b PL_FRESH
    clr.w PL_STEP
    moveq #1,%d0                    /* 命令 1：停止 */
    moveq #0,%d1
    jmp cd_send
/* 1 フレームに 1 回。今の位置と曲を調べ、曲やディスクの終わりなら次へ進む。レジスターは全部壊す。 */
pl_drive:
    cmpi.b #1,PL_STATE
    bne 9f
    tst.b PL_HOLD
    beq 2f
    tst.b CD_PEND                   /* 命令をまだ送っていない */
    bne 8f
    move.w CD_SEQ,%d0
    sub.w PL_SEQ,%d0
    cmpi.w #4,%d0                   /* 命令の後の返事が、位置を聞いた物になるまで */
    blo 8f
    cmpi.b #1,CD_RX
    beq 1f
    cmpi.w #75*5,%d0                /* 5 秒たっても鳴らなければ、あきらめて止める */
    blo 8f
    move.l PL_POS,%d1
    bra pl_halt
1:  clr.b PL_HOLD
2:  tst.b PL_SCAN                   /* 早送りの間は、こちらで決めた位置を使う */
    bne 8f
    cmpi.b #1,CD_RX
    beq 3f
    addq.w #1,PL_BAD                /* 位置決めの間の短い切れ目もあるので、0.5 秒続いた時だけ、終わりとみなす */
    cmpi.w #30,PL_BAD
    bhs pl_stopped
    bra 8f
3:  clr.w PL_BAD
    move.w %sr,-(%sp)               /* 割り込みが書いている途中の値を読まない */
    ori.w #0x0700,%sr
    move.l PL_ABS,%d0
    move.w (%sp)+,%sr
    move.l %d0,-(%sp)
    movea.l %sp,%a0
    bsr pl_lba
    addq.l #4,%sp
    move.l %d3,PL_POS
    /* ディスクの終わり。NeoCD は、終わりを過ぎても「再生中」と返し続ける。MAME 0.276 は、目次の終わりの位置を 2 秒（150 セクター）
       早く返すので、位置だけで切ると最後の曲が短くなる。そこで、目次の終わりを過ぎたら曲の番号も聞き、最後の曲でなくなったら終わりとする。
       MAME は最後の曲のまま本当の終わりまで進み、そこを過ぎると雑音が出るので、少し手前（145 セクター）で打ち切る */
    move.w PL_LAST,%d0
    addq.w #1,%d0
    bsr pl_start_of
    cmp.l %d1,%d3
    blt 1f
    move.b #2,PL_ON
    move.b PL_NOW,%d0
    cmp.b TOC_LAST,%d0
    bne pl_over
1:  addi.l #145,%d1
    cmp.l %d1,%d3
    bge pl_over
    tst.b PL_PROG
    beq 8f
    tst.w PL_CNT
    beq 8f
    move.w PL_TRK,%d0               /* 登録した曲の終わり。最後の曲は、上のディスクの終わりと同じ */
    cmp.w PL_LAST,%d0
    beq 8f
    addq.w #1,%d0
    bsr pl_start_of
    cmp.l %d1,%d3
    bge pl_over
/* 今の位置が何番の曲かを PL_TRK に入れる。登録した順に鳴らしている間は、登録の番号のまま。 */
8:  tst.b PL_PROG
    beq 5f
    tst.w PL_CNT
    bne 9f
5:  lea PL_TOC+4,%a0
    move.l PL_POS,%d0
    move.w PL_LAST,%d2
    moveq #0,%d1
6:  cmp.l (%a0)+,%d0
    blt 7f
    addq.w #1,%d1
    cmp.w %d2,%d1
    blo 6b
7:  cmp.w PL_FIRST,%d1
    bhs 4f
    move.w PL_FIRST,%d1
4:  move.w %d1,PL_TRK
9:  rts
/* ドライブが自分で再生をやめた。FBNeo は曲の終わりごとに止まるので、次の曲まで 3 秒（225 セクター）以内なら、次の曲を始める。
   登録した順の再生と、最後の曲・曲の途中で止まった時は、下の「終わり」と同じ。D0〜D2・A0 を壊す。 */
pl_stopped:
    tst.b PL_PROG
    beq 1f
    tst.w PL_CNT
    bne pl_over
1:  move.w PL_TRK,%d0
    cmp.w PL_LAST,%d0
    bhs pl_over
    addq.w #1,%d0
    bsr pl_start_of
    move.l %d1,%d2
    sub.l PL_POS,%d2
    cmpi.l #75*3,%d2
    bls pl_play_at
/* 曲（登録した順の時）かディスクの終わりに来た。次へ進む・初めに戻る・止める。 */
pl_over:
    tst.b PL_PROG
    beq 1f
    move.w PL_CNT,%d0
    beq 1f
    addq.w #1,PL_STEP
    cmp.w PL_STEP,%d0
    bhi pl_play_step
    clr.w PL_STEP
    tst.b PL_REP
    bne pl_play_step
    bra 2f
1:  move.w PL_FIRST,%d0
    tst.b PL_REP
    bne pl_play_track
2:  move.w PL_FIRST,%d0
    bsr pl_start_of
    bra pl_halt

/* ---- 操作 ---- */
/* 1 フレームに 1 回。1P・2P のどちらでも操作できる。レジスターは全部壊す。 */
pl_input:
    moveq #5,%d0                    /* 開始ボタン：ゲームのディスクなら、読み直して始める */
    and.b STAT+1,%d0
    bne pb_start
    move.b 0x10fd98,%d4             /* 押した瞬間と、押し続けた時の連射 */
    or.b 0x10fd9e,%d4
    move.w PL_CUR,%d5
    move.w %d5,%d0
    lsl.w #3,%d0
    lea pl_buttons(%pc),%a2
    adda.w %d0,%a2                  /* A2＝今のボタンの {横, 縦, 上・下・左・右の行き先} */
    lea 4(%a2),%a0
    moveq #3,%d1
1:  move.b (%a0)+,%d0
    lsr.b #1,%d4                    /* ビット 0〜3＝上・下・左・右 */
    bcs 2f
    dbra %d1,1b
    bra 4f
2:  ext.w %d0
    tst.b PL_PAD                    /* 小窓が閉じている時は、NUMBER KEY の左は START へ */
    bne 3f
    cmpi.w #10,%d0
    blo 3f
    moveq #1,%d0
3:  move.w %d0,PL_CUR
    clr.b PL_SCAN
    bra pl_hand_at
/* A ボタン。早戻し・早送りは押している間、ほかは押した瞬間。 */
4:  move.b 0x10fd96,%d6
    or.b 0x10fd9c,%d6
    clr.b PL_SCAN
    cmpi.w #7,%d5
    blo 5f
    cmpi.w #8,%d5
    bls pl_scan
5:  move.b 0x10fd97,%d0
    or.b 0x10fd9d,%d0
    btst #4,%d0
    beq 9f
    add.w %d5,%d5
    move.w pl_jobs(%pc,%d5.w),%d0
    jmp pl_jobs(%pc,%d0.w)
9:  rts
pl_jobs:
    .word pb_memory-pl_jobs,pb_start-pl_jobs,pb_play-pl_jobs,pb_stop-pl_jobs,pb_pause-pl_jobs,pb_prev-pl_jobs,pb_next-pl_jobs
    .word 9b-pl_jobs,9b-pl_jobs,pb_pad-pl_jobs,pb_prog-pl_jobs
    .rept 10
    .word pb_num-pl_jobs
    .endr
    .word pb_ten-pl_jobs,pb_cancel-pl_jobs
/* ボタンごとの、指先の位置（ドット）と、上・下・左・右を押した時の行き先。
   0 MEMORY、1 START、2 再生、3 停止、4 一時停止、5 前、6 次、7 早戻し、8 早送り、9 NUMBER KEY、10 PROGRAM、11〜19＝1〜9、20＝0、21＝+10、22 CANCEL */
    .macro BTN x,y,u,d,l,r
    .word \x,\y
    .byte \u,\d,\l,\r
    .endm
pl_buttons:
    BTN 62,42,0,0,0,1
    BTN 136,42,1,1,0,2
    BTN 250,42,2,3,1,2
    BTN 224,58,2,5,1,4
    BTN 276,58,2,6,3,4
    BTN 224,74,3,7,1,6
    BTN 276,74,4,8,5,6
    BTN 224,90,5,9,1,8
    BTN 276,90,6,9,7,8
    BTN 250,106,7,9,10,9
    BTN 146,106,1,12,0,9
    BTN 118,122,10,14,11,12
    BTN 148,122,10,15,11,13
    BTN 178,122,10,16,12,13
    BTN 118,138,11,17,14,15
    BTN 148,138,12,18,14,16
    BTN 178,138,13,19,15,16
    BTN 118,154,14,20,17,18
    BTN 148,154,15,21,17,19
    BTN 178,154,16,21,18,19
    BTN 118,170,17,22,20,21
    BTN 164,170,18,22,20,21
    BTN 146,186,21,22,22,9
/* 早戻し・早送り。D5＝7（早戻し）か 8（早送り）、D6＝押しているボタン。再生中だけ。 */
pl_scan:
    btst #4,%d6
    beq 9f
    cmpi.b #1,PL_STATE
    bne 9f
    moveq #9,%d0
    sub.w %d5,%d0
    move.b %d0,PL_SCAN              /* 1＝早送り、2＝早戻し */
    moveq #0,%d0
    move.w PL_TIME,%d0
    divu #5,%d0
    swap %d0
    tst.w %d0
    bne 9f
    /* 動ける範囲：登録した順の時は今の曲の中、ふだんはディスク全体 */
    move.w PL_FIRST,%d3
    move.w PL_LAST,%d4
    tst.b PL_PROG
    beq 1f
    tst.w PL_CNT
    beq 1f
    move.w PL_TRK,%d3
    move.w %d3,%d4
1:  move.l PL_POS,%d2
    cmpi.w #8,%d5
    beq 2f
    move.w %d3,%d0
    bsr pl_start_of
    subi.l #PL_SKIP,%d2
    cmp.l %d1,%d2
    bge 3f
    move.l %d1,%d2
    bra 3f
2:  move.w %d4,%d0
    addq.w #1,%d0
    bsr pl_start_of
    subi.l #38,%d1                  /* 終わりの半秒手前で止まり、離すとそこから終わりまで鳴る */
    addi.l #PL_SKIP,%d2
    cmp.l %d1,%d2
    ble 3f
    move.l %d1,%d2
3:  move.l %d2,%d1
    bra pl_play_at
9:  rts
/* START のボタンと、コントローラーのスタート。音楽 CD では何もしない。 */
pb_start:
    tst.b TOC_DATA
    beq 9b
    bra player_exit
pb_play:
    tst.b PL_STATE
    beq 1f
    eori.b #1,PL_REP                /* 鳴っている間と一時停止の間は、繰り返しの切り替え */
    bra pl_rep_draw
1:  move.w PL_FIRST,%d0
    cmp.w PL_LAST,%d0
    bhi 9f                          /* 鳴らせる曲が無い */
    tst.b PL_PROG
    beq 2f
    tst.w PL_CNT
    beq 2f
    clr.w PL_STEP
    bra pl_play_step
2:  move.l PL_RES,%d1
    bra pl_play_at
pb_stop:
    move.w #-1,PL_TENS
    tst.b PL_STATE
    beq 9f
    move.l PL_POS,%d1
    bra pl_halt
pb_pause:
    move.b PL_STATE,%d0
    beq 9f
    subq.b #1,%d0
    bne 1f
    move.b #2,PL_STATE
    moveq #6,%d0                    /* 命令 6：一時停止 */
    moveq #0,%d1
    jmp cd_send
1:  moveq #7,%d0                    /* 命令 7：再開 */
    moveq #0,%d1
    bra pl_begin
pb_next:
    tst.b PL_STATE
    beq 9f
    tst.b PL_PROG
    beq 1f
    move.w PL_CNT,%d0
    beq 1f
    move.w PL_STEP,%d1
    addq.w #1,%d1
    cmp.w %d0,%d1
    bhs 9f
    move.w %d1,PL_STEP
    bra pl_play_step
1:  move.w PL_TRK,%d0
    cmp.w PL_LAST,%d0
    bhs 9f
    addq.w #1,%d0
    bra pl_play_track
9:  rts
pb_prev:
    tst.b PL_STATE
    beq 9b
    move.w PL_TRK,%d0
    bsr pl_start_of
    move.l PL_POS,%d2
    sub.l %d1,%d2
    cmpi.l #PL_BACK,%d2
    bgt pl_play_track               /* 曲の途中：今の曲の頭へ */
    tst.b PL_PROG
    beq 1f
    tst.w PL_CNT
    beq 1f
    tst.w PL_STEP
    beq pl_play_step
    subq.w #1,PL_STEP
    bra pl_play_step
1:  cmp.w PL_FIRST,%d0
    bls pl_play_track
    subq.w #1,%d0
    bra pl_play_track
/* 番号の小窓を開く・閉じる。 */
pb_pad:
    eori.b #1,PL_PAD
/* 小窓と、NUMBER KEY・CLOSE の字を、PL_PAD に合わせて描く。D0〜D4・A0・A1 を壊す。 */
pl_pad_draw:
    lea pl_row_num(%pc),%a0
    moveq #0,%d4
    tst.b PL_PAD
    beq 1f
    lea pl_row_close(%pc),%a0
    moveq #7,%d4
1:  moveq #6,%d0
    bsr pl_row
    moveq #PS_PAD,%d0
    moveq #5,%d1
    move.w #PL_PADX,%d2
    move.w #PL_PADY,%d3
    bra pl_place
/* PROGRAM：入れる・切る。登録は消える。 */
pb_prog:
    tst.b PL_STATE
    beq 1f
    move.l PL_POS,%d1
    bsr pl_halt
1:  eori.b #1,PL_PROG
    move.b PL_PROG,%d0
    move.b %d0,PL_EDIT
    eori.b #1,%d0
    move.b %d0,PL_FRESH             /* 切った時は、曲の数と全体の長さの表示に戻す */
    clr.w PL_CNT
    clr.w PL_STEP
    clr.l PL_SUM
    clr.b PL_MSG
    move.w #-1,PL_TENS
9:  rts
/* 数字のボタン。 */
pb_num:
    move.w PL_CUR,%d0
    subi.w #10,%d0                  /* 11〜20 番のボタンが、1〜9 と 10（＝0） */
    cmpi.w #10,%d0
    bne 1f
    moveq #0,%d0
1:  move.w PL_TENS,%d1
    bmi 2f
    mulu #10,%d1
    add.w %d1,%d0
2:  cmp.w PL_FIRST,%d0              /* 無い曲と、データのトラックは受け付けない */
    blo 9b
    cmp.w PL_LAST,%d0
    bhi 9b
    tst.b PL_PROG
    beq pl_play_track
    /* 登録する。99 件で満杯の時は、鳴っている曲も止めない */
    cmpi.w #99,PL_CNT
    bhs 9b
    move.w %d0,%d3
    tst.b PL_STATE
    beq 3f
    move.l PL_POS,%d1
    bsr pl_halt
3:  move.w PL_CNT,%d2
    lea PL_LIST,%a0
    move.b %d3,(%a0,%d2.w)
    addq.w #1,PL_CNT
    move.w %d3,%d0
    bsr pl_length
    add.l %d2,PL_SUM
    move.b #1,PL_EDIT
    clr.b PL_FRESH
    move.w #-1,PL_TENS
    move.b #32,PL_MSG               /* 約 0.5 秒、入れた曲を出す */
    rts
/* D0 の曲の長さを D2 に返す。D0・D1・A0 を壊す。 */
pl_length:
    bsr pl_start_of
    move.l %d1,%d2
    neg.l %d2
    addq.w #1,%d0
    bsr pl_start_of
    add.l %d1,%d2
    rts
/* +10：十の位を 1 つ進める。曲の数を超えたら 0 に戻す。鳴っていれば止める。 */
pb_ten:
    tst.b PL_STATE
    beq 1f
    move.l PL_POS,%d1
    bsr pl_halt
1:  clr.b PL_FRESH
    clr.b PL_MSG
    move.w PL_TENS,%d0
    bpl 2f
    moveq #0,%d0
2:  addq.w #1,%d0
    move.w %d0,%d1
    mulu #10,%d1
    cmp.w PL_LAST,%d1
    bls 3f
    moveq #0,%d0
3:  move.w %d0,PL_TENS
    tst.b PL_PROG
    beq 4f
    move.b #1,PL_EDIT
4:  rts
/* CANCEL：十の位を取り消す。選んでいなければ、最後に登録した曲を消す。 */
pb_cancel:
    tst.w PL_TENS
    bmi 1f
    move.w #-1,PL_TENS
    rts
1:  tst.b PL_PROG
    beq 4b
    tst.b PL_STATE
    bne 4b
    move.w PL_CNT,%d1
    beq 4b
    subq.w #1,%d1
    move.w %d1,PL_CNT
    lea PL_LIST,%a0
    moveq #0,%d0
    move.b (%a0,%d1.w),%d0
    bsr pl_length
    sub.l %d2,PL_SUM
    move.b #1,PL_EDIT
    clr.b PL_MSG
    rts
/* セーブデータの管理画面へ行き、終わったらこの画面に戻す。曲は鳴ったまま。 */
pb_memory:
    jsr sprites_clear               /* MAME は SPR_OFF でスプライトが消えないので、画面の外へ動かす */
    bsr memory_screen
    move.b #0,VIDEO_ON              /* 1 回の垂直帰線では描き終わらないので、描いている途中を見せない */
    jsr fix_clear
    bsr pl_draw                     /* 全部描き直す */
    bsr pl_rep_draw
    bsr pl_show
    jsr wait_vblank
    move.b #1,VIDEO_ON
    rts
/* ゲームを始める。使ったメモリーを 0 に戻してから、ディスクの読み込みへ進む。絵の無いタイルを出すゲームに、この画面の絵が見えないようにするため。戻らない。 */
player_exit:
    move.w #0x2700,%sr
    move.b #0,VIDEO_ON
    move.b #1,SPR_OFF
    clr.b PL_ON
    lea SP_BUF,%a0
    move.l #PL_BYTES,%d0
    jsr sp_clear
    move.w #1,VSTEP                 /* 使ったスプライトのタイルの表 */
    move.w #64,VADDR
    move.w #PS_HAND*64-1,%d0
1:  move.w #0,VDATA
    dbra %d0,1b
    move.b #2,UP_KIND               /* スプライトの絵 */
    clr.b UP_BANK
    clr.l UP_DEST
    move.l #SP_BUF,UP_SRC
    move.l #PL_BYTES,UP_SIZE
    jsr upload
    move.l #0x20*64,%d0             /* FIX の絵 $20〜$1FF */
    lea SP_BUF,%a0
    move.l #(0x200-0x20)*32,%d1
    jsr fix_upload
    jmp reset_same_disc

/* ---- 表示 ---- */
/* 画面全体を描く。割り込みを止めているか、垂直帰線の処理が VRAM を使わない時に呼ぶ。レジスターは全部壊す。 */
pl_draw:
    lea pl_screen(%pc),%a0
    moveq #PS_SCREEN,%d0
    moveq #19,%d1
    moveq #13,%d2
    move.w #PC_WALL,%d3
    bsr pl_tiles
    moveq #PS_SCREEN,%d0
    moveq #19,%d1
    moveq #0,%d2
    moveq #0,%d3
    moveq #14,%d4
    bsr pl_place
    moveq #0,%d0                    /* ロボットと CD。管理画面から戻った時は、出していた姿勢のまま描く（一時停止の間に姿勢が変わらないように） */
    move.b PL_ROB,%d0
    bne 1f
    moveq #1,%d0                    /* 最初の 1 回は、立っている絵 */
    move.b %d0,PL_ROB
1:  subq.w #1,%d0
    bsr pl_robot_draw
    lea pl_pad(%pc),%a0
    moveq #PS_PAD,%d0
    moveq #5,%d1
    moveq #6,%d2
    move.w #PC_PANEL,%d3
    bsr pl_tiles
    bsr pl_pad_draw
    lea pl_hand(%pc),%a0
    moveq #PS_HAND,%d0
    moveq #0,%d1
    moveq #0,%d2
    move.w #PC_HAND,%d3
    bsr pl_tiles
/* 指のカーソルを、PL_CUR のボタンに置く。D0〜D4・A0・A1・A2 を壊す。 */
pl_hand_at:
    move.w PL_CUR,%d0
    lsl.w #3,%d0
    lea pl_buttons(%pc),%a2
    adda.w %d0,%a2
    move.w (%a2)+,%d2
    move.w (%a2)+,%d3
    moveq #PS_HAND,%d0
    moveq #0,%d1
    moveq #1,%d4
/* スプライトを置く。D0＝最初の番号、D1＝列の数−1、D2・D3＝左上の横・縦、D4＝段の数（0＝出さない）。D0〜D3・A1 を壊す。 */
pl_place:
    lea VDATA,%a1
    move.w #0x200,VSTEP             /* 縮小率・縦・横の 3 つの表は $200 語ずつ離れている */
    addi.w #0x8000,%d0
    neg.w %d3
    addi.w #496,%d3
    lsl.w #7,%d3
    or.w %d4,%d3
    lsl.w #7,%d2
1:  move.w %d0,VADDR
    addq.w #1,%d0
    move.w #0x0fff,(%a1)            /* 等倍 */
    move.w %d3,(%a1)
    move.w %d2,(%a1)
    addi.w #16*128,%d2
    dbra %d1,1b
    move.w #1,VSTEP
    rts
/* タイルの表を書く。A0＝表（縦に並ぶ。上位 4 ビット＝色の組に足す数）、D0＝最初のスプライト、D1＝列の数−1、D2＝段の数−1、D3＝色の組。
   D0・D1・D4・D5・A0・A1 を壊す。 */
pl_tiles:
    lea VDATA,%a1
    move.w #1,VSTEP
    lsl.w #6,%d0
1:  move.w %d0,VADDR
    move.w %d2,%d4
2:  move.w (%a0)+,%d5
    move.w %d5,-(%sp)
    andi.w #0x0fff,%d5
    move.w %d5,(%a1)
    move.w (%sp)+,%d5
    andi.w #0xf000,%d5
    lsr.w #4,%d5
    add.w %d3,%d5
    move.w %d5,(%a1)
    dbra %d4,2b
    addi.w #64,%d0
    dbra %d1,1b
    rts
/* 右の板の 1 段（7 枚）を、A0 のタイルに替える。D0＝段。D0・D1・A0 を壊す。 */
pl_row:
    add.w %d0,%d0
    addi.w #(PS_SCREEN+12)*64,%d0   /* 板は 12 列目から */
    moveq #6,%d1
1:  move.w %d0,VADDR
    move.w (%a0)+,VDATA
    addi.w #64,%d0
    dbra %d1,1b
    rts
/* 再生ボタンの、繰り返しの印。 */
pl_rep_draw:
    lea pl_row_play(%pc),%a0
    tst.b PL_REP
    beq 1f
    lea pl_row_rep(%pc),%a0
1:  moveq #2,%d0
    bra pl_row
/* タイルの色の組だけを替える。D0＝最初のスプライト、D1＝段、D2＝列の数−1、D3＝色の組。D0・D2 を壊す。 */
pl_tint:
    lsl.w #6,%d0
    add.w %d1,%d0
    add.w %d1,%d0
    addq.w #1,%d0
1:  move.w %d0,VADDR
    move.w %d3,VDATA
    addi.w #64,%d0
    dbra %d2,1b
    rts
/* 記号を赤くするボタン：{最初のスプライト, 段, 列の数−1} */
pl_lamps:
    .word PS_SCREEN+12,2,6          /* 再生 */
    .word PS_SCREEN+16,3,2          /* 一時停止 */
    .word PS_SCREEN+16,5,2          /* 早送り */
    .word PS_SCREEN+12,5,2          /* 早戻し */
    .word PS_PAD,0,5                /* PROGRAM */
/* ロボットと頭の上の CD を描いて、置く。D0＝絵の番号（pl_robot の順）。D0〜D5・A0〜A2 を壊す。 */
pl_robot_draw:
    mulu #8+PL_RW*PL_RH*2+PL_DW*PL_DH*2,%d0
    lea pl_robot(%pc),%a2
    adda.l %d0,%a2
    lea 8(%a2),%a0
    moveq #PS_ROBOT,%d0
    moveq #PL_RW-1,%d1
    moveq #PL_RH-1,%d2
    move.w #PC_ROBOT,%d3
    bsr pl_tiles
    moveq #PS_DISC,%d0              /* A0 は、続けて CD の表を指している */
    moveq #PL_DW-1,%d1
    moveq #PL_DH-1,%d2
    move.w #PC_DISC,%d3
    bsr pl_tiles
    moveq #PS_ROBOT,%d0
    moveq #PL_RW-1,%d1
    move.w (%a2)+,%d2
    move.w (%a2)+,%d3
    moveq #PL_RH,%d4
    bsr pl_place
    moveq #PS_DISC,%d0
    moveq #PL_DW-1,%d1
    move.w (%a2)+,%d2
    move.w (%a2)+,%d3
    moveq #PL_DH,%d4
    bra pl_place

/* 1 フレームに 1 回。表示窓・ボタンの色・ロボットを、今の状態に合わせる。レジスターは全部壊す。 */
pl_show:
    /* 赤くするボタン。D7 のビット 0〜4 が pl_lamps の順 */
    moveq #0,%d7
    move.w PL_TIME,%d6
    btst #PL_BLINK,%d6
    bne 2f
    move.b PL_STATE,%d0
    beq 2f
    subq.b #1,%d0
    bne 1f
    addq.w #1,%d7
    bra 2f
1:  addq.w #2,%d7
2:  move.b PL_SCAN,%d0              /* 1＝早送り、2＝早戻し */
    lsl.b #2,%d0
    or.b %d0,%d7
    tst.b PL_PROG
    beq 3f
    bset #4,%d7
3:  lea pl_lamps(%pc),%a0
    moveq #4,%d5
4:  move.w (%a0)+,%d0
    move.w (%a0)+,%d1
    move.w (%a0)+,%d2
    move.w #PC_PANEL,%d3
    lsr.w #1,%d7
    bcc 5f
    move.w #PC_RED,%d3
5:  bsr pl_tint
    dbra %d5,4b
    /* ロボット：止まっている間は立ったままで、ときどきまばたきだけする。再生の間は、命令を送った時から踊り、頭の CD が回る。一時停止の間は、その姿勢のまま止まる */
    cmpi.b #2,PL_STATE
    beq 7f
    moveq #0,%d0                    /* D0＝出す絵の番号 */
    cmpi.b #1,PL_STATE
    beq 1f
    clr.w PL_DCNT
    move.w %d6,%d1                  /* 256 フレームのうち 8 フレームだけ、目を閉じる */
    andi.w #255,%d1
    cmpi.w #8,%d1
    bhs 3f
    moveq #1,%d0
    bra 3f
1:  move.w PL_DCNT,%d0
    move.w %d0,%d1
    addq.w #1,%d1
    cmpi.w #PL_BEAT*PL_DANCE,%d1
    blo 2f
    moveq #0,%d1
2:  move.w %d1,PL_DCNT
    divu #PL_BEAT,%d0
    andi.l #0xffff,%d0
    addq.w #2,%d0                   /* 踊りの絵は 2 番から */
    move.w PL_DCNT,%d1              /* CD の色は 4 フレームごとに 1 つずらす。12 回で 1 周。踊りの 1 周は 108 フレームで 4 の倍数なので、周の変わり目でも間隔は同じ */
    andi.w #3,%d1
    bne 3f
    move.w PL_SPIN,%d1
    addq.w #1,%d1
    cmpi.w #12,%d1
    blo 5f
    moveq #0,%d1
5:  move.w %d1,PL_SPIN
    add.w %d1,%d1
    lea pl_spin(%pc),%a0
    adda.w %d1,%a0
    lea PALETTE+20*32+2,%a1         /* 色の組 20 の 1 番から 12 色 */
    moveq #5,%d1
4:  move.l (%a0)+,(%a1)+
    dbra %d1,4b
3:  move.b PL_ROB,%d1               /* 前と同じ絵なら描かない */
    addq.b #1,%d0
    cmp.b %d1,%d0
    beq 7f
    move.b %d0,PL_ROB
    subq.b #1,%d0
    bsr pl_robot_draw
7:  bsr pl_window
    /* ゲームのディスクの時だけ、スタートで始められる事を出す */
    tst.b TOC_DATA
    beq 9f
    lea pl_push(%pc),%a0
    btst #PL_BLINK,PL_TIME+1
    beq 1f
    lea pl_push_off(%pc),%a0
1:  FIXAT 11,26,%d0
    moveq #0,%d1
    bra pl_text
9:  rts
pl_push:
    .asciz "PUSH START BUTTON"
pl_push_off:
    .asciz "                 "
    .even
/* A0 の字（0 で終わる）を、FIX の表の D0 から横へ書く。D1＝色の組の語。D2・A0 を壊す。 */
pl_text:
    move.w #32,VSTEP
    move.w %d0,VADDR
1:  moveq #0,%d2
    move.b (%a0)+,%d2
    beq 2f
    tst.b %d2
    bpl 3f
    addi.w #0x100,%d2               /* 仮名の絵は、タイル $100＋番号 */
3:  or.w %d1,%d2
    move.w %d2,VDATA
    bra 1b
2:  move.w #1,VSTEP
    rts
/* 表示窓の 8 桁と印を決めて書く。レジスターは全部壊す。 */
pl_window:
    lea PL_OUT,%a2
    moveq #0,%d5                    /* D5＝出す時間（セクターの数） */
    tst.b PL_STATE
    beq 2f
    /* 再生中と一時停止中：曲の番号と、曲の頭からの時間 */
    move.w PL_TRK,%d0
    bsr pl_start_of
    move.l PL_POS,%d5
    sub.l %d1,%d5
    bpl 1f
    moveq #0,%d5
1:  bsr pl_two
    bra 6f
2:  tst.w PL_TENS
    bmi 3f
    /* +10 の後：十の位と横線 */
    move.w PL_TENS,%d0
    move.b %d0,(%a2)+
    move.b #10,(%a2)+
    btst #PL_BLINK,PL_TIME+1
    beq 5f
    move.w #0x0b0b,-2(%a2)
    bra 5f
3:  tst.b PL_FRESH
    beq 4f
    move.w PL_LAST,%d0              /* まだ何もしていない：曲の数と、全体の長さ */
    bsr pl_two
    move.w PL_LAST,%d0
    addq.w #1,%d0
    bsr pl_start_of
    move.l %d1,%d5
    addi.l #150,%d5                 /* ディスクの終わりの位置は、先頭の 2 秒を引いた値。本物は、引く前の値を出す */
    bra 7f
4:  tst.b PL_EDIT
    beq 8f
    tst.b PL_MSG
    beq 10f
    subq.b #1,PL_MSG                /* 登録したばかり：入れた曲と、その順番 */
    lea PL_LIST-1,%a0
    move.w PL_CNT,%d1
    moveq #0,%d0
    move.b (%a0,%d1.w),%d0
    bsr pl_two
    move.w PL_CNT,%d0
    bsr pl_two
    move.l PL_SUM,%d5
    bra 11f
10: moveq #1,%d0                    /* 登録を待っている：01 と、次の順番を点滅 */
    bsr pl_two
5:  tst.b PL_EDIT
    beq 7f
    move.l PL_SUM,%d5
    move.w PL_CNT,%d0
    addq.w #1,%d0
    cmpi.w #99,%d0                  /* 99 件で満杯の時は、99 のまま */
    bls 9f
    moveq #99,%d0
9:  bsr pl_two
    btst #PL_BLINK,PL_TIME+1
    beq 11f
    move.l #0x0b0b0b0b,PL_OUT
    bra 11f
8:  moveq #0,%d0                    /* 止めた後 */
    bsr pl_two
6:  tst.b PL_PROG                   /* INDEX：登録した順の時は順番、ふだんは横線 */
    beq 7f
    tst.w PL_CNT
    beq 7f
    moveq #0,%d0
    tst.b PL_STATE
    beq 1f
    move.w PL_STEP,%d0
    addq.w #1,%d0
1:  bsr pl_two
    bra 11f
7:  move.b #10,(%a2)+
    move.b #10,(%a2)+
11: cmpi.l #(99*60+59)*75,%d5       /* 2 桁の分で表せる 99:59 まで。登録した曲の合計は、これを超える事がある */
    bls 9f
    move.l #(99*60+59)*75,%d5
9:  divu #75,%d5                    /* 時間：秒に直してから、分と秒に分ける */
    andi.l #0xffff,%d5
    divu #60,%d5
    move.w %d5,%d0
    bsr pl_two
    swap %d5
    move.w %d5,%d0
    bsr pl_two
    /* 書く */
    lea PL_OUT,%a2
    lea pl_digits(%pc),%a3
    lea VDATA,%a1
    moveq #7,%d4
12: moveq #0,%d1
    move.b (%a2)+,%d1
    lsl.w #2,%d1
    addi.w #PF_DIGIT,%d1            /* 数字 1 つは 4 枚：左上・左下・右上・右下 */
    move.w (%a3)+,%d0
    move.w %d0,VADDR
    move.w %d1,(%a1)
    addq.w #1,%d1
    move.w %d1,(%a1)
    addq.w #1,%d1
    addi.w #32,%d0
    move.w %d0,VADDR
    move.w %d1,(%a1)
    addq.w #1,%d1
    move.w %d1,(%a1)
    dbra %d4,12b
    /* 印：再生、繰り返し（2 枚）、一時停止。出さない所は空白 */
    move.w #32,VSTEP
    FIXAT 25,19,VADDR
    move.w #0xff,%d2
    move.w %d2,%d0
    tst.b PL_STATE
    beq 13f
    move.w #PF_ICON,%d0
13: move.w %d0,(%a1)
    move.w %d2,(%a1)
    move.w %d2,%d0
    move.w %d2,%d1
    tst.b PL_REP
    beq 14f
    move.w #PF_ICON+1,%d0
    move.w #PF_ICON+2,%d1
14: move.w %d0,(%a1)
    move.w %d1,(%a1)
    FIXAT 33,19,VADDR
    cmpi.b #2,PL_STATE
    bne 15f
    move.w #PF_ICON+3,%d2
15: move.w %d2,(%a1)
    move.w #1,VSTEP
    FIXAT 30,22,VADDR               /* 分と秒の間の点。数字の印の 5 番目を、緑で */
    move.w #PF_DIGIT+52,(%a1)
    rts
/* D0（0〜99）を 2 桁に分けて (A2)+ へ入れる。D0 を壊す。 */
pl_two:
    andi.l #0xffff,%d0
    divu #10,%d0
    move.b %d0,(%a2)+
    swap %d0
    move.b %d0,(%a2)+
    rts
pl_digits:                          /* 8 桁の、FIX の表の番地（左上） */
    .irp c,25,27,32,34
    .word 0x7002+\c*32+16
    .endr
    .irp c,26,28,31,33
    .word 0x7002+\c*32+22
    .endr
    .include "memory.s"
    .include "card_ask_cd.s"        /* ゲーム中の、保存と読み込みの失敗の案内。memory.s の字と文も使う */
    .balign 4
pl_tiles_z:                         /* 圧縮したスプライトのタイル */
    .incbin "player_tiles.dat"
    .balign 4
    .if PL_BYTES&63                 /* sp_clear は 64 バイト単位でしか消せない */
    .error "PL_BYTES が 64 の倍数ではありません"
    .endif
