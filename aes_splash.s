/* AES 版の起動画面：燃え上がる炎の中へ、カートリッジが降りてくる。aes.s が読み込む。
   AES の本体には絵の ROM が無いので、どのカートリッジにもある「全部の点に色が付いたタイル」（1 番）を 8×8 点の
   四角として並べ、色の組だけを変えて描く。カートリッジに入っているロゴなどの絵は使わない。
   絵・色・動きの表（aes_splash_data.s）は tools/aes/make_splash.py が作る。 */
    .include "aes_splash_data.s"
    .equ SF_TUNE,4                  /* 曲を始めるコマ。初期化の命令から 8 フレーム後（本物は 7 フレーム後） */
    .equ SF_W,40                    /* 画面の横のマスの数（320 点） */
    .equ SF_H,28                    /* 画面の縦のマスの数（224 点） */
    .equ SF_BUF,0x10f300            /* 炎の強さの表（1 マス 1 バイト、値は強さの 2 倍）。ゲームの初期化が済んだ後なので、
                                       ゲームの RAM（$10F2FF まで）は借りられない。ここは BIOS 用の範囲 */
    .equ SF_FIRE,SF_BUF+4           /* 左右の隣のマスも読むので、前後に少し余白を置く */
    .equ SF_SRC,SF_FIRE+SF_W*SF_H   /* 画面のすぐ下の、火元の行 */
    .equ SF_BYTES,SF_W*(SF_H+1)+8
    .ifndef SF_MUSIC
    .equ SF_MUSIC,1                 /* 1＝カートリッジの音のプログラムが持っている、起動画面用の曲を鳴らす */
    .endif
/* 起動画面を最後まで表示して戻る。sys_return が、ゲームの初期化の直後に 1 回だけ呼ぶ。
   スタートか A〜D ボタンで途中でも終わる（本物と同じ）。レジスターは全部壊す。 */
aes_splash:
    lea SF_BUF,%a0
    move.w #SF_BYTES/4-1,%d0
1:  clr.l (%a0)+
    dbra %d0,1b
    .if SF_MUSIC
    move.b #3,SOUND                 /* 音のプログラムを初期化する */
    .endif
    moveq #1,%d6                    /* 乱数の種。0 だと変化しなくなる */
    moveq #0,%d7                    /* 何コマ目か。1 コマ＝2 フレーム */
sf_step:
    movem.l %d6-%d7,-(%sp)
    bsr.w wait_vblank
    movem.l (%sp)+,%d6-%d7
    bsr sf_draw                     /* 垂直帰線の直後から、上の行から順に書き換える */
    bsr sf_skip
    bne.s sf_end
    movem.l %d6-%d7,-(%sp)
    bsr.w wait_vblank
    movem.l (%sp)+,%d6-%d7
    bsr sf_skip
    bne.s sf_end
    bsr sf_burn
    addq.w #1,%d7
    .if SF_MUSIC
    cmpi.w #SF_TUNE,%d7
    bne.s 1f
    move.b #2,SOUND                 /* 起動画面用の曲を始める。決まりの命令で、曲はカートリッジごとに入っている */
1:
    .endif
    cmpi.w #SF_STEPS,%d7
    blo.s sf_step
    .if SF_REST < 1
    .error "SF_REST must be 1 or more"
    .endif
    move.w #SF_REST-1,%d7           /* 本物の長さとそろえるための、暗いままの残りのフレーム */
1:  move.w %d7,-(%sp)
    bsr.w wait_vblank
    move.w (%sp)+,%d7
    bsr sf_skip
    bne.s sf_end
    dbra %d7,1b
sf_end:
    clr.w BG
    lea SF_BUF,%a0
    move.w #SF_BYTES/4-1,%d0
1:  clr.l (%a0)+
    dbra %d0,1b
    rts
/* スタートか A〜D が新しく押されたかを調べる。押されていれば Z＝0 で戻る。D0 を壊す。 */
sf_skip:
    move.b 0x10fd97,%d0             /* 1P の、押した瞬間の入力。上位 4 ビットが A〜D */
    or.b 0x10fd9d,%d0               /* 2P も同じ */
    andi.b #0xf0,%d0
    bne.s 1f
    move.b STAT+1,%d0
    andi.b #5,%d0                   /* ビット 0＝1P、ビット 2＝2P のスタート */
1:  rts
/* 今のコマの色・炎・カートリッジを画面に書く。D7＝コマの番号。D6・D7 以外を壊す。 */
sf_draw:
    lea sf_times(%pc),%a5
    move.w %d7,%d0
    lsl.w #2,%d0
    adda.w %d0,%a5                  /* 1 コマ 4 バイト：カートリッジの縦の位置、火元の強さ、明るさの段、光る色の番号 */
    /* 色：15 組とも、組の中の全部の色を同じにして、タイルを単色の四角にする */
    moveq #0,%d0
    move.b 2(%a5),%d0
    lsl.w #5,%d0
    lea sf_colors(%pc),%a0
    lea 2(%a0,%d0.w),%a0            /* 0 番の組は使わない */
    lea 0x400020,%a1
    moveq #14,%d1
