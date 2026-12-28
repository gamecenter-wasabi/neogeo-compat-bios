/* CD 版の起動画面：炎の尾を引いた CD が飛んでくる。cd.s が読み込む。絵と動きの表は tools/cd/make_splash.py、
   音は tools/cd/make_splash_sound.py が作る。音を鳴らす Z80 のプログラムは splash_z80.s。
   スプライトの番号は、奥から順に 星 1〜SP_STARS、炎 SP_F1〜、CD SP_D1〜。色の組は 星 2、炎 3、CD 4。 */
    .include "splash_data.s"
    .equ SP_F1,SP_STARS+1
    .equ SP_D1,SP_F1+SP_FW
    .equ SP_END,SP_D1+SP_DW
    .equ SP_POS,0x100000            /* 星の今の位置（横・縦の 2 語ずつ）。ゲームの作業 RAM を借り、終わったら 0 に戻す */
    .equ SP_FRAME,SP_POS+SP_STARS*4 /* 何フレーム目か（1 語） */
    .equ SP_SKIP,20                 /* 何フレーム目から始めるか。絵と音の準備と片付けにかかる分だけ、星しか出ない初めの所を
                                       省き、読み込みの始まる時刻を本物とそろえる。make_splash_sound.py の SKIP と同じ値 */
    .equ SP_BUF,0x10000             /* 圧縮した絵を戻す場所。ゲームのプログラムを読む前の RAM を借り、終わったら 0 に戻す */
    .equ SP_USED,539*512            /* SP_BUF に使う大きさ。絵（SP_BYTES）より音の方が大きい。539＝splash_z80.s の BLOCKS */
    .equ SP_Z80,128                 /* Z80 のプログラムの大きさ */
/* 絵を用意して、起動画面を始める。割り込みを止めて呼ぶ。この後は垂直帰線ごとに splash_tick が画面を動かすので、
   その間に CD の目次を読める。レジスターは全部壊す。 */
splash_start:
    lea sp_tiles,%a0
    lea SP_BUF,%a1
    bsr sp_unpack
    lea sp_uploads(%pc),%a0         /* 絵・音・Z80 のプログラムを、それぞれのメモリーの先頭へ転送する */
    moveq #2,%d0
1:  move.b (%a0)+,UP_KIND
    clr.b UP_BANK
    addq.l #1,%a0
    clr.l UP_DEST
    move.l (%a0)+,UP_SRC
    move.l (%a0)+,UP_SIZE
    jsr upload
    cmpi.w #2,%d0                   /* 絵を送り終えたら、空いた SP_BUF に音を写す。ROM から直接送るより速い（cd.s の dma_start） */
    bne 3f
    movem.l %d0/%a0,-(%sp)
    lea sp_sound,%a0
    lea SP_BUF,%a1
    move.w #(sp_sound_end-sp_sound)/32-1,%d0
2:  movem.l (%a0)+,%d1-%d7/%a2
    movem.l %d1-%d7/%a2,(%a1)
    lea 32(%a1),%a1
    move.b #0,WD
    dbra %d0,2b
    movem.l (%sp)+,%d0/%a0
3:  dbra %d0,1b
    lea SP_BUF,%a0
    move.l #SP_USED,%d0
    bsr sp_clear
    lea sp_pal_star(%pc),%a0
    lea PALETTE+2*32,%a1
    bsr sp_pal
    lea sp_pal_fire(%pc),%a0
    bsr sp_pal
    lea sp_pal_disc(%pc),%a0
    bsr sp_pal
    bsr sp_blank                    /* 使わない段は、縮めた時に絵の下へ出るので空白が要る */
    lea sp_star(%pc),%a0
    lea SP_POS,%a1
    moveq #SP_STARS-1,%d0
1:  move.l (%a0)+,(%a1)+
    dbra %d0,1b
    move.w #SP_SKIP,SP_FRAME
    move.b #0xff,Z80_RUN            /* 音を鳴らし始める */
    move.b #1,SP_ON
    rts
