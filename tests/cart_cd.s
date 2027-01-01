/* ネオジオ CD だけのテスト。cart.s が、CD_DISC を定義した時に読み込む。
   ディスクの中身（ファイルの名前・大きさ・転送先）は run_tests.py の build_disc と同じにする。 */
    .equ UP_KIND,0x10feda           /* UPLOAD の引数：種類・バンク・先・元・大きさ */
    .equ UP_BANK,0x10fedb
    .equ UP_DEST,0x10fef4
    .equ UP_SRC,0x10fef8
    .equ UP_SIZE,0x10fefc
    .equ CDDA_ARG,0x101030          /* CD-DA の命令。selftest.lua が書く */
    .equ USER_N,0x101032            /* cmd_user が、ユーザーモードから戻って来た回数 */
    .equ AREA,0xe00000              /* 転送領域。FIX・PCM・Z80 は奇数番地の 1 バイトずつ、スプライトは語のまま見える */
    .equ LOAD_TO,0x30000            /* プログラムのファイルを読む先 */
    .equ MORE_SIZE,3000             /* IPL.TXT で読む MORE.PRG の大きさ（2 セクター） */
    .equ DATA_A_SIZE,5000           /* LOADFILEX で読む DATA_A.PRG の大きさ（3 セクター） */

/* 転送領域の中身をまとめた数を記録する。req＝メモリーを借りる番地の下位、kind＝領域の種類、at＝領域の中の番地、step＝次の 1 バイトまでの間隔、
   reg と bank＝バンクを選ぶ番地と番号（要る時だけ） */
    .macro AREA_SUM req,kind,at,step,size,slot,reg=0,bank=0
      move.w %sr,-(%sp)             /* 本物の BIOS は、途中で割り込みが入ると合計が変わる事があるので、止めて測る */
      ori.w #0x700,%sr
      .if \reg
      move.b #\bank,\reg
      .endif
      move.b #0,0xff0100+\req
      move.b #\kind,0xff0105
      movea.l #AREA+\at,%a0
      move.w #\size-1,%d1
      moveq #\step,%d3
      bsr area_sum
      move.b #0,0xff0120+\req       /* 返す */
      .if \reg
      move.b #0,\reg
      .endif
      move.w (%sp)+,%sr
      LOG \slot,%d0
    .endm
/* A0 から D3 バイトおきに D1＋1 個を、byte_sum と同じ計算で 1 つの数にする。 */
area_sum:
    moveq #0,%d0
    moveq #0,%d2
1:  move.b (%a0),%d2
    move.l %d0,%d4
    lsl.l #5,%d0
    add.l %d4,%d0
    add.l %d2,%d0
    adda.l %d3,%a0
    move.b #0,WD
    dbra %d1,1b
    rts

/* 起動の時に、IPL.TXT のとおりに読まれたか */
test_ipl:
    lea LOAD_TO,%a0
    move.l #MORE_SIZE,%d1
    bsr byte_sum
    LOG S_IPL_PRG,%d0
    AREA_SUM 0x29,5,0x0801,2,1024,S_IPL_FIX
    AREA_SUM 0x21,0,0xa000,1,4096,S_IPL_SPR
    AREA_SUM 0x23,1,0xf001,2,1024,S_IPL_PCM
    AREA_SUM 0x27,4,0x8001,2,512,S_IPL_Z80
    rts

/* ゲームの途中の読み込み：ファイルの一覧を渡して呼ぶ */
cmd_load:
    movem.l registers(%pc),%d0-%d7/%a0-%a5
    lea list_a(%pc),%a0
    jsr 0xc00564                    /* LOADFILEX：ローディング画面を出さない */
    movem.l %d0-%d7/%a0-%a5,CARD_BUF
    lea registers(%pc),%a0          /* A0（一覧の番地）のほかが、元のままか */
    lea CARD_BUF,%a1
    move.l 32(%a0),32(%a1)
    moveq #13,%d0
    moveq #0,%d1
1:  cmpm.l (%a0)+,(%a1)+
    beq 2f
    addq.l #1,%d1
