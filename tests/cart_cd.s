/* ネオジオ CD だけのテスト。cart.s が、CD_DISC を定義した時に読み込む。
   ディスクの中身（ファイルの名前・大きさ・転送先）は run_tests.py の build_disc と同じにする。 */
    .equ UP_KIND,0x10feda           /* UPLOAD の引数：種類・バンク・先・元・大きさ */
    .equ UP_BANK,0x10fedb
    .equ UP_DEST,0x10fef4
    .equ UP_SRC,0x10fef8
    .equ UP_SIZE,0x10fefc
    .equ CDDA_ARG,0x101030          /* CD-DA の命令。selftest.lua が書く */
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
