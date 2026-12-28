/* セーブデータの管理画面。CD 版は内蔵バックアップ RAM（player.s が .include で読み込み、CD プレーヤーの MEMORY ボタンから来る）、
   AES 版はメモリーカード（aes_memory.s が読み込み、A・B・C・D を押したまま起動すると来る）を扱う。
   出来る事：初期化、一覧、削除、使う人の名前の登録。AES 版は、ほかのカードへのコピーも。
   セーブデータの読み書きは、ゲームが使うのと同じ処理（card.s）を呼ぶ。画面は FIX の字だけ。
   CD 版では、この画面の間も曲は鳴り続けるので、待つ所では必ず mm_wait を呼び、曲の進み方を見る。
   使う側が決めておく物：PL_VARS（作業用のメモリーの先頭）、PF_ICON（赤い三角のタイル）、FIXAT、pl_text。 */

    .ifdef CARD_LOCK                /* AES 版：字は縦 16 点で、上半分と下半分（タイルの番号が $100 違う）に分かれている */
    .equ MM_ITEMS,6                 /* メニューの項目の数 */
    .equ MM_BLANK,0x120             /* 印を消す時の空白 */
    .else
    .equ MM_ITEMS,5
    .equ MM_BLANK,0xff
    .endif
    .equ MM_NAME,PL_VARS+0x340      /* 使う人の名前（16 文字）と、終わりの 0 */
    .equ MM_LINE,PL_VARS+0x360      /* 1 行を組み立てる場所 */
    .equ MM_LIST,PL_VARS+0x400      /* 一覧の控え。1 件 24 バイト：題名 20・ゲームの番号 2・データの番号 1・予備 1。最大 128 件 */
    .equ MM_PAGE,PL_VARS+0x35c      /* 名前の字の表のページ（1 語）。0＝英数字、1＝ひらがな、2＝カタカナ */
    .equ MM_ROWS,8                  /* 一覧の 1 画面の件数（2 のべき乗） */
    .equ MM_RED,0x2000              /* FIX の色の組 2＝赤、3＝黄 */
    .equ MM_YELLOW,0x3000

    .macro MM_PUT                   /* タイル D0 を、VADDR に入れた場所へ書く。AES 版は下半分も書く。AES 版だけ D0 を壊す */
    move.w %d0,VDATA
    .ifdef CARD_LOCK
    addi.w #0x100,%d0
    move.w %d0,VDATA
    .endif
    .endm

    .macro TEXTAT col,row,color,label
    lea \label(%pc),%a0
    FIXAT \col,\row,%d0
    move.w #\color,%d1
    bsr pl_text
    .endm

/* メニュー。「戻る」か B ボタンで、呼び出し元へ戻る。レジスターは全部壊す。 */
memory_screen:
    moveq #0,%d6                    /* D6＝選んでいる行（0〜MM_ITEMS−1） */
mm_menu:
    jsr fix_clear
    TEXTAT 10,3,MM_YELLOW,mm_t_title
    TEXTAT 9,7,0,mm_t_1
    TEXTAT 9,10,0,mm_t_2
    TEXTAT 9,13,0,mm_t_3
    .ifdef CARD_LOCK
    TEXTAT 9,16,0,mm_t_copy
    TEXTAT 9,19,0,mm_t_4
    TEXTAT 9,22,0,mm_t_5
    .else
    TEXTAT 9,16,0,mm_t_4
    TEXTAT 9,19,0,mm_t_5
    .endif
1:  moveq #7,%d2                    /* 印：選んでいる行だけに出す。行は 7 から 3 行おき */
    moveq #0,%d3
2:  move.w #MM_BLANK,%d0
    cmp.w %d3,%d6
    bne 3f
    move.w #PF_ICON,%d0             /* 赤い三角 */
3:  move.w #0x7002+7*32,%d1
    add.w %d2,%d1
    move.w %d1,VADDR
    MM_PUT
    addq.w #3,%d2
    addq.w #1,%d3
    cmpi.w #MM_ITEMS,%d3
    blo 2b
4:  bsr mm_wait
    btst #0,%d4                     /* 上 */
    beq 5f
    subq.w #1,%d6
    bpl 1b
    moveq #0,%d6
    bra 1b
5:  btst #1,%d4                     /* 下 */
    beq 6f
    addq.w #1,%d6
    cmpi.w #MM_ITEMS-1,%d6
    bls 1b
    moveq #MM_ITEMS-1,%d6
    bra 1b