/* 1 フレーム分だけ動かす。SP_ON＝1 の間、垂直帰線の割り込みが呼ぶ。レジスターは全部壊す。 */
splash_tick:
    move.w SP_FRAME,%d7
    cmpi.w #SP_LEN,%d7
    bhs 9f
    lea sp_path(%pc),%a5
    move.w %d7,%d0
    mulu #12,%d0                    /* 動きの表は 1 フレーム 6 語 */
    adda.l %d0,%a5
    move.w %d7,%d0
    btst #0,%d0                     /* 書く量をならすため、CD は偶数、炎は奇数のフレームで絵を替える */
    bne 3f
    lsr.w #1,%d0                    /* CD：2 フレームごとに次の絵、16 枚で半周 */
    andi.w #15,%d0
    mulu #SP_DW*SP_DH*2,%d0
    lea sp_disc(%pc),%a0
    adda.l %d0,%a0
    move.w #SP_D1*64,%d0
    moveq #SP_DW-1,%d1
    moveq #SP_DH-1,%d2
    move.w #0x0400,%d3
    bsr sp_tilemap
    bra 4f
3:  btst #1,%d0                     /* 炎：4 フレームごとに次の絵、8 枚で一巡 */
    bne 4f
    lsr.w #2,%d0
    andi.w #7,%d0
    mulu #SP_FW*SP_FH*2,%d0
    lea sp_fire(%pc),%a0
    adda.l %d0,%a0
    move.w #SP_F1*64,%d0
    moveq #SP_FW-1,%d1
    moveq #SP_FH-1,%d2
    move.w #0x0300,%d3
    bsr sp_tilemap
4:  lea sp_obj_fire(%pc),%a2
    bsr sp_place
    lea sp_obj_disc(%pc),%a2
    bsr sp_place
    bsr sp_stars
    move.b #0,SPR_OFF
    move.b #1,VIDEO_ON
    addq.w #1,SP_FRAME
9:  rts
/* 起動画面の終わりを待ち、片付ける。起動画面を出していない時は、何もしない。レジスターは全部壊す。 */
splash_end:
    tst.b SP_ON
    beq 9f
    move.b #LD_DELAY,LD_HIDE        /* 続くローディング画面は、本物と同じだけ間を空けて見せる（loading.s） */
1:  cmpi.w #SP_LEN,SP_FRAME
    blo 1b
    clr.b SP_ON
    /* 片付け：画面を消し、使ったメモリーを 0 に戻す。絵の無いタイルを出すゲームに、この絵が見えないようにするため */
    move.b #0,VIDEO_ON
    move.b #1,SPR_OFF
    jsr sprites_clear
    bsr sp_blank
    jsr palette_clear
    lea SP_POS,%a0
    moveq #SP_STARS-1,%d0
5:  clr.l (%a0)+
    dbra %d0,5b
    clr.w (%a0)                     /* SP_FRAME */
    move.b UP_BUSY,-(%sp)           /* 垂直帰線の cdda_tick が、消している途中で転送領域を切り替えないようにする */
    move.b #1,UP_BUSY
    move.b #0,Z80_RUN               /* Z80 と音源も、リセットした状態に戻す */
    clr.b UP_BANK
    move.b #0,SPR_BANK
    move.b #0,PCM_BANK
    lea sp_uploads(%pc),%a2
    moveq #2,%d3
6:  move.b (%a2),UP_KIND
    jsr bus_take
    move.b #1,A_ENABLE
    lea AREA,%a0
    move.l 6(%a2),%d0
    cmpi.b #2,(%a2)
    beq 7f
    add.l %d0,%d0                   /* 音と Z80 のメモリーは、1 バイトが 1 語の場所を取る */
7:  bsr sp_clear
    move.b #0,A_ENABLE
    jsr bus_release
    lea 10(%a2),%a2
    dbra %d3,6b
    move.b #0,A_KIND                /* 転送領域の選択と転送の引数も、何も転送していない状態に戻す */
    clr.w UP_KIND
    clr.l UP_DEST
    clr.l UP_SRC
    clr.l UP_SIZE
    move.b (%sp)+,UP_BUSY
9:  rts
/* 転送する物：{種類（2＝スプライト、4＝PCM、3＝Z80）, 0, 元の番地, 大きさ} */
sp_uploads:
    .word 0x0200
    .long SP_BUF,SP_BYTES
    .word 0x0400
    .long SP_BUF,sp_sound_end-sp_sound
    .word 0x0300
    .long sp_z80,SP_Z80