2:  dbra %d0,1b
    LOG S_LOAD_REGS,%d1
    moveq #0,%d0                    /* ゲームが割り込みを受け持つ状態に戻っているか（ビット 7）と、垂直帰線のベクター */
    move.b SYSMODE,%d0
    andi.b #0x80,%d0
    swap %d0
    cmpi.l #vblank,0x68
    bne 3f
    move.w #1,%d0
3:  LOG S_LOAD_MODE,%d0
    lea LOAD_TO,%a0
    move.l #DATA_A_SIZE,%d1
    bsr byte_sum
    LOG S_LOAD_A,%d0
    lea list_b(%pc),%a0
    jsr 0xc00552                    /* LOADFILE：ローディング画面を出す */
    AREA_SUM 0x29,5,0x3001,2,1024,S_LOAD_B
    rts
list_a:
    .ifndef REAL_BIOS               /* 無いファイルが混ざっていても、次へ進む。本物は、ここで止まるので調べない */
    .asciz "NOTHERE.PRG"
    .byte 0
    .even
    .long LOAD_TO
    .endif
    .asciz "DATA_A.PRG"
    .byte 0
    .even
    .long LOAD_TO
    .byte 0,0
list_b:
    .asciz "DATA_B.FIX"
    .byte 0
    .even
    .long 0x3000                    /* 転送領域の中の番地 */
    .byte 0,0

/* メインメモリーから、ほかのメモリーへの転送。元のデータは、起動の時に読んだ MORE.PRG */
    .macro UP kind,bank,dest,size
      move.b #\kind,UP_KIND
      move.b #\bank,UP_BANK
      move.l #\dest,UP_DEST
      move.l #LOAD_TO,UP_SRC
      move.l #\size,UP_SIZE
      jsr 0xc00546
    .endm
cmd_upload:
    movem.l registers(%pc),%d0-%d7/%a0-%a5
    UP 6,0,0x200,64                 /* 色の表 */
    movem.l %d0-%d7/%a0-%a5,CARD_BUF
    lea registers(%pc),%a0
    lea CARD_BUF,%a1
    moveq #13,%d0
    moveq #0,%d1
1:  cmpm.l (%a0)+,(%a1)+
    beq 2f
    addq.l #1,%d1
2:  dbra %d0,1b
    LOG S_UP_REGS,%d1
    LOG S_UP_DEST,UP_DEST           /* 次に書く場所まで進む */
    lea 0x400200,%a0
    moveq #64,%d1
    bsr byte_sum
    LOG S_UP_PAL,%d0
    UP 1,0,0x8000,512
    AREA_SUM 0x29,5,0x8001,2,512,S_UP_FIX
    UP 2,0,0xffe00,1024             /* バンクの境目をまたぐ。前の半分はバンク 0 の終わり、後ろの半分はバンク 1 の頭にある */
    AREA_SUM 0x21,0,0xffe00,1,512,S_UP_SPR0,0xff01a1,0
    AREA_SUM 0x21,0,0,1,512,S_UP_SPR,0xff01a1,1
    UP 4,0,0xffe00,512
    AREA_SUM 0x23,1,0xffe01,2,256,S_UP_PCM0,0xff01a3,0
    AREA_SUM 0x23,1,1,2,256,S_UP_PCM,0xff01a3,1
    lea pat_data(%pc),%a0           /* PCM の番地の表の書き換え。元だけが違うので、ここで呼ぶ */
    move.b #5,UP_KIND
    move.b #0,UP_BANK
    move.l #0x10000,UP_DEST
    move.l %a0,UP_SRC
    move.l #12,UP_SIZE
    jsr 0xc00546
    AREA_SUM 0x27,4,0xa001,2,9,S_UP_PAT
    rts
pat_data:                           /* Z80 の $5000 番地：1 つ目の音 $0010〜$0030、2 つ目の音 $0040〜$0080（÷256 の番地） */
    .word 0x5000,0x0010,0x0030,0x0040,0x0080,0

cmd_cdda:
    move.w CDDA_ARG,%d0
    jmp 0xc0056a
/* CD-DA の命令を、ユーザーモード（SR のビット 13 が 0）で呼ぶ。Viewpoint が、起動の時にこの形で一時停止を呼ぶ。
   BIOS の中に特権命令があると、特権違反の例外になって戻って来ない。戻って来た回数を USER_N に数える。 */