6:  btst #5,%d5                     /* B：戻る */
    bne 9f
    btst #4,%d5                     /* A：決める */
    beq 4b
    cmpi.w #MM_ITEMS-1,%d6
    beq 9f
    move.w %d6,-(%sp)
    jsr fix_clear
    move.w (%sp),%d0
    beq 7f
    cmpi.w #MM_ITEMS-2,%d0
    beq 8f
    subq.w #1,%d0                   /* 0＝一覧だけ、1＝消す、2＝コピーする（AES 版だけ） */
    bsr mm_files
    bra 10f
7:  bsr mm_format
    bra 10f
8:  bsr mm_user
10: move.w (%sp)+,%d6
    bra mm_menu
9:  rts

/* 1 フレーム待つ。D4＝方向（押した瞬間と連射。ビット 0〜3＝上・下・左・右）、D5＝ボタン（押した瞬間。ビット 4〜7＝A・B・C・D）を返す。ほかは戻す。 */
mm_wait:
    movem.l %d0-%d3/%d6-%d7/%a0-%a6,-(%sp)
    jsr wait_vblank
    .ifndef CARD_LOCK
    addq.w #1,PL_TIME
    bsr pl_drive                    /* 曲の終わりを見て、次へ進める */
    .endif
    movem.l (%sp)+,%d0-%d3/%d6-%d7/%a0-%a6
    move.b 0x10fd98,%d4
    or.b 0x10fd9e,%d4
    move.b 0x10fd97,%d5
    or.b 0x10fd9d,%d5
    rts
/* どれかのボタンが押されるまで待つ。D4・D5 を壊す。 */
mm_any:
    bsr mm_wait
    andi.b #0xf0,%d5
    beq mm_any
    rts
/* A（はい）か B（いいえ）を待つ。A だけなら Z=0。同時に押した時は、データを消さないように B を優先する。D4・D5 を壊す。 */
mm_yes:
    bsr mm_wait
    andi.b #0x30,%d5
    beq mm_yes
    eori.b #0x20,%d5                /* B を押していればビット 5 が 0 になり、下で Z=1 になる */
    btst #5,%d5
    rts
/* セーブデータの処理を呼ぶ。D0＝命令。結果を D0 に返し、成功なら Z=1。 */
mm_card:
    move.b %d0,C_CMD
    jsr card
    move.b C_ANS,%d0
    .ifdef CARD_LOCK                /* 処理の途中でカードを抜かれると、書けていなくても成功と返る事があるので、入っているかを見直す */
    bne 1f
    bsr mc_present
1:  tst.b %d0
    .endif
    rts
/* 結果の番号 D0 に合う案内を出して、ボタンを待つ。0 なら「終わりました」。D0〜D2・D4・D5・A0 を壊す。 */
mm_result:
    move.w %d0,-(%sp)
    jsr fix_clear
    move.w (%sp)+,%d0
    lea mm_t_done(%pc),%a0
    tst.b %d0
    beq 1f
    lea mm_t_unformatted(%pc),%a0
    cmpi.b #0x81,%d0
    beq 1f
    lea mm_t_none(%pc),%a0
    cmpi.b #0x82,%d0
    beq 1f
    lea mm_t_broken(%pc),%a0
    cmpi.b #0x83,%d0
    beq 1f
    .ifdef CARD_LOCK                /* 抜き差し出来るカードだけで起きる失敗 */
    lea mm_t_nocard(%pc),%a0
    cmpi.b #0x80,%d0
    beq 1f
    lea mm_t_full(%pc),%a0
    cmpi.b #0x84,%d0
    beq 1f
    lea mm_t_protected(%pc),%a0
    cmpi.b #0x85,%d0
    beq 1f
    lea mm_t_changed(%pc),%a0       /* $86 から後は、aes_memory.s が付けた番号 */
    cmpi.b #0x87,%d0
    beq 1f
    lea mm_t_same(%pc),%a0
    cmpi.b #0x88,%d0
    beq 1f
    .endif
    lea mm_t_failed(%pc),%a0
1:  FIXAT 6,11,%d0
    moveq #0,%d1
    bsr pl_text
    TEXTAT 6,14,0,mm_t_any
    bra mm_any

/* 初期化。 */
mm_format:
    TEXTAT 6,8,0,mm_t_format1
    TEXTAT 6,11,MM_RED,mm_t_format2
    TEXTAT 6,17,0,mm_t_yesno
    bsr mm_yes
    beq 9f
    moveq #0,%d0
    bsr mm_card
    bra mm_result
