/* 色の表・文字の面・スプライトを消す処理。MVS 版（boot.s）と AES 版（aes.s）が .include で読み込む。使う側が WD・VDATA などの番地を決めておく。 */
/* 起動時に呼ばれる。選ばれている色テーブル（$400000から8192バイト）を0にする。D0・A0を壊す。 */
palette_clear:
    lea 0x400000,%a0
    move.w #2047,%d0
1:  clr.l (%a0)+
    dbra %d0,1b
    move.b #0,WD
    rts
/* 起動時とゲームから呼ばれる（公開資料の FIX_CLEAR、$C004C2）。文字面の中央を空け、端をふさぐ。
   戻る時は、本物の BIOS と同じく D0 の下位ワード＝$0020、D1 の下位ワード＝$FFFF、A0＝VDATA にする。
   D0 の上位ワードは変えない。D1 の上位ワードは 0 になる（本物は変えない）。ほかの汎用レジスターは変えない。 */
fix_clear:
    /* 次の垂直帰線までに準備を終える必要があるゲーム（b2bなど）があるので、1語18サイクルで書く。 */
    move.b #0,WD
    lea VDATA,%a0
    move.w #1,VSTEP
    move.w #0x7000,VADDR
    move.w #0x20,%d0
    moveq #31,%d1
1:  move.w %d0,(%a0)
    dbra %d1,1b
    move.w #0xff,%d0
    move.w #1215,%d1
2:  move.w %d0,(%a0)
    dbra %d1,2b
    move.w #0x20,%d0
    move.w #31,%d1
3:  move.w %d0,(%a0)
    dbra %d1,3b
    rts
/* 起動時・ゲームから戻った時と、ゲームから呼ばれる（公開資料の LSP_1st、$C004C8）。スプライトを画面から消し、0 番の絵柄を空白にする。
   0 番から 511 番までの全部に書く。380 番までしか書かないと、それより後ろを使うゲーム（matrim）の絵が消え残る。
   戻る時は、本物の BIOS と同じく D0＝$000000FF、D1＝$0000FFFF、A0＝VDATA、VSTEP＝2 にする。ほかのレジスターは変えない。
   kof2k4se は、この後の割り算で D0 の上位ワードが 0 である事に頼っていて、元の値を戻すとデモの前に再起動する。 */
sprites_clear:
    movem.l %d2/%a1,-(%sp)
    lea VDATA,%a0
    lea sprite_values(%pc),%a1
    move.w #1,VSTEP
    move.w #0x8000,VADDR            /* 3 つの表は 512 語ずつ続いているので、番地は最初に 1 回だけ書く */
    moveq #2,%d2
1:  move.b #0,WD
    move.w (%a1)+,%d0
    move.w #511,%d1
2:  move.w %d0,(%a0)
    dbra %d1,2b
    dbra %d2,1b
    move.w #0,VADDR                 /* 0 番のスプライトの絵柄の番号 32 個。1 語おきに書く */
    move.w #2,VSTEP
    move.l #0xff,%d0
    moveq #31,%d1
3:  move.w %d0,(%a0)
    dbra %d1,3b
    movem.l (%sp)+,%d2/%a1
    rts
sprite_values:                      /* 縮小率：等倍、縦の位置と高さ：0 は非表示、横の位置：画面の外 */
    .word 0x0fff,0,0xbe00
