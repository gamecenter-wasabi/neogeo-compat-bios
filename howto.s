/* 遊び方の説明の画面（HOW_TO_PLAY、$C00474）。MVS 版だけの機能で、boot.s が .include で読み込む。
   ゲームが、プレイを始める前に呼ぶ（手元では bstars・bstarsh・mahretsu・nam1975）。
   操作盤の絵を出し、ゲームが $10F300 に置いた手順のとおりに、レバーの矢印とボタンを点灯させ、説明の文を書く。
   絵と文字は、基板の文字の ROM（sfix.sfix。board_roms.py が作る自作の絵）を使う。

   手順は 4 バイトの値の列。値の大きさで意味が決まる：
     0              終わり
     $1〜$FE        ここから「くり返しの終わり」までを、この回数くり返す
     $FF            くり返しの終わり。くり返しの中に、別のくり返しは入れられない（本物も同じ）
     $100〜$1FF     下位 8 ビット＝点灯させる矢印。ビット 0 が上で、右回りに 8 方向
     $200〜$2FF     下位 4 ビット＝点灯させるボタン。ビット 0 から順に A・B・C・D
     それより大きい MESS_OUT の命令の列の番地。この後ろの 1 語が、次へ進むまでのフレーム数
   矢印とボタンの指定の後は、続けて次の値を読む。それが 0 なら終わりではなく、後ろの 1 語がフレーム数。 */
    .equ HT_SCRIPT,0x10f300
    .equ HT_TILE,0x280              /* 絵の最初のタイル。上から下へ、左の列から順に番号が増える（board_roms.py の HOW_TILE と合わせる） */
    .equ HT_LEFT,2                  /* 絵を置く場所と大きさ（列・行。FIX の表の中での位置） */
    .equ HT_TOP,3
    .equ HT_COLS,36
    .equ HT_ROWS,27
    .equ HT_PANEL,5                 /* 絵の中の、操作盤の最初の行と行の数。ほかの行は、文の枠 */
    .equ HT_PANEL_ROWS,12
    .equ HT_MIDDLE,18               /* 操作盤の右半分（ボタンの側）が始まる列 */
    .equ HT_ARROWS,0x400000+2*32+2*5    /* 矢印 8 個の色（色の組 2 の 5〜12 番） */
    .equ HT_BUTTONS,0x400000+3*32+2*5   /* ボタン 4 個の色（色の組 3 の 5〜8 番） */
    .equ HT_ARROW_OFF,0x0346        /* 矢印の色：消えている時（暗い青）と、点灯した時（明るい黄） */
    .equ HT_ARROW_ON,0x0ff2

/* ゲームが呼ぶ。レジスターは全部戻す。戻る時、割り込みは許可した状態になる（本物と同じ）。
   A1＝手順の次の値、A3＝くり返しの始まり、D6＝くり返しの残りの回数、D7＝次へ進むまでのフレーム数 */
howto:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.b #1,0x10fdc2              /* 画面を作り終えるまで、割り込みの中の MESS_OUT を休ませる */
    bclr #7,0x10fd80                /* 垂直帰線を BIOS が受け持つ。この間は、PLAYER_START なども呼ばれない */
    move.w #0x2700,%sr
    move.b #0,0x3a0003              /* 基板側の例外ベクター。割り込みを許可する前に選ぶ */
    move.w #7,IRQACK
    move.w #0x2000,%sr
    bsr sound_prepare               /* 音の ROM も替わるので、先に音の CPU を RAM で待たせる */
    bsr ht_wait
    clr.l 0x400002                  /* 前の画面の字が、違う絵に化けて見えないように黒くする */
    clr.w 0x401ffe                  /* 背景の色 */
    move.b #0,0x3a000b              /* 基板側の文字と音源 */
    bsr sprites_clear
    bsr fix_clear
    lea ht_colors(%pc),%a1          /* 色の組 1〜3 と 9 */
    lea 0x400000+32,%a0
    moveq #3*8-1,%d0
1:  move.l (%a1)+,(%a0)+
    dbra %d0,1b
    lea 0x400000+9*32,%a0
    move.l (%a1)+,(%a0)+
    move.l (%a1)+,(%a0)+
    bsr ht_draw
    bsr sound_init
    move.l #0x10ff00,0x10fdbe       /* 表示の命令の待ち行列を空にする */
    clr.b 0x10fdc2

    lea HT_SCRIPT,%a1
    moveq #1,%d6                    /* 始まりの無い「くり返しの終わり」が来ても、そのまま先へ進む */
ht_next:
    move.l (%a1)+,%d0
    beq ht_end
ht_value:
    cmpi.l #0x100,%d0
    blo ht_repeat
    cmpi.l #0x200,%d0
    blo ht_lever
    cmpi.l #0x300,%d0
    blo ht_button
    /* 文：番地を待ち行列に足す。次の垂直帰線の割り込みで、MESS_OUT が画面へ書く */
    move.b #1,0x10fdc2
    movea.l 0x10fdbe,%a0
    move.l %d0,(%a0)+
    move.l %a0,0x10fdbe
    clr.b 0x10fdc2
ht_hold:
    move.w (%a1)+,%d7
1:  bsr ht_wait
    tst.b COIN_CALLS                /* 説明の間に入ったコインの音は、BIOS の音で鳴らす（本物も同じ）。1 フレームに 1 回 */
    beq 2f
    subq.b #1,COIN_CALLS
    move.b #0x14,0x320000           /* 音の CPU の BIOS（sm1.s）への命令 */