9:  rts

/* 一覧。D0＝1 なら、選んだデータを消せる。2 ならコピー出来る。
   D7＝受け取った D0、D6＝選んでいる番号、D3＝件数。 */
mm_files:
    move.w %d0,%d7
    moveq #0,%d6
mm_reload:
    lea MM_LIST,%a2                 /* 全部の題名を控える */
    clr.w C_SIZE                    /* 何番目か。呼ぶたびに 1 進む */
    moveq #0,%d3
1:  move.l %a2,C_PTR
    moveq #5,%d0                    /* 命令 5：題名を読む */
    bsr mm_card
    bne 2f
    move.w C_GAME,20(%a2)
    move.b C_SUB,22(%a2)
    lea 24(%a2),%a2
    addq.w #1,%d3
    cmpi.w #128,%d3
    blo 1b
    bra 3f
2:  cmpi.b #0x82,%d0                /* $82＝もう無い。ほかは失敗 */
    bne mm_result
3:
    .ifdef CARD_LOCK
    bsr mc_snap                     /* 後で、カードが差し替えられていないかを調べるための控え */
    .endif
    tst.w %d3
    beq mm_result                   /* D0＝$82：1 件も無い */
    cmp.w %d3,%d6
    blo mm_page
    move.w %d3,%d6
    subq.w #1,%d6
mm_page:
    jsr fix_clear
    lea mm_t_2(%pc),%a0
    tst.w %d7
    beq 1f
    lea mm_t_3(%pc),%a0
    .ifdef CARD_LOCK
    cmpi.w #2,%d7
    bne 1f
    lea mm_t_copy(%pc),%a0
    .endif
1:  FIXAT 5,2,%d0
    move.w #MM_YELLOW,%d1
    bsr pl_text
    lea mm_t_back(%pc),%a0
    tst.w %d7
    beq 1f
    lea mm_t_delete(%pc),%a0
    .ifdef CARD_LOCK
    cmpi.w #2,%d7
    bne 1f
    lea mm_t_copy2(%pc),%a0
    .endif
1:  FIXAT 5,25,%d0
    moveq #0,%d1
    bsr pl_text
    /* 1 行ずつ：ゲームの番号（16 進 4 桁）-データの番号、題名 */
    move.w %d6,%d2
    andi.w #-MM_ROWS,%d2            /* D2＝この画面の最初の番号 */
    move.w %d2,%d0
    mulu #24,%d0
    lea MM_LIST,%a2
    adda.l %d0,%a2
    move.w #0x7002+5*32+5,%d5       /* D5＝書く場所 */
2:  cmp.w %d3,%d2
    bhs 5f
    lea MM_LINE,%a1
    move.w 20(%a2),%d0
    moveq #3,%d4
3:  rol.w #4,%d0
    bsr mm_hex
    dbra %d4,3b
    move.b #'-',(%a1)+
    move.b 22(%a2),%d0
    bsr mm_hex
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    movea.l %a2,%a0
    moveq #19,%d4
4:  move.b (%a0)+,%d0
    bsr mm_char
    dbra %d4,4b
    clr.b (%a1)
    lea MM_LINE,%a0
    move.w %d5,%d0
    moveq #0,%d1
    move.w %d2,-(%sp)
    bsr pl_text
    move.w (%sp)+,%d2
    lea 24(%a2),%a2
    addq.w #2,%d5
    addq.w #1,%d2
    move.w %d2,%d0
    andi.w #MM_ROWS-1,%d0
    bne 2b
/* 印を、選んでいる行に出す。 */
5:  moveq #0,%d2
6:  move.w #MM_BLANK,%d0
    move.w %d6,%d1
    andi.w #MM_ROWS-1,%d1
    cmp.w %d1,%d2
    bne 7f
    move.w #PF_ICON,%d0
7:  move.w #0x7002+3*32+5,%d1
    add.w %d2,%d1
    add.w %d2,%d1
    move.w %d1,VADDR
    MM_PUT
    addq.w #1,%d2
    cmpi.w #MM_ROWS,%d2
    blo 6b
mm_files_key:
8:  bsr mm_wait
    btst #5,%d5
    bne 9f
    btst #4,%d5
    bne mm_pick
    .ifdef CARD_LOCK
    btst #6,%d5                     /* C：全部コピー */
    bne mm_copy_all
    .endif
    move.w %d6,%d2                  /* D2＝動く前 */
    moveq #-1,%d0
    lsr.b #1,%d4
    bcs 1f
    moveq #1,%d0
    lsr.b #1,%d4
    bcs 1f
    moveq #-MM_ROWS,%d0             /* 左右は 1 画面ずつ */
    lsr.b #1,%d4
    bcs 1f
    moveq #MM_ROWS,%d0
    lsr.b #1,%d4
    bcc 8b