/* 圧縮した絵を戻す。A0＝圧縮した絵（形は tools/cd/lz.py の頭に書いてある）、A1＝先。A0〜A2・D0〜D2 を壊す。 */
sp_unpack:
1:  move.b #0,WD
    moveq #0,%d0
    move.b (%a0)+,%d0               /* D0＝そのまま写す数、D1＝前の所から写す数。4 バイト単位 */
    moveq #0,%d1
    move.b (%a0)+,%d1
    tst.w -2(%a0)
    beq 9f
    bra 3f
2:  move.l (%a0)+,(%a1)+
3:  dbra %d0,2b
    tst.w %d1
    beq 1b
    moveq #0,%d2
    move.w (%a0)+,%d2
    movea.l %a1,%a2
    suba.l %d2,%a2
    subq.w #1,%d1
4:  move.l (%a2)+,(%a1)+            /* 書いたばかりの所を続けて読む事もある（同じ行のくり返し） */
    dbra %d1,4b
    bra 1b
9:  rts
/* A0 から D0 バイト（64 の倍数）を 0 にする。速さのため、終わりから 32 バイトずつ書く。A0・A1・D0〜D2・D4〜D7 を壊す。 */
sp_clear:
    adda.l %d0,%a0
    lsr.l #6,%d0
    move.l %d3,-(%sp)
    moveq #0,%d1
    moveq #0,%d2
    moveq #0,%d3
    moveq #0,%d4
    moveq #0,%d5
    moveq #0,%d6
    moveq #0,%d7
    movea.l %d1,%a1
1:  movem.l %d1-%d7/%a1,-(%a0)
    movem.l %d1-%d7/%a1,-(%a0)
    move.b #0,WD
    subq.l #1,%d0
    bne 1b
    move.l (%sp)+,%d3
    rts
/* 使うスプライトのタイルの表（1 本 64 語）を、全部 0＝空白にする。D0 を壊す。 */
sp_blank:
    move.w #1,VSTEP
    move.w #64,VADDR
    move.w #(SP_END-1)*64-1,%d0
1:  move.w #0,VDATA
    dbra %d0,1b
    rts
/* A0 の 16 色を A1 へ写す。A1 は次の色の組へ進む。 */
sp_pal:
    moveq #7,%d0
1:  move.l (%a0)+,(%a1)+
    dbra %d0,1b
    rts
/* 絵を替える。A0＝タイルの番号の表、D0＝最初のスプライトの表の番地、D1＝列の数−1、D2＝段の数−1、D3＝色の組の語。
   左右反転は、動きの表（A5）の 4 語目に従う。 */
sp_tilemap:
    or.w 6(%a5),%d3
    lea VDATA,%a1
1:  move.w %d0,VADDR
    move.w %d2,%d4
2:  move.w (%a0)+,(%a1)
    move.w %d3,(%a1)
    dbra %d4,2b
    addi.w #64,%d0
    dbra %d1,1b
    rts
/* 絵の置き方：{最初のスプライト, 列の数, 段の数, 絵の中の中心の横, 縦} */
sp_obj_fire:
    .word SP_F1,SP_FW,SP_FH,SP_FX,SP_FY
sp_obj_disc:
    .word SP_D1,SP_DW,SP_DH,SP_DW*8,SP_DH*8
/* A2 の絵を、動きの表（A5）の位置と縮小率で置く。列の幅は 1〜16 ドットの整数なので、列ごとに左右の端を計算して、
   全体の大きさがなめらかに変わるようにする。A2・D0〜D6・A0 を壊す。 */
sp_place:
    lea VDATA,%a0
    move.w #0x200,VSTEP             /* 縮小率・縦・横の 3 つの表は $200 語ずつ離れている */
    move.w (%a2),%d0
    addi.w #0x8000,%d0              /* D0＝このスプライトの縮小率の番地 */
    move.w 4(%a5),%d6               /* D6＝縮小率 */
    /* 縦の語：(496−上端)×128＋段の数。縮小率 0 なら 0＝出さない */
    moveq #0,%d5
    tst.w %d6
    beq 1f
    move.w 8(%a2),%d5
    mulu %d6,%d5
    lsr.l #8,%d5
    sub.w 2(%a5),%d5
    addi.w #496,%d5
    lsl.w #7,%d5
    or.w 4(%a2),%d5
1:  swap %d5                        /* 上位＝縦の語、下位＝列の番号 */
    clr.w %d5