2:  move.b 0x10feeb,%d0             /* 1P・2P が押した瞬間のボタン。A〜D のどれかで、説明を終える */
    or.b 0x10fd9d,%d0
    andi.b #0xf0,%d0
    bne ht_end
    subq.w #1,%d7
    bhi 1b                          /* 0 が書いてあっても、1 フレームで進む */
    bra ht_next
ht_repeat:
    cmpi.b #0xff,%d0
    beq 1f
    move.b %d0,%d6
    movea.l %a1,%a3
    bra ht_next
1:  subq.b #1,%d6
    beq ht_next
    movea.l %a3,%a1
    bra ht_next
ht_lever:
    lea HT_ARROWS,%a0
    moveq #7,%d2
1:  lsr.b #1,%d0                    /* 下のビットから 1 つずつ見る */
    bcs 2f
    move.w #HT_ARROW_OFF,(%a0)+
    bra 3f
2:  move.w #HT_ARROW_ON,(%a0)+
3:  dbra %d2,1b
    bra ht_more
ht_button:
    lea HT_BUTTONS,%a0
    lea ht_button_colors(%pc),%a2
    moveq #3,%d2
1:  move.l (%a2)+,%d3               /* 上位の語＝消えている時、下位の語＝点灯した時 */
    lsr.b #1,%d0
    bcs 2f
    swap %d3
2:  move.w %d3,(%a0)+
    dbra %d2,1b
ht_more:
    move.l (%a1)+,%d0
    bne ht_value
    bra ht_hold

/* 終わり：画面を消し、音・文字・例外ベクターをゲームの側へ戻す */
ht_end:
    move.b #1,0x10fdc2
    move.l #0x10ff00,0x10fdbe
    clr.l 0x400002
    move.w #1,VSTEP                 /* 文字の面の全部を $20 で埋める（本物と同じ状態でゲームへ戻す） */
    move.w #0x7000,VADDR
    moveq #0x20,%d0
    move.w #1279,%d1
1:  move.b #0,WD
    move.w %d0,VDATA
    dbra %d1,1b
    clr.b 0x10fdc2
    bsr sound_prepare
    bsr ht_wait
    move.b #0,0x3a001b              /* ゲーム側の文字と音源 */
    bsr sound_init
    move.b #0,0x3a0013              /* ゲーム側の例外ベクター */
    clr.b COIN_CALLS                /* 鳴らし切れなかったコインの音は、ゲームへ戻った後に鳴らさない */
    bset #7,0x10fd80                /* 最後に、垂直帰線をゲームへ返す */
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts

/* 次の垂直帰線の割り込みが終わるまで待つ。レジスターは変えない。 */
ht_wait:
    move.b #1,0x10fe8c              /* bios_irq1 が、処理の最後に 0 へ戻す */
1:  tst.b 0x10fe8c
    bne 1b
    move.b #0,WD
    rts

/* 操作盤と文の枠を FIX の表へ書く。D0〜D4 を壊す。 */
ht_draw:
    move.w #1,VSTEP
    move.w #0x7000+HT_LEFT*32+HT_TOP,%d0
    move.w #HT_TILE,%d1
    moveq #0,%d2                    /* D2＝列、D3＝行 */
1:  move.w %d0,VADDR
    move.b #0,WD
    moveq #0,%d3
2:  move.w %d1,%d4
    addi.w #0x1000,%d4              /* 文の枠は色の組 1 */
    cmpi.w #HT_PANEL,%d3
    blo 3f
    cmpi.w #HT_PANEL+HT_PANEL_ROWS,%d3
    bhs 3f
    addi.w #0x1000,%d4              /* 操作盤の左半分は 2、右半分は 3 */
    cmpi.w #HT_MIDDLE,%d2
    blo 3f
    addi.w #0x1000,%d4
3:  move.w %d4,VDATA
    addq.w #1,%d1
    addq.w #1,%d3
    cmpi.w #HT_ROWS,%d3
    blo 2b
    addi.w #32,%d0
    addq.w #1,%d2
    cmpi.w #HT_COLS,%d2
    blo 1b
    rts

/* 自作の色。1 組 16 色で、0 番は透明 */
ht_colors:
    .word 0,0x08bf,0x005b,0x0026,0,0,0,0,0,0,0,0,0,0,0,0        /* 組 1：文の枠（内から 明・中・暗） */
    .word 0,0x0567,0x09ab,0x0234,0x0000                         /* 組 2：操作盤の面・明るい縁・暗い縁・黒 */
    .rept 8
    .word HT_ARROW_OFF
    .endr
    .word 0x0d22,0x0fbb,0x0ccc                                  /* レバーの玉・玉の光・軸 */
    .word 0,0x0567,0x09ab,0x0234,0x0000,0x0711,0x0661,0x0162,0x0137,0x0eee,0x0999,0x0fff,0,0,0,0  /* 組 3：同じ 4 色、ボタン 4 個、ボタンの縁（明・暗）、字 */
    .word 0,0x0fff,0,0x0aaa                                     /* 組 9：説明の文（字・背景） */
ht_button_colors:                   /* A 赤・B 黄・C 緑・D 青。消えている時、点灯した時 */
    .word 0x0711,0x0f44, 0x0661,0x0ff3, 0x0162,0x04f6, 0x0137,0x04af