1:  add.w %d0,%d6
    bpl 2f
    moveq #0,%d6
2:  cmp.w %d3,%d6
    blo 3f
    move.w %d3,%d6
    subq.w #1,%d6
3:  move.w %d6,%d0                  /* 同じ画面の中なら、印だけを動かす */
    eor.w %d2,%d0
    andi.w #-MM_ROWS,%d0
    beq 5b
    bra mm_page
9:  rts
/* 選んだデータを消す（AES 版のコピーの画面では、コピーする）。確認してから。
   消す処理（命令 4）は、番号で先頭から探す。管理情報が壊れて同じ番号のデータが 2 つある時は、選んでいない方が消えるので、消さずに案内を出す。 */
mm_pick:
    tst.w %d7
    beq 8b
    move.w %d6,%d0
    mulu #24,%d0
    lea MM_LIST,%a2
    adda.l %d0,%a2                  /* A2＝選んだデータ */
    lea MM_LIST,%a1
    move.w %d3,%d2                  /* 件数だけ回る。1 件以上ある */
    subq.w #1,%d2
1:  cmpa.l %a1,%a2
    beq 2f
    move.w 20(%a1),%d0
    cmp.w 20(%a2),%d0
    bne 2f
    move.b 22(%a1),%d0
    cmp.b 22(%a2),%d0
    bne 2f
    move.w #0x83,%d0                /* 「データが壊れている」 */
    bra mm_result
2:  lea 24(%a1),%a1
    dbra %d2,1b
    .ifdef CARD_LOCK
    cmpi.w #2,%d7
    beq mm_copy
    .endif
    TEXTAT 5,23,MM_RED,mm_t_sure
    bsr mm_yes
    beq mm_page
    move.w %d6,%d0
    mulu #24,%d0
    lea MM_LIST,%a2
    adda.l %d0,%a2
    .ifdef CARD_LOCK                /* 確認の間に別のカードへ替えられていたら、同じ番号でも別のデータなので消さない */
    bsr mc_unchanged
    bne mm_result
    .endif
    move.w 20(%a2),C_GAME
    move.b 22(%a2),C_SUB
    moveq #4,%d0                    /* 命令 4：消す */
    bsr mm_card
    bne mm_result
    bra mm_reload
    .include "memory_char.s"

/* 使う人の名前。字の表から選んで A で入れる。C で 1 文字消す。D で英数字・ひらがな・カタカナを替える。END で保存し、B で保存せずに戻る。
   D6＝字の表の横（0〜9）、D7＝縦（0〜5 は字、6 は SPACE・DELETE・END）、D3＝入れた文字数。 */
mm_user:
    lea MM_NAME,%a0
    clr.l (%a0)
    clr.l 4(%a0)
    clr.l 8(%a0)
    clr.l 12(%a0)
    clr.b 16(%a0)
    move.l %a0,C_PTR
    moveq #7,%d0                    /* 命令 7：名前を読む */
    bsr mm_card
    beq 1f
    cmpi.b #0x82,%d0                /* $82＝まだ付けていない */
    bne mm_result
1:
    .ifdef CARD_LOCK
    bsr mc_snap
    .endif
    moveq #16,%d3                   /* 終わりの空白を除いた長さ */
    lea MM_NAME+16,%a0
2:  move.b -(%a0),%d0
    beq 3f
    cmpi.b #' ',%d0
    bne 4f
3:  clr.b (%a0)
    subq.w #1,%d3
    bne 2b
4:  moveq #0,%d6
    moveq #0,%d7
    TEXTAT 5,3,MM_YELLOW,mm_t_4
    TEXTAT 5,24,0,mm_t_name
    TEXTAT 5,26,0,mm_t_name2
    clr.w MM_PAGE
mm_user_draw:
    lea MM_LINE,%a1                 /* 名前：[と]の間に 16 文字 */
    move.b #'[',(%a1)+
    lea MM_NAME,%a0
    moveq #0,%d2
1:  moveq #'_',%d0
    cmp.w %d3,%d2
    bhs 2f
    move.b (%a0,%d2.w),%d0