cmd_user:
    move.l #user_back,0x80          /* TRAP #0 のベクター。$80 から後ろは、いつもゲームの RAM が見える */
    lea -0x200(%sp),%a0             /* ユーザーモードのスタックは、今のスタックから離れた所に置く */
    move.l %a0,%usp
    move.w CDDA_ARG,%d0
    andi.w #0xdfff,%sr              /* ここからユーザーモード */
    jsr 0xc0056a
    trap #0                         /* スーパーバイザーモードに戻る */
    addq.w #1,USER_N
    rts
user_back:
    ori.w #0x2000,(%sp)
    rte
/* 1 つもファイルの無い一覧で、読み込みを呼ぶ（LOADFILE と LOADFILEX）。Galaxy Fight が、対戦の曲を鳴らしながらこの形で呼ぶ。
   本物は何もせずに戻るので、曲はそのまま鳴り続ける。 */
cmd_empty:
    lea list_none(%pc),%a0
    jsr 0xc00552
    lea list_none(%pc),%a0
    jmp 0xc00564
list_none:
    .byte 0,0
cmd_restart:                        /* 読み込んだゲームを、始めからやり直す（$C00582）。戻らない */
    clr.w CMD
    jmp 0xc00582

/* ---- ゲーム中の、保存・読み込みの失敗の案内（CARD_ERROR） ----
   ASK_ARG の場面を 1 つ行い、結果を 1 つの数にして、S_ASK_FULL_YES＋場面の番号の記録欄に入れる。画面での操作は、run_tests.py の台本が行う。
     ビット 24〜31＝CARD_ERROR を呼ぶ前の C_ANS（失敗の種類）、16〜23＝戻った後の C_ANS、
     8〜15＝中身が正しいデータの番号（ビット n＝番号 n。1〜5＝初めからある物、6＝保存に失敗した物）、
     0〜7＝呼ぶ前と違ってしまった物：0＝レジスター、1＝SR、2＝SYSMODE と表示命令の行列、3＝FIX の表、4＝FIX の絵、5＝色、6＝UPLOAD の引数、7＝CARD の引数
   どの場面も、バックアップ RAM を初期化し、5 件のデータで隙間なく埋めてから始める。 */
    .equ ASK_ARG,0x101034           /* 場面の番号（1 語） */
    .equ ASK_SHOWN,0x101036         /* 1＝CARD_ERROR を呼んでいる途中 */
    .equ ASK_SUMS,0x108000          /* データ 1〜6 の中身をまとめた数 */
    .equ ASK_BEFORE,0x108020        /* 呼ぶ前の様子。10 個のロング（ask_look の説明） */
    .equ ASK_AFTER,0x108060         /* 戻った後の様子 */
    .equ ASK_REGS,0x1080a0          /* 戻った後のレジスター（D0〜D7・A0〜A5） */
    .equ ASK_SR,0x1080e0
    .equ ASK_SIZE,23*64             /* 1 件の大きさ。5 件で 115 区画の全部を使う */
cmd_ask:
    moveq #0,%d0                    /* 初期化 */
    moveq #1,%d1
    bsr ask_card
    moveq #1,%d6
1:  bsr ask_fill                    /* データ 1〜5 を保存する */
    move.l %d0,(%a3)
    moveq #3,%d0
    move.w %d6,%d1
    bsr ask_card
    addq.w #1,%d6
    cmpi.w #5,%d6
    bls 1b
    move.w ASK_ARG,%d5              /* D5＝場面 */
    move.w %d5,%d0                  /* バックアップ RAM を、場面ごとの状態にする */
    bsr ask_spoil
    move.w #0x7000,%d0              /* 画面の様子を、自分の画面が使わない値にそろえる：FIX の表・絵・色 */
    move.w #0x500,%d1
    bsr junk
    UP 1,0,0x20*64,2944             /* タイル $20 から 92 枚（$20〜$7B） */
    UP 1,0,0x7c*64,128              /* $7C〜$7F */
    UP 1,0,0x180*64,2944            /* $180〜$1DB */
    UP 1,0,0x1dc*64,1152            /* $1DC〜$1FF */
    move.w #0x0605,UP_KIND          /* UPLOAD の引数も、案内の画面の転送が残す値と重ならない物にする */
    move.l #0x123456,UP_DEST
    move.l #0x234567,UP_SRC
    move.l #0x3456,UP_SIZE
    lea 0x400000,%a0
    moveq #31,%d0