2:  move.w %d5,%d1                  /* D1＝この列の左の端、D2＝右の端（中心からのドット数） */
    lsl.w #4,%d1
    sub.w 6(%a2),%d1
    move.w %d1,%d2
    addi.w #16,%d2
    muls %d6,%d1
    asr.l #8,%d1
    muls %d6,%d2
    asr.l #8,%d2
    move.w %d2,%d3                  /* D3＝幅−1 */
    sub.w %d1,%d3
    subq.w #1,%d3
    tst.w 6(%a5)
    beq 3f
    move.w %d2,%d1                  /* 左右反転：右の端が左に来る */
    neg.w %d1
3:  add.w (%a5),%d1                 /* D1＝画面の横の位置 */
    tst.w %d3
    bmi 4f                          /* 幅 0 と、画面に入らない列は、画面の外（320）に置く */
    cmpi.w #-15,%d1
    blt 4f
    cmpi.w #320,%d1
    blt 5f
4:  move.w #320,%d1
    moveq #0,%d3
5:  move.w %d0,VADDR
    lsl.w #8,%d3
    move.w %d6,%d4
    subq.w #1,%d4
    andi.w #0xff,%d4
    or.w %d4,%d3
    move.w %d3,(%a0)                /* 縮小率：横（0〜15）・縦（0〜255） */
    swap %d5
    move.w %d5,(%a0)
    swap %d5
    lsl.w #7,%d1
    move.w %d1,(%a0)
    addq.w #1,%d0
    addq.w #1,%d5
    cmp.w 2(%a2),%d5
    blo 2b
    rts
/* 星を動かす。手前の星ほど速い（番号の下 2 ビット＋1 倍）。画面の右か上へ出たら、反対側に戻す。D0〜D6・A0〜A1 を壊す。 */
sp_stars:
    lea SP_POS,%a1
    lea VDATA,%a0
    moveq #1,%d0                    /* スプライトの番号 */
    move.w #SP_DOT,%d6              /* 速い時は、点ではなく線の絵にする */
    cmpi.w #12,8(%a5)
    blt 1f
    move.w #SP_STREAK,%d6
1:  move.w %d0,%d3
    andi.w #3,%d3
    addq.w #1,%d3
    move.w 8(%a5),%d1
    muls %d3,%d1
    add.w (%a1),%d1
    cmpi.w #336*16,%d1
    blt 2f
    subi.w #352*16,%d1
2:  move.w %d1,(%a1)+
    move.w 10(%a5),%d2
    muls %d3,%d2
    add.w (%a1),%d2
    cmpi.w #-16*16,%d2
    bge 3f
    addi.w #240*16,%d2
3:  move.w %d2,(%a1)+
    move.w #1,VSTEP
    move.w %d0,%d3
    lsl.w #6,%d3
    move.w %d3,VADDR
    move.w %d6,(%a0)
    move.w #0x0200,(%a0)
    move.w #0x200,VSTEP
    move.w %d0,%d3
    addi.w #0x8000,%d3
    move.w %d3,VADDR
    move.w #0x0fff,(%a0)
    asr.w #4,%d2
    neg.w %d2
    addi.w #496,%d2
    lsl.w #7,%d2
    addq.w #1,%d2
    move.w %d2,(%a0)
    asr.w #4,%d1
    lsl.w #7,%d1
    move.w %d1,(%a0)
    addq.w #1,%d0
    cmpi.w #SP_STARS,%d0
    bls 1b
    move.w #1,VSTEP
    rts
    .balign 4
sp_tiles:
    .incbin "splash_tiles.dat"
    .balign 4
sp_sound:                           /* 左の音、右の音の順 */
    .incbin "splash_sound.dat"
sp_sound_end:
    .if sp_sound_end-sp_sound-539*512   /* 539＝splash_z80.s の BLOCKS */
    .error "splash_sound.dat の大きさが、splash_z80.s の BLOCKS と合いません"
    .endif
sp_z80:
    .incbin "splash_z80.bin"
sp_z80_end:
    .if sp_z80_end-sp_z80-SP_Z80
    .error "splash_z80.s のプログラムの大きさが、SP_Z80 と合いません"
    .endif
    .if SP_BYTES>SP_USED            /* 片付けは SP_USED の分だけを 0 に戻す */
    .error "SP_USED が SP_BYTES より小さくなっています"
    .endif
    .if SP_BYTES&63                 /* sp_clear は 64 バイト単位でしか消せない */
    .error "SP_BYTES が 64 の倍数ではありません"
    .endif