2:  bsr mm_char
    addq.w #1,%d2
    cmpi.w #16,%d2
    blo 1b
    move.b #']',(%a1)+
    clr.b (%a1)
    lea MM_LINE,%a0
    FIXAT 11,6,%d0
    moveq #0,%d1
    bsr pl_text
    /* 字の表：10 列 × 6 段。選んでいる字だけ赤 */
    suba.l %a1,%a1                  /* A1＝表の中の番号 */
    moveq #0,%d2                    /* D2＝段 */
3:  moveq #0,%d4                    /* D4＝列 */
4:  move.w %d4,%d0
    mulu #3*32,%d0
    add.w %d2,%d0
    add.w %d2,%d0
    addi.w #0x7002+6*32+8,%d0
    move.w %d0,VADDR
    move.w %a1,%d0
    addq.w #1,%a1
    bsr mm_letter
    .ifndef CARD_LOCK               /* AES 版は、どの字もタイル $100＋番号（上半分） */
    tst.b %d0
    bpl 10f
    .endif
    addi.w #0x100,%d0               /* 仮名の絵は、タイル $100＋番号 */
10:
    cmp.w %d4,%d6
    bne 5f
    cmp.w %d2,%d7
    bne 5f
    ori.w #MM_RED,%d0
5:  MM_PUT
    addq.w #1,%d4
    cmpi.w #10,%d4
    blo 4b
    addq.w #1,%d2
    cmpi.w #6,%d2
    blo 3b
    moveq #0,%d4                    /* 下の段の 3 つ */
6:  move.w #0,%d1
    cmpi.w #6,%d7
    bne 7f
    bsr mm_low
    cmp.w %d0,%d4
    bne 7f
    move.w #MM_RED,%d1
7:  move.w %d4,%d0
    lsl.w #2,%d0
    lea mm_lows(%pc),%a0
    lea (%a0,%d0.w),%a1
    move.w (%a1)+,%d0
    adda.w (%a1),%a0
    bsr pl_text
    addq.w #1,%d4
    cmpi.w #3,%d4
    blo 6b
8:  bsr mm_wait
    btst #5,%d5
    bne 9f
    btst #6,%d5
    bne mm_erase
    tst.b %d5                       /* ビット 7＝D：次のページ */
    bmi mm_next
    btst #4,%d5
    bne mm_enter
    moveq #15,%d0
    and.b %d4,%d0
    beq 8b
    lsr.b #1,%d4                    /* 上・下は端で止まり、左・右は反対の端へ回る */
    bcc 1f
    tst.w %d7
    beq 1f
    subq.w #1,%d7
1:  lsr.b #1,%d4
    bcc 2f
    cmpi.w #6,%d7
    beq 2f
    addq.w #1,%d7
2:  cmpi.w #6,%d7
    beq 5f
    lsr.b #1,%d4
    bcc 4f
    subq.w #1,%d6
    bpl 4f
    moveq #9,%d6
4:  lsr.b #1,%d4
    bcc mm_user_draw
    addq.w #1,%d6
    cmpi.w #9,%d6
    bls mm_user_draw
    moveq #0,%d6
    bra mm_user_draw
5:  bsr mm_low                      /* 下の段は、3 つを 1 つずつ動く。横の位置は、番号×4 に直す */
    lsr.b #1,%d4
    bcc 6f
    subq.w #1,%d0
    bpl 7f
    moveq #2,%d0
    bra 7f
6:  lsr.b #1,%d4
    bcc mm_user_draw
    addq.w #1,%d0
    cmpi.w #3,%d0
    blo 7f
    moveq #0,%d0
7:  lsl.w #2,%d0
    move.w %d0,%d6
    bra mm_user_draw
9:  rts
/* 下の段で選んでいる物の番号（0〜2）を D0 に返す。 */
mm_low:
    move.w %d6,%d0
    lsr.w #2,%d0
    rts
mm_enter:
    cmpi.w #6,%d7
    beq 1f
    move.w %d7,%d0
    mulu #10,%d0
    add.w %d6,%d0
    bsr mm_letter
    bra 2f
1:  bsr mm_low
    subq.w #1,%d0
    beq mm_erase
    bpl 3f
    moveq #' ',%d0
2:  cmpi.w #16,%d3
    bhs mm_user_draw
    lea MM_NAME,%a0
    move.b %d0,(%a0,%d3.w)
    addq.w #1,%d3
    bra mm_user_draw