2:  move.w %d0,%d1
    mulu #0x123,%d1
    move.w %d1,(%a0)+
    dbra %d0,2b
    moveq #6,%d6                    /* 失敗する命令：場面 0〜5 と 8 は、6 件目の保存。ほかは読み込み（場面 9 は、無い番号 6） */
    bsr ask_fill
    move.l %d0,(%a3)
    moveq #3,%d0
    moveq #6,%d1
    move.w #0x2c0,%d2               /* ビット n＝場面 n は読み込み：6・7・9 */
    btst %d5,%d2
    beq 3f
    moveq #2,%d0
    moveq #1,%d1
    cmpi.w #9,%d5
    bne 3f
    moveq #6,%d1
3:  bsr ask_card
    move.b 0x10fdc6,%d7             /* D7＝結果。上から順に詰めていく */
    lsl.w #8,%d7
    lea ASK_BEFORE,%a2
    bsr ask_look
    move.w #1,ASK_SHOWN
    move.w %d7,-(%sp)
    move.w %d5,-(%sp)
    movem.l registers(%pc),%d0-%d7/%a0-%a5
    jsr 0xc0046e                    /* CARD_ERROR */
    move.w %sr,ASK_SR
    movem.l %d0-%d7/%a0-%a5,ASK_REGS
    move.w (%sp)+,%d5
    move.w (%sp)+,%d7
    clr.w ASK_SHOWN
    move.w #0x2000,%sr
    move.b 0x10fdc6,%d7
    swap %d7
    clr.w %d7
    lea ASK_AFTER,%a2
    bsr ask_look
    lea registers(%pc),%a0          /* 変わった物のビットを立てる */
    lea ASK_REGS,%a1
    moveq #13,%d0
4:  cmpm.l (%a0)+,(%a1)+
    beq 5f
    bset #0,%d7
5:  dbra %d0,4b
    move.w ASK_SR,%d0
    andi.w #0xff00,%d0
    cmpi.w #0x2000,%d0
    beq 6f
    bset #1,%d7
6:  lea ASK_BEFORE,%a0
    lea ASK_AFTER,%a1
    lea ask_bits(%pc),%a4
    moveq #9,%d0
7:  move.b (%a4)+,%d1
    cmpm.l (%a0)+,(%a1)+
    beq 8f
    bset %d1,%d7
8:  dbra %d0,7b
    btst #23,%d7                    /* 失敗のまま（C_ANS が $81〜$84）なら、わざと壊した所を元に戻して、データが残っているかを見る */
    beq 9f
    move.w %d5,%d0
    bsr ask_spoil
9:
    moveq #1,%d6                    /* データ 1〜6 を読んで、中身を比べる */
1:  lea CARD_BUF,%a0
    move.w #ASK_SIZE-1,%d0
2:  clr.b (%a0)+
    dbra %d0,2b
    moveq #2,%d0
    move.w %d6,%d1
    bsr ask_card
    tst.b 0x10fdc6
    bne 3f
    bsr ask_sum
    cmp.l (%a3),%d0
    bne 3f
    move.w %d6,%d0
    addq.w #8,%d0
    bset %d0,%d7
3:  addq.w #1,%d6
    cmpi.w #6,%d6
    bls 1b
    lea LOGS+4*S_ASK_FULL_YES,%a0
    add.w %d5,%d5
    add.w %d5,%d5
    move.l %d7,(%a0,%d5.w)
    rts
ask_bits:                           /* ASK_BEFORE の 10 個のロングの、それぞれが表すビット */
    .byte 2,2,3,4,5,6,6,6,7,7
    .even

/* カードの命令 D0 を、番号 D1、大きさ ASK_SIZE、データの場所 CARD_BUF で行う。レジスターは変えない（本物の CARD は壊すので、ここで戻す）。 */
ask_card:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.b %d0,0x10fdc4
    move.l #CARD_BUF,0x10fdc8
    move.w #ASK_SIZE,0x10fdcc
    move.w #0x7e57,0x10fdce
    move.b %d1,0x10fdd0
    jsr 0xc00468
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
/* D6 番のデータを CARD_BUF に作り、まとめた数を D0 に、その置き場所の番地を A3 に返す。先頭 20 文字は題名。D1〜D4・A0・A1 も壊す。 */
ask_fill:
    lea CARD_BUF,%a0
    lea card_name(%pc),%a1
    moveq #19,%d0