1:  move.w (%a0)+,%d0
    move.w %d0,%d2
    swap %d0
    move.w %d2,%d0
    .rept 8
    move.l %d0,(%a1)+
    .endr
    dbra %d1,1b
    moveq #0,%d0
    move.b 3(%a5),%d0
    add.w %d0,%d0
    lea sf_flash(%pc),%a0
    move.w (%a0,%d0.w),BG           /* 背景の色。着地の時だけ光る */
    /* 炎：強さを色の組に直して、上の行から書く */
    lea SF_FIRE,%a0
    lea VDATA,%a1
    lea sf_cells(%pc),%a2
    move.w #32,VSTEP                /* 文字の面は縦に並んでいるので、32 進めると右隣のマスになる */
    move.w #0x7002,%d3              /* 画面に見える最初の行。上の 2 行は隠れている */
    moveq #0,%d0
    moveq #SF_H-1,%d2
2:  move.w %d3,VADDR
    moveq #SF_W/8-1,%d1
3:  .rept 8
    move.b (%a0)+,%d0
    move.w (%a2,%d0.w),(%a1)
    .endr
    dbra %d1,3b
    addq.w #1,%d3
    dbra %d2,2b
    move.b %d0,WD
    /* カートリッジ：画面に入っている行だけを、炎の上に重ねる */
    move.b (%a5),%d4
    ext.w %d4                       /* 縦の位置（マス）。負なら上へはみ出している */
    lea sf_art(%pc),%a3
    moveq #SF_AH-1,%d2
4:  cmpi.w #SF_H,%d4
    bhs.s 7f                        /* 負の値も、符号なしでは大きな値なのでここで外れる */
    move.w %d4,%d0
    mulu #SF_W,%d0
    lea SF_FIRE+SF_AX,%a0
    adda.l %d0,%a0
    move.w %d4,%d3
    addi.w #0x7002+32*SF_AX,%d3
    movea.l %a3,%a4
    moveq #SF_AW-1,%d1
5:  move.w (%a4)+,%d0
    beq.s 6f                        /* 0 は透明 */
    cmpi.b #SF_FRONT,(%a0)          /* 特に強い炎は、カートリッジの手前に出す */
    bhs.s 6f
    move.w %d3,VADDR
    nop                             /* 番地を決めてからデータを書くまでに、少し間が要る */
    move.w %d0,(%a1)
6:  addq.l #1,%a0
    addi.w #32,%d3
    dbra %d1,5b
7:  lea SF_AW*2(%a3),%a3
    addq.w #1,%d4
    dbra %d2,4b
    rts
/* 炎を 1 コマ進める。各マスは、すぐ下の行の近くのマスから、少し弱くなって燃え移る。
   D6＝乱数、D7＝コマの番号。ほかのレジスターを壊す。 */
sf_burn:
    lea SF_FIRE,%a1                 /* 書く行 */
    lea SF_FIRE+SF_W,%a0            /* 読む行（1 つ下）。上から順に進むので、同じ表の中で書き換えられる */
    moveq #SF_H-1,%d2
1:  bsr.s sf_random
    lea sf_noise(%pc),%a3
    adda.w %d0,%a3                  /* 行ごとに、乱数の表の違う所から読み始める */
    moveq #SF_W-1,%d1
2:  move.b (%a3)+,%d3               /* 横のずれ。−1〜1 */
    ext.w %d3
    move.b (%a0,%d3.w),%d0
    sub.b SF_NOISE-1(%a3),%d0       /* 弱まる量。横のずれの表のすぐ後ろに並んでいる */
    bcc.s 3f
    moveq #0,%d0
3:  move.b %d0,(%a1)+
    addq.l #1,%a0
    dbra %d1,2b
    dbra %d2,1b
    move.b %d0,WD
    /* 火元：時刻の表の強さに、少しばらつきを付ける */
    bsr.s sf_random
    lea sf_noise+SF_NOISE(%pc),%a3
    adda.w %d0,%a3
    lea sf_times+1(%pc),%a0
    move.w %d7,%d0
    lsl.w #2,%d0
    move.b (%a0,%d0.w),%d3
    moveq #SF_W,%d1                 /* 右端のマスが右隣も読むので、余白まで 1 マス多く書く */
4:  move.b %d3,%d0
    sub.b (%a3)+,%d0
    bcc.s 5f
    moveq #0,%d0
5:  move.b %d0,(%a1)+
    dbra %d1,4b
    rts
/* 乱数を進め、表の読み始めの位置（0〜511）を D0 に返す。D6＝乱数。 */
sf_random:
    moveq #6,%d0
1:  add.w %d6,%d6
    bcc.s 2f
    eori.w #0x1021,%d6              /* 16 ビットの線形帰還シフトレジスターの式（一般に使われる多項式） */
2:  dbra %d0,1b
    move.w %d6,%d0
    andi.w #511,%d0
    rts