/* 保存する。余りは空白で埋める。 */
3:  lea MM_NAME,%a0
4:  cmpi.w #16,%d3
    bhs 5f
    move.b #' ',(%a0,%d3.w)
    addq.w #1,%d3
    bra 4b
5:
    .ifdef CARD_LOCK
    bsr mc_unchanged
    bne mm_result
    .endif
    move.l %a0,C_PTR
    moveq #6,%d0                    /* 命令 6：名前を書く */
    bsr mm_card
    bra mm_result
mm_erase:
    tst.w %d3
    beq mm_user_draw
    subq.w #1,%d3
    bra mm_user_draw
mm_next:
    addq.w #1,MM_PAGE
    cmpi.w #3,MM_PAGE
    blo mm_user_draw
    clr.w MM_PAGE
    bra mm_user_draw
/* 字の表の D0 番目（0〜59）の字を、今のページから取って D0 に返す。A0 を壊す。 */
mm_letter:
    cmpi.w #1,MM_PAGE
    beq 1f
    bhi 2f
    lea mm_letters(%pc),%a0
    adda.w %d0,%a0
    moveq #0,%d0
    move.b (%a0),%d0
    rts
1:  addi.w #0x80,%d0                /* 仮名は、番号の順に並んでいる */
    rts
2:  addi.w #0xc0,%d0
    rts
mm_letters:                         /* 60 字 */
    .ascii "ABCDEFGHIJKLMNOPQRSTUVWXYZ.-!&0123456789"
    .ifdef CARD_LOCK                /* 「@」の絵が無いカートリッジがあるので、代わりに $5C（¥）を入れる */
    .ascii "?'\"():+*/=,;#%\\$<>[]"
    .else
    .ascii "?'\"():+*/=,;#%@$<>[]"
    .endif
    .if .-mm_letters-60
    .error "字の表が 60 字ではありません"
    .endif
mm_lows:                            /* {書く場所, 字} */
    .word 0x7002+6*32+21,mm_t_space-mm_lows
    .word 0x7002+17*32+21,mm_t_erase-mm_lows
    .word 0x7002+29*32+21,mm_t_end-mm_lows

mm_t_title:
    .ifdef CARD_LOCK
    .asciz "MEMORY CARD MANAGER"
mm_t_1:
    .asciz "INITIALIZE CARD"
mm_t_copy:
    .asciz "COPY SAVE DATA"
mm_t_copy2:
    .asciz "A:COPY   C:COPY ALL   B:BACK"
mm_t_nocard:
    .asciz "NO MEMORY CARD"
mm_t_full:
    .asciz "NOT ENOUGH FREE SPACE"
mm_t_protected:
    .asciz "THE CARD IS WRITE PROTECTED"
mm_t_changed:
    .asciz "THE CARD WAS CHANGED"
mm_t_same:
    .asciz "THIS IS THE SAME CARD"
    .else
    .asciz "SAVE DATA MANAGER"
mm_t_1:
    .asciz "INITIALIZE SAVE AREA"
    .endif
mm_t_2:
    .asciz "LIST SAVE DATA"
mm_t_3:
    .asciz "DELETE SAVE DATA"
mm_t_4:
    .asciz "USER NAME"
mm_t_5:
    .asciz "EXIT"
mm_t_format1:
    .ifdef CARD_LOCK
    .asciz "INITIALIZE THE MEMORY CARD?"
    .else
    .asciz "INITIALIZE THE SAVE AREA?"
    .endif
mm_t_format2:
    .asciz "ALL SAVE DATA WILL BE LOST"
mm_t_yesno:
    .asciz "A:YES   B:NO"
mm_t_back:
    .asciz "B:BACK"
mm_t_delete:
    .asciz "A:DELETE   B:BACK"
mm_t_sure:
    .asciz "DELETE THIS DATA?  A:YES  B:NO"
mm_t_name:
    .asciz "A:ENTER  C:DELETE  B:CANCEL"
mm_t_name2:
    .asciz "D:LETTERS / KANA"
mm_t_space:
    .asciz "SPACE"
mm_t_erase:
    .asciz "DELETE"
mm_t_end:
    .asciz "END"
mm_t_done:
    .asciz "DONE"
mm_t_unformatted:
    .asciz "NOT INITIALIZED"
mm_t_none:
    .asciz "NO SAVE DATA"
mm_t_broken:
    .asciz "THE SAVE DATA IS DAMAGED"
mm_t_failed:
    .asciz "FAILED"
mm_t_any:
    .asciz "ANY BUTTON: OK"
    .even