1:  move.b (%a1)+,(%a0)+
    dbra %d0,1b
    move.w #ASK_SIZE-21,%d0
2:  move.w %d0,%d1
    muls #7,%d1
    add.w %d6,%d1
    move.b %d1,(%a0)+
    dbra %d0,2b
ask_sum:                            /* CARD_BUF の中身をまとめた数を D0 に、D6 番の数を置く番地を A3 に返す */
    lea ASK_SUMS-4,%a3
    move.w %d6,%d1
    add.w %d1,%d1
    add.w %d1,%d1
    adda.w %d1,%a3
    lea CARD_BUF,%a0
    move.l #ASK_SIZE,%d1
    bra byte_sum
/* 場面 D0 に合わせて、バックアップ RAM を壊す。壊した所は、もう 1 度呼ぶと元に戻る。D0〜D2・A0 を壊す。
   2・3・6＝つながりの表と控えの検査の値、4・5・7＝初期化済みの目印、8＝一覧の 5 件を空きにする（区画は使用中のままなので、消せる物が無い満杯になる） */
ask_spoil:
    cmpi.w #8,%d0
    beq 3f
    move.w #0x4c,%d1
    btst %d0,%d1
    bne 1f
    move.w #0xb0,%d1
    btst %d0,%d1
    beq 9f
    CARD_FLIP 0x800040
    rts
1:  CARD_FLIP 0x80001a
    CARD_FLIP 0x80001c
9:  rts
3:  move.b %d0,0x3a0005             /* 書き込みを許可する */
    move.b %d0,0x3a0017
    lea 0x800081,%a0
    moveq #1,%d1                    /* 先頭の 1 バイトは、使用中がデータの番号（1〜5）、空きが $FF */
4:  cmpi.b #0xff,(%a0)
    beq 5f
    move.b #0xff,(%a0)
    bra 6f
5:  move.b %d1,(%a0)
6:  addq.l #8,%a0
    addq.w #1,%d1
    cmpi.w #5,%d1
    bls 4b
    move.b %d0,0x3a0015
    move.b %d0,0x3a0007
    rts
/* 今の様子を、A2 から 10 個のロングに書く：SYSMODE と「書いている途中」の印、行列の終わり、FIX の表、FIX の絵（タイル 0〜$3FF）、色（組 0・1）、
   UPLOAD の引数 3 つと種類・バンク（3 つ目に足す）、CARD の引数。D0〜D4・A0・A2 を壊す。 */
ask_look:
    moveq #0,%d0
    move.b SYSMODE,%d0
    andi.b #0x80,%d0
    swap %d0
    move.b BUSY,%d0
    move.l %d0,(%a2)+
    move.l QUEUE_END,(%a2)+
    bsr fix_sum
    move.l %d0,(%a2)+
    move.w %sr,-(%sp)
    ori.w #0x700,%sr
    move.b #0,0xff0129
    move.b #5,0xff0105
    lea AREA+1,%a0
    move.w #0x7fff,%d1
    moveq #2,%d3
    bsr area_sum
    move.b #0,0xff0149
    move.w (%sp)+,%sr
    move.l %d0,(%a2)+
    lea 0x400000,%a0
    moveq #64,%d1
    bsr byte_sum
    move.l %d0,(%a2)+
    move.l UP_DEST,(%a2)+
    move.l UP_SRC,(%a2)+
    move.l UP_SIZE,%d0
    swap %d0
    add.w UP_KIND,%d0
    move.l %d0,(%a2)+
    move.l 0x10fdc8,(%a2)+          /* CARD の引数：データの番地、大きさとゲームの番号、番号と命令をまとめた物 */
    move.l 0x10fdcc,%d0
    rol.l #7,%d0
    add.b 0x10fdc4,%d0
    rol.l #7,%d0
    add.b 0x10fdd0,%d0
    move.l %d0,(%a2)+
    rts
