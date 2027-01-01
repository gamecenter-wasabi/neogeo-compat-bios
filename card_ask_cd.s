/* CD 版の、ゲーム中の保存・読み込みの失敗の案内の画面。player.s が .include で読み込む（memory.s の後）。
   画面と処理は、AES 版・MVS 版と共有の card_ask.s。ここでは、CD 版だけの部品と文を用意する。
   ゲームは、保存・読み込みの処理（CARD）が失敗した後に CARD_ERROR（$C0046E）を呼び、入口の表から ce_card_error へ来る。
   CD では、FIX の絵はゲームが読み込んだ物で、英数字が入っていないゲームもある（ジントリックは、キャラクターの絵が入っている）。
   そこで、使うタイルだけを自作の字と入れ替え、終わったら元に戻す。
     タイル $20〜$7E＝英数字、$7F＝赤い三角の印、$180〜$1FE＝仮名（題名に使うゲームがある）、$1FF＝黒い空白（FIX の表の全体に敷く）
   ゲームの標準の字は、空白も黒で塗ってあり、本物の画面は全体が黒になる。それに合わせて、スプライトは見せない。
   画面を出している間も、垂直帰線の割り込み（irq_vblank）を受けるので、CD の曲は鳴り続ける。 */
    .equ CE_CD,1
    .equ MESS_POINT,0x10fdbe        /* 表示の命令を次に書く番地 */
    .equ MESS_BUSY,0x10fdc2         /* 0 でなければ、ゲームが表示の命令を書いている途中 */
    .equ MESS_BASE,0x10ff00         /* 表示の命令を置く所の先頭 */
    .equ CE_TILES1,0x20             /* 入れ替えるタイルの、1 つ目の範囲：$20 から 96 枚 */
    .equ CE_COUNT1,96
    .equ CE_TILES2,0x180            /* 2 つ目の範囲：$180 から 128 枚 */
    .equ CE_COUNT2,128
    .macro CE_CARD                  /* カードの処理（card）を、割り込みを受け付けながら呼ぶ */
    bsr ce_card
    .endm
    .macro CE_CARD_END              /* 同じ事をして、呼び出し元へ戻る */
    bra ce_card
    .endm

    .include "card_ask.s"

/* カードの処理を行う。一覧や初期化には時間がかかるので、その間は割り込みを受け付ける（止めたままだと、CD との通信が抜ける）。
   レジスターは全部戻す。割り込みを止めて戻る。 */
ce_card:
    move.w #0x2000,%sr
    jsr card
    move.w #0x2700,%sr
    rts

/* ゲームの FIX の絵を LD_FIX へ取っておき、自作の字に入れ替えて、画面を消す。ce_open の最後に来る。
   割り込みを止めた状態で呼び、同じ状態で戻る。D0・D1・A0・A1 を壊す。
   LD_FIX はローディング画面と同じ場所で、並びも同じ（タイルの番号×32）にする。2 つの画面が同時に出る事は無い。 */
ce_font_in:
    move.w UP_KIND,CE_UP            /* UPLOAD の引数は、ゲームが決めた値に戻すため、取っておく（本物は変えない） */
    move.l UP_DEST,CE_UP+2
    move.l UP_SRC,CE_UP+6
    move.l UP_SIZE,CE_UP+10
    move.b UP_BUSY,-(%sp)           /* 垂直帰線の cdda_tick が、途中で転送領域を切り替えないようにする */
    move.b #1,UP_BUSY
    move.b #1,UP_KIND               /* 種類 1＝FIX */
    jsr bus_take
    move.b #1,A_ENABLE
    move.w #0x2000,%sr              /* 転送領域の読み書きは長いので、割り込みを受け付ける */
    lea AREA+CE_TILES1*64+1,%a0     /* 転送領域では、1 語の下位に 1 バイトずつ入っている */
    lea LD_FIX+CE_TILES1*32,%a1
    move.w #CE_COUNT1*8-1,%d1       /* 1 枚 32 バイトを、4 バイトずつ */
    bsr ce_tiles_get
    lea AREA+CE_TILES2*64+1,%a0
    lea LD_FIX+CE_TILES2*32,%a1
    move.w #CE_COUNT2*8-1,%d1
    bsr ce_tiles_get
    move.l #0x22222222,%d0          /* 全部の点を色 2（黒）にする。先に空白のタイルを作って画面を消す。入れ替えている途中の絵を見せないため */
    lea AREA+CE_BLANK*64+1,%a1
    moveq #7,%d1
1:  movep.l %d0,0(%a1)
    addq.l #8,%a1
    dbra %d1,1b
    move.w #0x2700,%sr              /* FIX の表を書く間は止める（card_ask.s の始めの説明） */
    bsr ce_clear
    move.w #0x2000,%sr
    lea font_tiles,%a0
    lea AREA+CE_TILES1*64+1,%a1
    move.w #(CE_COUNT1-1)*8-1,%d1
    bsr ce_tiles_put
    lea pl_fix+48*32(%pc),%a0       /* CD プレーヤーの印の絵の 1 枚目（右向きの三角）。すぐ後ろの $7F へ入る */
    moveq #7,%d1
    bsr ce_tiles_put
    lea kana_tiles(%pc),%a0
    lea AREA+CE_TILES2*64+1,%a1
    move.w #(CE_COUNT2-1)*8-1,%d1
    bsr ce_tiles_put
    move.b #0,A_ENABLE
    move.w #0x2700,%sr
    jsr bus_release
    move.b (%sp)+,UP_BUSY
    rts
/* 転送領域 A0 から、(D1＋1)×4 バイトを A1 へ読む。D0・D1・A0・A1 を壊す。 */
ce_tiles_get:
1:  movep.l 0(%a0),%d0
    move.l %d0,(%a1)+
    addq.l #8,%a0
    move.b %d0,WD
    dbra %d1,1b
    rts
/* 自作の字 A0 から、(D1＋1)×4 バイトを転送領域 A1 へ書く。A0・A1 は次の番地まで進む。D0・D1 を壊す。
   元の絵は、背景が 0（透明）、字が 1。どんな絵の上でも読めるように、背景を 2（黒）に変えて書く：2 から引くと、0 は 2、1 は 1 になる。 */
ce_tiles_put:
1:  move.l #0x22222222,%d0
    sub.l (%a0)+,%d0
    movep.l %d0,0(%a1)
    addq.l #8,%a1
    move.b %d0,WD
    dbra %d1,1b
    rts
/* ゲームの FIX の絵を元に戻す。ただし、画面に敷いてある空白のタイル（$1FF）は、次の ce_font_last で戻す。先に戻すと、ゲームの絵が画面の全体に一瞬並ぶ。
   ce_close から来る。割り込みを止めた状態で呼び、同じ状態で戻る。D0〜D3・A0〜A4 を壊す。 */
ce_font_out:
    move.w #0x2000,%sr
    move.l #CE_TILES1*64,%d0
    lea LD_FIX+CE_TILES1*32,%a0
    move.l #CE_COUNT1*32,%d1
    jsr fix_upload
    move.l #CE_TILES2*64,%d0
    lea LD_FIX+CE_TILES2*32,%a0
    move.l #(CE_COUNT2-1)*32,%d1
    jsr fix_upload
    move.w #0x2700,%sr
    rts
/* 残りの 1 枚（$1FF）と、UPLOAD の引数を元に戻す。FIX の表を戻した直後に、ce_close から来る。割り込みを止めた状態で呼ぶ。壊すレジスターは同じ。 */
ce_font_last:
    move.l #CE_BLANK*64,%d0
    lea LD_FIX+CE_BLANK*32,%a0
    moveq #32,%d1
    jsr fix_upload
    move.w CE_UP,UP_KIND
    move.l CE_UP+2,UP_DEST
    move.l CE_UP+6,UP_SRC
    move.l CE_UP+10,UP_SIZE
    rts

ce_t_nodata:
    .asciz "NO SAVE DATA"
ce_t_new:
    .asciz "THE SAVE AREA IS NOT INITIALIZED"
ce_t_failed:
    .asciz "THE SAVE AREA CANNOT BE USED"
mm_t_protected:
    .asciz "THE SAVE AREA IS WRITE PROTECTED"
mm_t_full:
    .asciz "NOT ENOUGH FREE SPACE"
    .even
