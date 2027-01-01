/* MVS 版の設定画面（店の人が使う画面）。boot.s が .include で読み込む。
   入り方：ディップスイッチ 1（SETTING MODE）を入れて起動するか、動作中にテストボタンを押す。どちらも reset を通って settings へ来る。
   ここへ来た時は、基板側の例外ベクター・文字・音を選んだまま、今のゲームのバックアップ RAM の登録まで済んでいる。
   終わる時は本体を起動し直すので、呼び出し元へは戻らない。
   字は、基板の文字の ROM（sfix.sfix）の縦 16 点の字と 8 点の字を使う。 */
    .equ ST_VARS,0x100000           /* 作業用のメモリー。終わったら起動し直すので、ゲーム用の RAM を借りられる */
    .equ ST_LINE,ST_VARS            /* 1 行を組み立てる場所（64 バイト） */
    .equ ST_PART,ST_VARS+0x40       /* 1 行に値が 2 つ以上ある時の、選んでいる値の番号（1 語） */
    .equ ST_EDIT,ST_VARS+0x42       /* 直している日時（番号の画面では、4 桁の番号）。年・月・日・時・分・秒（2 進数で 1 バイトずつ） */
    .equ ST_ONE,ST_VARS+0x48        /* 筐体の設定の画面だけで使う。0＝コンティニューの行がある、3＝無い（日本版）。3 は、その下の行を上へ詰める行数（1 語） */
    .equ ST_DIPS,ST_VARS+0x80       /* ゲームの設定の項目。1 件 8 バイト：種類（1 語）・値の位置（1 語）・名前の番地。最大 14 件 */
    .equ ST_WHITE,0                 /* 色の組 */
    .equ ST_RED,0x2000
    .equ ST_YELLOW,0x3000
    .equ ST_CABINET,0xd0003a        /* 筐体の設定（boot.s の bk_cabinet の並び） */

    .macro FIXAT col,row,to         /* FIX の表の番地。見える所の左上が 0,0 */
    move.w #0x7002+\col*32+\row,\to
    .endm
    .macro TEXTAT col,row,color,label   /* 縦 16 点の字 */
    lea \label(%pc),%a0
    FIXAT \col,\row,%d0
    move.w #\color,%d1
    bsr pl_text
    .endm
    .macro CABAT col,row,label      /* 筐体の設定の画面の、詰める行の名前（白） */
    lea \label(%pc),%a0
    FIXAT \col,\row,%d0
    sub.w ST_ONE,%d0
    move.w #ST_WHITE,%d1
    bsr pl_text
    .endm
    .macro SMALLAT col,row,color,label  /* 8 点の字 */
    lea \label(%pc),%a0
    FIXAT \col,\row,%d0
    move.w #\color,%d1
    bsr st_small
    .endm

st_main_list:                       /* 項目の名前。st_main_jump と同じ順 */
    .word st_t_hw-st_main_list,st_t_dipsw-st_main_list,st_t_soft-st_main_list,st_t_books-st_main_list,st_t_code-st_main_list,st_t_clock-st_main_list,st_t_exit-st_main_list
st_main_jump:
    .word st_hw-st_main_jump,st_dipsw-st_main_jump,st_soft-st_main_jump,st_books-st_main_jump,st_code-st_main_jump,st_clock-st_main_jump,st_exit-st_main_jump
    .equ ST_MAIN_ITEMS,(.-st_main_jump)/2

settings:
    movea.l #BSTACK,%sp
    move.b #3,STATE                 /* 3＝設定画面。コイン・スタート・テストボタンの処理を休ませる */
    clr.b 0x10fd94                  /* 麻雀パネルの設定でも、ふつうの十字キーとボタンとして読む */
    clr.b 0x10fd9a
    move.l #0x0fff0000,0x400002     /* 字の色：組 0＝白、2＝赤、3＝黄。2 番目の色は字の背景 */
    move.l #0x0f000000,0x400002+2*32
    move.l #0x0ff00000,0x400002+3*32
    move.b #3,SOUND_CPU             /* テストボタンで来た時に、ゲームの音が鳴ったままにならないように、音の CPU をやり直して音を止める */
    bsr st_wait
    move.b SOUND_CPU,%d3            /* やり直した後の返事は 0 */
    move.b #TONE,SOUND_CPU
    bsr st_wait
    cmpi.b #0xa5,SOUND_CPU          /* 返事が 0 から $A5 に変わらなければ、sm1.s は動いていない。音の CPU の BIOS が無い基板では、
                                       いつもカートリッジ側のプログラムが動くので、テストの音は出せない */
    seq HW_TONES
    tst.b %d3
    beq 1f
    clr.b HW_TONES
1:
    moveq #0,%d6                    /* D6＝選んでいる項目 */
/* 最初のメニュー */
st_main:
    bsr st_clear
    TEXTAT 13,0,ST_YELLOW,st_t_title
    lea st_main_list(%pc),%a3
    moveq #ST_MAIN_ITEMS,%d3
    bsr st_list
1:  bsr calendar                    /* 下に今の日時を出す。1 秒ごとに変わるので、毎フレーム読む */
    bsr st_now
    FIXAT 8,25,%d0
    moveq #ST_WHITE,%d1
    bsr pl_text
    bsr st_wait
    bsr st_updown
    btst #4,%d5                     /* A：決める */
    beq 1b
    move.w %d6,-(%sp)
    bsr st_clear
    move.w (%sp),%d0
    add.w %d0,%d0
    lea st_main_jump(%pc),%a0
    adda.w (%a0,%d0.w),%a0
    moveq #0,%d6
    clr.w ST_PART
    jsr (%a0)
    move.w (%sp)+,%d6
    bra st_main

/* ---- 共通の部品 ---- */
st_clear:
    jmp fix_clear                   /* D0・D1・A0 を壊す */
/* 1 フレーム待つ。D4＝押した瞬間と連射（ビット 0〜3＝上・下・左・右、4〜7＝A〜D）、D5＝押した瞬間だけ（同じ並び）。1P と 2P のどちらでもよい。
   割り込みは待つ間だけ許す。画面とバックアップ RAM を書いている途中で、割り込みの処理が番地の設定や書き込みの許可を変えないようにするため。 */
st_wait:
    move.b #1,0x10fe8c              /* bios_irq1 が最後に 0 へ戻す */
    move.w #0x2000,%sr
1:  tst.b 0x10fe8c
    bne 1b
    move.w #0x2700,%sr
    move.b 0x10fd98,%d4
    or.b 0x10fd9e,%d4
    move.b 0x10fd97,%d5
    or.b 0x10fd9d,%d5
    rts
/* 上下で D6 を動かし（0〜D3−1。端で止まる）、印を描き直す。D7＝最初の行の印の場所。D0〜D2 を壊す。 */
st_updown:
    btst #0,%d4
    beq 1f
    tst.w %d6
    beq 1f
    subq.w #1,%d6
    bra st_mark
1:  btst #1,%d4
    beq 2f
    move.w %d6,%d0
    addq.w #1,%d0
    cmp.w %d3,%d0
    bhs 2f
    move.w %d0,%d6
    bra st_mark
2:  rts
/* 項目の名前を、3 行おきに並べて印を出す。A3＝名前の表（表の先頭からの差）、D3＝数、D6＝選んでいる項目。
   D7 に印の場所を返す。D0〜D2・A0・A1 を壊す。 */
st_list:
    movea.l %a3,%a1
    moveq #0,%d2
1:  movem.l %d2-%d3,-(%sp)
    movea.l %a3,%a0
    adda.w (%a1)+,%a0
    mulu #3,%d2
    FIXAT 9,3,%d0
    add.w %d2,%d0
    moveq #ST_WHITE,%d1
    bsr pl_text
    movem.l (%sp)+,%d2-%d3
    addq.w #1,%d2
    cmp.w %d3,%d2
    blo 1b
    FIXAT 6,3,%d7
/* 選んでいる行の左に、赤い「>」を出す。D6＝番号、D3＝数、D7＝最初の行の印の場所（3 行おき）。D0〜D2 を壊す。 */
st_mark:
    moveq #0,%d2
    move.w %d7,%d1
1:  move.w #0x100+' ',%d0
    cmp.w %d2,%d6
    bne 2f
    move.w #ST_RED+0x100+'>',%d0
2:  move.w %d1,VADDR                /* VSTEP は 1（下の行へ）のまま */
    move.w %d0,VDATA
    addi.w #0x100,%d0
    move.w %d0,VDATA
    addq.w #3,%d1
    addq.w #1,%d2
    cmp.w %d3,%d2
    blo 1b
    rts
/* 8 点の字を書く。A0＝字、D0＝FIX の表の場所、D1＝色の組。D2・A0 を壊す。 */
st_small:
    move.w #32,VSTEP
    move.w %d0,VADDR
1:  moveq #0,%d2
    move.b (%a0)+,%d2
    beq 2f
    add.w %d1,%d2
    move.w %d2,VDATA
    bra 1b
2:  move.w #1,VSTEP
    rts
/* A0 の字を D0 の場所に書き、D0 を字の数だけ右へ進める。D1＝色の組。A0・D2 を壊す。 */
st_put:
    bsr pl_text
1:  tst.b (%a0)+
    beq 2f
    addi.w #32,%d0
    bra 1b
2:  rts
/* 値 D2 番が、選んでいる行の選んでいる値なら赤、そうでなければ白を D1 に返す。行が選ばれているかは D3＝0（選択中）で渡す。 */
st_color:
    moveq #ST_WHITE,%d1
    tst.w %d3
    bne 1f
    cmp.w ST_PART,%d2
    bne 1f
    move.w #ST_RED,%d1
1:  rts
/* D0（0〜99 の 2 進数）を BCD にして、D0 の下位バイトに返す（上位は不定）。D1 を壊す。 */
st_to_bcd:
    andi.l #0xff,%d0
    divu #10,%d0
    move.w %d0,%d1
    lsl.w #4,%d1
    swap %d0
    or.w %d1,%d0
    rts
/* D0（BCD）を 2 進数にして D0 に返す。D1 を壊す。 */
st_from_bcd:
    moveq #0,%d1
    move.b %d0,%d1
    andi.w #15,%d0
    lsr.w #4,%d1
    mulu #10,%d1
    add.w %d1,%d0
    rts
/* D0（BCD）を 2 文字にして (A1)+ へ書く。D0・D1 を壊す。 */
st_two:
    move.b %d0,%d1
    lsr.b #4,%d1
    addi.b #'0',%d1
    move.b %d1,(%a1)+
    andi.b #15,%d0
    addi.b #'0',%d0
    move.b %d0,(%a1)+
    rts
/* A0 の字（0 で終わる）を (A1)+ へ写す。0 は写さない。 */
st_copy:
    tst.b (%a0)
    beq 1f
    move.b (%a0)+,(%a1)+
    bra st_copy
1:  rts
/* D0 を、バックアップ RAM の (A1) へ 1 バイト書く。書く時だけ許可する。 */
st_poke:
    move.b #0,0x3a001d
    move.b %d0,(%a1)
    move.b #0,0x3a000d
    rts
/* CAL の日時を「2026-12-27 SUN 23:16:30」の形で ST_LINE に作り、A0 に返す。D0・D1・A1 を壊す。年は 2000〜2099 年とみなす。 */
st_now:
    lea ST_LINE,%a1
    move.b #'2',(%a1)+
    move.b #'0',(%a1)+
    move.b CAL,%d0
    bsr st_two
    move.b #'-',(%a1)+
    move.b CAL+1,%d0
    bsr st_two
    move.b #'-',(%a1)+
    move.b CAL+2,%d0
    bsr st_two
    move.b #' ',(%a1)+
    moveq #0,%d0
    move.b CAL+3,%d0                /* 曜日。3 文字ずつ */
    move.w %d0,%d1
    add.w %d0,%d0
    add.w %d1,%d0
    lea st_t_days(%pc),%a0
    adda.w %d0,%a0
    move.b (%a0)+,(%a1)+
    move.b (%a0)+,(%a1)+
    move.b (%a0)+,(%a1)+
    move.b #' ',(%a1)+
    move.b CAL+4,%d0
    bsr st_two
    move.b #':',(%a1)+
    move.b CAL+5,%d0
    bsr st_two
    move.b #':',(%a1)+
    move.b CAL+6,%d0
    bsr st_two
    clr.b (%a1)
    lea ST_LINE,%a0
    rts

/* ---- 終わる ---- */
/* SETTING MODE のスイッチが入ったままなら、切るまで待つ（入ったまま起動し直すと、またここへ来る）。 */
st_exit:
    btst #0,DIPSW
    bne reset
    TEXTAT 6,10,ST_WHITE,st_t_off
1:  bsr st_wait
    btst #0,DIPSW
    beq 1b
    bra reset

/* ---- ディップスイッチの表示 ---- */
/* 8 個の今の状態を出す。C か B で戻る。 */
st_dipsw:
    TEXTAT 13,0,ST_YELLOW,st_t_dipsw
    SMALLAT 5,26,ST_WHITE,st_t_back
1:  move.b DIPSW,%d6
    not.b %d6                       /* 0＝入 なので、1＝入 にする */
    moveq #0,%d3                    /* D3＝スイッチの番号−1 */
    lea st_t_sw(%pc),%a2
2:  FIXAT 7,3,%d0
    move.w %d3,%d1
    mulu #3,%d1
    add.w %d1,%d0
    lea ST_LINE,%a1
    move.w %d3,%d1
    addi.b #'1',%d1
    move.b %d1,(%a1)+
    move.b #' ',(%a1)+
    clr.b (%a1)
    moveq #ST_WHITE,%d1
    lea ST_LINE,%a0
    bsr st_put
    movea.l %a2,%a0
    bsr st_put
3:  tst.b (%a2)+                    /* 次の名前へ */
    bne 3b
    lea st_t_on(%pc),%a0
    move.w #ST_RED,%d1
    btst %d3,%d6
    bne 4f
    lea st_t_off3(%pc),%a0
    moveq #ST_WHITE,%d1
4:  bsr st_put
    addq.w #1,%d3
    cmpi.w #8,%d3
    blo 2b
    bsr st_wait
    andi.b #0x60,%d5
    beq 1b
    rts

/* ---- 筐体の設定とゲームの設定を選ぶ ---- */
st_soft:
    lea ST_LINE,%a1                 /* ゲームの名前（設定の見出しの 16 文字） */
    movea.l DIP_PTR,%a2
    moveq #1,%d3
    move.l %a2,%d0
    beq 2f                          /* 設定の無いゲーム */
    btst #0,%d0
    bne 2f                          /* 奇数番地では、時間の欄を 1 語で読めない */
    moveq #15,%d3
1:  move.b (%a2)+,%d0
    bsr st_char
    dbra %d3,1b
    clr.b (%a1)
    lea ST_LINE,%a0
    FIXAT 9,6,%d0
    moveq #ST_WHITE,%d1
    bsr pl_text
    moveq #2,%d3
2:  move.w %d3,-(%sp)
    TEXTAT 13,0,ST_YELLOW,st_t_soft
    TEXTAT 9,3,ST_WHITE,st_t_cabinet
    SMALLAT 5,26,ST_WHITE,st_t_choose
    move.w (%sp)+,%d3
    FIXAT 6,3,%d7
    bsr st_mark
3:  bsr st_wait
    bsr st_updown
    btst #6,%d5
    bne 9f
    btst #4,%d5
    beq 3b
    move.w %d6,-(%sp)
    bsr st_clear
    clr.w ST_PART
    tst.w (%sp)
    bne 4f
    bsr st_cabinet
    bra 5f
4:  bsr st_game
5:  bsr st_clear
    clr.w ST_PART
    move.w (%sp)+,%d6
    bra st_soft
9:  rts
/* 字 D0 を (A1)+ へ。英数字と記号でない番号は空白にする。 */
st_char:
    cmpi.b #0x20,%d0
    blo 1f
    cmpi.b #0x7e,%d0
    bls 2f
1:  moveq #' ',%d0
2:  move.b %d0,(%a1)+
    rts

/* ---- 筐体の設定 ---- */
/* D6＝行。0＝始める時のコイン、1＝コンティニューのコイン、2＝ゲームの選択、3＝強制スタートの秒、4＝デモの音。 */
/* 日本版（region＝0）は、枚数とクレジットの設定が 1 つだけなので、コンティニューの行を出さず、下の行を 3 行ずつ上へ詰める（本物も 1 つだけ）。
   D6 は、コンティニューの行が無い時も、行の種類の番号（0＝枚数、1＝コンティニュー、2＝ゲームの選択、3＝強制スタート、4＝デモの音）のまま持つ。 */
st_cabinet:
    moveq #0,%d6
    clr.w ST_ONE
    tst.b region
    bne 1f
    move.w #3,ST_ONE
1:
    TEXTAT 13,0,ST_YELLOW,st_t_cabinet
    SMALLAT 5,26,ST_WHITE,st_t_change
    lea st_t_coin_rate(%pc),%a0
    tst.w ST_ONE
    bne 1f
    TEXTAT 5,6,ST_WHITE,st_t_continue
    lea st_t_normal(%pc),%a0
1:  FIXAT 5,3,%d0
    move.w #ST_WHITE,%d1
    bsr pl_text
    CABAT 5,9,st_t_select
    CABAT 5,12,st_t_timer
    CABAT 5,15,st_t_demo
    FIXAT 3,3,%d7
    moveq #5,%d3
    tst.w ST_ONE
    beq 1f
    moveq #4,%d3
1:  bsr st_mark
1:  bsr st_cabinet_draw
2:  bsr st_wait
    move.w %d6,-(%sp)
    tst.w ST_ONE                    /* 上下に動かす間だけ、上から数えた番号に直す */
    beq 4f
    tst.w %d6
    beq 4f
    subq.w #1,%d6
4:  bsr st_updown
    tst.w ST_ONE
    beq 4f
    tst.w %d6
    beq 4f
    addq.w #1,%d6
4:  cmp.w (%sp)+,%d6
    beq 3f
    clr.w ST_PART                   /* 行を移ったら、左の値から */
    bra 1b
3:  btst #6,%d5
    bne 9f
    cmpi.w #1,%d6
    bhi 4f
    moveq #0x0c,%d0                 /* 左右：枚数とクレジットのどちらを変えるか */
    and.b %d4,%d0
    beq 4f
    eori.w #1,ST_PART
    bra 1b
4:  moveq #1,%d2
    btst #4,%d4                     /* A：増やす */
    bne 5f
    moveq #-1,%d2
    btst #5,%d4                     /* B：減らす */
    beq 2b
5:  bsr st_cabinet_step
    bra 1b
9:  rts
/* 選んでいる値を D2（1 か −1）だけ動かす。D0・D1・A1 を壊す。 */
st_cabinet_step:
    cmpi.w #2,%d6
    beq 3f
    bhi 4f
    lea ST_CABINET,%a1              /* 枚数とクレジット：1〜9 で回る */
    tst.w %d6
    beq 1f
    addq.l #4,%a1                   /* コンティニューは $D0003E */
1:  adda.w ST_PART,%a1
    move.b (%a1),%d0
    add.b %d2,%d0
    beq 2f
    cmpi.b #9,%d0
    bls st_poke
    moveq #1,%d0
    bra st_poke
2:  moveq #9,%d0
    bra st_poke
3:  lea ST_CABINET+8,%a1            /* ゲームの選択：0＝クレジットがある時だけ、1＝いつでも */
    bra 5f
4:  cmpi.w #3,%d6
    beq 6f
    lea ST_CABINET+12,%a1           /* デモの音：0＝ゲームの設定のとおり、1＝出さない */
5:  tst.b (%a1)
    seq %d0                         /* 0 なら $FF、0 以外なら 0 */
    neg.b %d0
    bra st_poke
6:  move.b ST_CABINET+10,%d0        /* 強制スタート：0（無し）〜59 秒で回る */
    bsr st_from_bcd
    add.w %d2,%d0
    bpl 7f
    moveq #59,%d0
7:  cmpi.w #59,%d0
    bls 8f
    moveq #0,%d0
8:  bsr st_to_bcd
    lea ST_CABINET+10,%a1
    bsr st_poke
    move.b %d0,%d1
    lea ST_CABINET+11,%a1           /* $D00045：1 秒の中のフレーム数−1。いつも 59 */
    moveq #59,%d0
    bsr st_poke
    lea ST_CABINET+9,%a1            /* $D00043：1＝強制スタート無し */
    tst.b %d1
    seq %d0
    neg.b %d0
    bra st_poke
/* 5 行の値を書く。D0〜D2・A0〜A2 を壊す。D3（行の数）は、中で使ってから戻す。 */
st_cabinet_draw:
    move.w %d3,-(%sp)
    lea ST_CABINET,%a1
    FIXAT 19,3,%d0
    move.w %d6,%d3
    bsr st_rate
    tst.w ST_ONE
    bne 1f
    lea ST_CABINET+4,%a1
    FIXAT 19,6,%d0
    move.w %d6,%d3
    subq.w #1,%d3
    bsr st_rate
1:
    lea st_t_credited(%pc),%a0
    tst.b ST_CABINET+8
    beq 1f
    lea st_t_free(%pc),%a0
1:  move.w %d6,%d3
    subq.w #2,%d3
    moveq #0,%d2
    bsr st_color
    FIXAT 19,9,%d0
    sub.w ST_ONE,%d0
    bsr pl_text
    lea st_t_none(%pc),%a0
    tst.b ST_CABINET+9
    bne 2f
    lea ST_LINE,%a1
    move.b ST_CABINET+10,%d0
    bsr st_two
    lea st_t_seconds(%pc),%a0
    bsr st_copy
    clr.b (%a1)
    lea ST_LINE,%a0
2:  move.w %d6,%d3
    subq.w #3,%d3
    moveq #0,%d2
    bsr st_color
    FIXAT 19,12,%d0
    sub.w ST_ONE,%d0
    bsr pl_text
    lea st_t_each(%pc),%a0
    tst.b ST_CABINET+12
    beq 3f
    lea st_t_none(%pc),%a0
3:  move.w %d6,%d3
    subq.w #4,%d3
    moveq #0,%d2
    bsr st_color
    FIXAT 19,15,%d0
    sub.w ST_ONE,%d0
    bsr pl_text
    move.w (%sp)+,%d3
    rts
/* 「1 COIN = 2 CREDITS」の形で書く。A1＝枚数・クレジットの番地、D0＝場所、D3＝0 なら選んでいる行。D0〜D2・A0・A2 を壊す。 */
st_rate:
    movea.l %a1,%a2
    lea ST_LINE,%a0
    clr.b 1(%a0)
    move.b (%a2),%d1
    addi.b #'0',%d1
    move.b %d1,(%a0)
    moveq #0,%d2
    bsr st_color
    bsr st_put
    lea st_t_coins(%pc),%a0
    moveq #ST_WHITE,%d1
    bsr st_put
    lea ST_LINE,%a0
    move.b 1(%a2),%d1
    addi.b #'0',%d1
    move.b %d1,(%a0)
    moveq #1,%d2
    bsr st_color
    bsr st_put
    lea st_t_credits(%pc),%a0
    moveq #ST_WHITE,%d1
    bra st_put

/* ---- ゲームの設定 ---- */
/* 項目と言葉は、カートリッジの設定の欄に入っている（公開資料の形）：
   名前 16 文字、時間 2 つ（分・秒の BCD。$FFFF＝使わない）、回数 2 つ（$FF＝使わない）、選択式 10 個（下位 4 ビット＝選べる数。0＝ここで終わり）。
   続いて 12 文字ずつ、時間と回数は項目の名前、選択式は項目の名前と、選べる言葉が並ぶ。
   値は $D00220 からの 16 バイト（bk_dips）に、時間 4・回数 2・選択式 10 バイトで入っている。 */
st_game:
    movea.l DIP_PTR,%a2
    lea ST_LINE,%a1
    movea.l %a2,%a3
    moveq #15,%d3
1:  move.b (%a3)+,%d0
    bsr st_char
    dbra %d3,1b
    clr.b (%a1)
    lea ST_LINE,%a0
    FIXAT 9,0,%d0
    move.w #ST_YELLOW,%d1
    bsr pl_text
    SMALLAT 5,27,ST_WHITE,st_t_change
    /* 使う項目だけを ST_DIPS に並べる。D3＝数、A3＝項目の種類と数の欄、A2＝名前の番地 */
    lea 16(%a2),%a3
    lea 32(%a2),%a2
    lea ST_DIPS,%a1
    moveq #0,%d3
    moveq #0,%d2                    /* D2＝値の位置。0・2＝時間、4・5＝回数、6〜15＝選択式 */
2:  cmpi.w #4,%d2
    bhs 3f
    cmpi.w #-1,(%a3,%d2.w)
    beq 5f
    moveq #0,%d0                    /* 種類 0＝時間 */
    bra 4f
3:  cmpi.w #6,%d2
    bhs 6f
    cmpi.b #-1,(%a3,%d2.w)
    beq 5f
    move.w %d2,%d0
    subq.w #3,%d0                   /* 種類 1＝残機など（1〜99）、2＝コンティニューの回数など（0〜100） */
4:  move.w %d0,(%a1)+
    move.w %d2,(%a1)+
    move.l %a2,(%a1)+
    lea 12(%a2),%a2
    addq.w #1,%d3
5:  addq.w #1,%d2                   /* 時間は 2 バイトなので、もう 1 つ進める */
    cmpi.w #4,%d2
    bhi 2b
    addq.w #1,%d2
    bra 2b
6:  moveq #15,%d0
    and.b (%a3,%d2.w),%d0
    beq 7f
    move.w #3,(%a1)+                /* 種類 3＝選択式 */
    move.w %d2,(%a1)+
    move.l %a2,(%a1)+
    addq.w #1,%d0
    mulu #12,%d0
    adda.l %d0,%a2
    addq.w #1,%d3
    addq.w #1,%d2
    cmpi.w #16,%d2
    blo 6b
7:  tst.w %d3
    beq 9f                          /* 変えられる項目が無いゲーム */
    moveq #0,%d6
    FIXAT 1,3,%d7
st_game_page:
    moveq #0,%d2                    /* 前のページの字を、空白で消す */
1:  FIXAT 1,3,%d0
    move.w %d2,%d1
    mulu #3,%d1
    add.w %d1,%d0
    moveq #ST_WHITE,%d1
    lea st_t_spaces(%pc),%a0
    move.w %d2,-(%sp)
    bsr pl_text
    move.w (%sp)+,%d2
    addq.w #1,%d2
    cmpi.w #8,%d2
    blo 1b
st_game_draw:
    bsr st_game_items
2:  bsr st_wait
    btst #6,%d5
    bne 9f
    move.w %d6,%d2
    btst #0,%d4                     /* 上下：8 件ごとにページが変わる */
    beq 3f
    tst.w %d6
    beq 2b
    subq.w #1,%d6
    bra 4f
3:  btst #1,%d4
    beq 5f
    addq.w #1,%d6
    cmp.w %d3,%d6
    blo 4f
    move.w %d2,%d6
    bra 2b
4:  clr.w ST_PART
    eor.w %d6,%d2
    andi.w #8,%d2
    bne st_game_page
    bra st_game_draw
5:  bsr st_game_item                /* A3＝選んでいる項目 */
    tst.w (%a3)
    bne 6f
    moveq #0x0c,%d0                 /* 時間だけは、左右で分と秒を選ぶ */
    and.b %d4,%d0
    beq 6f
    eori.w #1,ST_PART
    bra st_game_draw
6:  moveq #1,%d2
    btst #4,%d4
    bne 7f
    moveq #-1,%d2
    btst #5,%d4
    beq 2b
7:  bsr st_game_step
    bra st_game_draw
9:  rts
/* A3 に、D6 番の項目の控えの番地を返す。D0 を壊す。 */
st_game_item:
    move.w %d6,%d0
    lsl.w #3,%d0
    lea ST_DIPS,%a3
    adda.w %d0,%a3
    rts
/* 項目 A3 の値を、D2（1 か −1）だけ動かして保存する。D0〜D2・A0・A1 を壊す。 */
st_game_step:
    move.w %d2,-(%sp)
    bsr bk_dips                     /* A1＝今のゲームの設定。D2 を壊す */
    move.w (%sp)+,%d2
    adda.w 2(%a3),%a1
    moveq #0,%d0
    move.w (%a3),%d1
    beq 4f
    move.b (%a1),%d0
    add.w %d2,%d0
    subq.w #1,%d1
    beq 1f
    subq.w #1,%d1
    beq 2f
    moveq #15,%d1                   /* 選択式：0〜（選べる数−1）で回る */
    movea.l DIP_PTR,%a0
    adda.w 2(%a3),%a0
    and.b 16(%a0),%d1
    subq.w #1,%d1
    moveq #0,%d2
    bra st_wrap
1:  moveq #99,%d1                   /* 残機など：1〜99 */
    moveq #1,%d2
    bra st_wrap
2:  moveq #100,%d1                  /* 回数：0（無し）〜100（無制限） */
    moveq #0,%d2
    bra st_wrap
4:  move.w ST_PART,%d1              /* 時間：分は 0〜29、秒は 0〜59。両方 0 にはしない */
    beq 5f
    addq.l #1,%a1
5:  move.b (%a1),%d0
    bsr st_from_bcd
    add.w %d2,%d0
    moveq #29,%d1
    tst.w ST_PART
    beq 6f
    moveq #59,%d1
6:  tst.w %d0
    bpl 7f
    move.w %d1,%d0
7:  cmp.w %d1,%d0
    bls 8f
    moveq #0,%d0
8:  bsr st_to_bcd
    bsr st_poke
    suba.w ST_PART,%a1
    move.b (%a1),%d0
    or.b 1(%a1),%d0
    bne 9f
    addq.l #1,%a1                   /* 0 分 0 秒になったら、1 秒にする */
    moveq #1,%d0
    bra st_poke
9:  rts
/* D0 が D2〜D1 の範囲を出たら反対の端にして、(A1) へ保存する。 */
st_wrap:
    cmp.w %d2,%d0
    bge 1f
    move.w %d1,%d0
1:  cmp.w %d1,%d0
    ble st_poke
    move.w %d2,%d0
    bra st_poke
/* 今のページの項目（最大 8 件）と、その値・印を書く。D3（件数）・D6・D7 は変えない。 */
st_game_items:
    movem.l %d3/%d6-%d7,-(%sp)
    move.w %d6,%d5                  /* D5＝選んでいる番号 */
    andi.w #-8,%d6                  /* D6＝書いている番号 */
1:  cmp.w 2(%sp),%d6                /* 積んだ D3 の下位の語＝件数 */
    bhs 9f
    bsr st_game_item
    move.w %d6,%d7
    andi.w #7,%d7
    mulu #3,%d7                     /* D7＝行 */
    move.w #0x100+' ',%d0           /* 印 */
    cmp.w %d5,%d6
    bne 2f
    move.w #ST_RED+0x100+'>',%d0
2:  FIXAT 1,3,%d1
    add.w %d7,%d1
    move.w %d1,VADDR
    move.w %d0,VDATA
    addi.w #0x100,%d0
    move.w %d0,VDATA
    movea.l 4(%a3),%a2              /* 名前 12 文字 */
    bsr st_word
    FIXAT 3,3,%d0
    add.w %d7,%d0
    moveq #ST_WHITE,%d1
    bsr pl_text
    bsr st_game_value
    addq.w #1,%d6
    moveq #7,%d0
    and.w %d6,%d0
    bne 1b
9:  movem.l (%sp)+,%d3/%d6-%d7
    rts
/* A2 の 12 文字を ST_LINE に写し、A0 に返す。A2 は 12 進む。D0・D1・A1 を壊す。 */
st_word:
    lea ST_LINE,%a1
    moveq #11,%d1
1:  move.b (%a2)+,%d0
    bsr st_char
    dbra %d1,1b
    clr.b (%a1)
    lea ST_LINE,%a0
    rts
/* 項目 A3 の値を、行 D7 に書く。D5＝選んでいる番号、D6＝この項目の番号。D0〜D4・A0〜A2 を壊す。 */
st_game_value:
    bsr bk_dips
    adda.w 2(%a3),%a1               /* A1＝値の番地 */
    FIXAT 17,3,%d0
    add.w %d7,%d0                   /* D0＝書く場所 */
    move.w %d6,%d3
    sub.w %d5,%d3                   /* D3＝0 なら選んでいる行 */
    move.w (%a3),%d1
    beq 5f
    moveq #0,%d4
    move.b (%a1),%d4
    subq.w #3,%d1
    bne 1f
    movea.l DIP_PTR,%a2             /* 選択式：選べる数以上の値（壊れた保存など）は、0 番として見せる */
    adda.w 2(%a3),%a2
    moveq #15,%d1
    and.b 16(%a2),%d1
    cmp.w %d1,%d4
    blo 7f
    moveq #0,%d4
7:  addq.w #1,%d4                   /* 名前の後ろの、値の番号の言葉 */
    mulu #12,%d4
    movea.l 4(%a3),%a2
    adda.l %d4,%a2
    move.w %d0,%d4
    bsr st_word
    move.w %d4,%d0
    bra 4f
1:  lea st_t_none(%pc),%a0          /* 回数：0＝無し、100＝無制限。残機の 0 と 100 は無い */
    tst.w %d4
    beq 4f
    lea st_t_infinite(%pc),%a0
    cmpi.w #100,%d4
    bhs 4f
    exg %d0,%d4
    bsr st_to_bcd
    lea ST_LINE,%a1
    bsr st_two
    move.b #' ',(%a1)+              /* 「INFINITE」などの残りを消す */
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    clr.b (%a1)
    lea ST_LINE,%a0
    move.w %d4,%d0
4:  moveq #0,%d2
    bsr st_color
    bra pl_text
5:  movea.l %a1,%a2                 /* 時間：「01 MIN 30 SEC」 */
    moveq #0,%d2
    move.b (%a2)+,%d4
    bsr 6f
    lea st_t_min(%pc),%a0
    moveq #ST_WHITE,%d1
    bsr st_put
    moveq #1,%d2
    move.b (%a2),%d4
    bsr 6f
    lea st_t_seconds(%pc),%a0
    moveq #ST_WHITE,%d1
    bra st_put
6:  bsr st_color                    /* BCD の D4 を 2 文字で書く */
    movem.l %d0-%d1,-(%sp)
    lea ST_LINE,%a1
    move.b %d4,%d0
    bsr st_two
    clr.b (%a1)
    movem.l (%sp)+,%d0-%d1
    lea ST_LINE,%a0
    bra st_put

/* ---- 4 桁の番号 ---- */
/* 本物の BIOS で、店が集計用の専用カードに付ける番号。本物と同じ場所に保存する（1 桁に 1 バイト。数は下位 4 ビット）。
   エミュレーターのカードは専用カードではないので、番号を使う所は無い。左右で桁を選び、A・上で足し、B・下で引く。D で保存する。C で戻る。 */
    .equ CODE_NUMBER,0xd001ac
st_code:
    TEXTAT 13,0,ST_YELLOW,st_t_code
    SMALLAT 5,24,ST_WHITE,st_t_change
    SMALLAT 5,26,ST_WHITE,st_t_save
    move.l CODE_NUMBER,%d0
    andi.l #0x0f0f0f0f,%d0
    move.l %d0,ST_EDIT
    lea ST_EDIT,%a2                 /* 9 より大きい値は 0 にする */
    moveq #3,%d2
1:  cmpi.b #9,(%a2)+
    bls 2f
    clr.b -1(%a2)
2:  dbra %d2,1b
3:  moveq #0,%d4                    /* 番号を書く。選んでいる桁は赤 */
    moveq #0,%d3                    /* st_color に、選んでいる行だと伝える */
4:  lea ST_EDIT,%a2
    move.b (%a2,%d4.w),%d0
    addi.b #'0',%d0
    lea ST_LINE,%a0
    move.b %d0,(%a0)
    clr.b 1(%a0)
    move.w %d4,%d2
    bsr st_color
    move.w %d4,%d0                  /* 桁の間は 1 字あける */
    lsl.w #6,%d0
    addi.w #0x7002+15*32+8,%d0
    bsr pl_text
    addq.w #1,%d4
    cmpi.w #4,%d4
    blo 4b
5:  bsr st_wait
    btst #6,%d5
    bne 9f
    tst.b %d5                       /* ビット 7＝D */
    bmi 8f
    moveq #3,%d1                    /* D1＝桁の番号の範囲 */
    moveq #-1,%d0
    btst #2,%d4                     /* 左 */
    bne 6f
    moveq #1,%d0
    btst #3,%d4                     /* 右 */
    beq 7f
6:  add.w ST_PART,%d0
    and.w %d1,%d0                   /* 端を越えたら反対の端へ */
    move.w %d0,ST_PART
    bra 3b
7:  moveq #1,%d2
    moveq #0x11,%d0                 /* A か上 */
    and.b %d4,%d0
    bne 10f
    moveq #9,%d2                    /* 1 引く代わりに 9 足す */
    moveq #0x22,%d0                 /* B か下 */
    and.b %d4,%d0
    beq 5b
10: lea ST_EDIT,%a2
    adda.w ST_PART,%a2
    add.b (%a2),%d2
    cmpi.b #10,%d2
    blo 11f
    subi.b #10,%d2
11: move.b %d2,(%a2)
    TEXTAT 13,14,ST_WHITE,st_t_unsaved
    bra 3b
8:  move.b #0,0x3a001d              /* バックアップ RAM の書き込みを許可する */
    move.l ST_EDIT,CODE_NUMBER
    move.w #-1,CODE_NUMBER+4        /* 本物も、番号の後ろに $FFFF を置く */
    move.b #0,0x3a000d
    TEXTAT 13,14,ST_WHITE,st_t_saved
    bra 5b
9:  rts

/* ---- 日付と時刻 ---- */
/* 上に今の時刻、下に直す値。左右で直す所を選び、A・上で進め、B・下で戻す。D で時計へ書く。C で、書かずに戻る。 */
st_clock:
    TEXTAT 13,0,ST_YELLOW,st_t_clock
    TEXTAT 5,5,ST_WHITE,st_t_current
    TEXTAT 5,11,ST_WHITE,st_t_new
    SMALLAT 5,24,ST_WHITE,st_t_change
    SMALLAT 5,26,ST_WHITE,st_t_set
    bsr calendar
    lea ST_EDIT,%a2                 /* 今の日時から始める。BCD を 2 進数に直す */
    lea CAL,%a0
    moveq #0,%d2
1:  cmpi.w #3,%d2                   /* 曜日は飛ばす */
    beq 2f
    moveq #0,%d0
    move.b (%a0,%d2.w),%d0
    bsr st_from_bcd
    move.b %d0,(%a2)+
2:  addq.w #1,%d2
    cmpi.w #7,%d2
    blo 1b
3:  bsr calendar
    bsr st_now
    FIXAT 5,7,%d0
    moveq #ST_WHITE,%d1
    bsr pl_text
    bsr st_edit_draw
    bsr st_wait
    btst #6,%d5
    bne 9f
    tst.b %d5                       /* ビット 7＝D */
    bmi 7f
    move.w ST_PART,%d0
    btst #2,%d4                     /* 左 */
    beq 4f
    subq.w #1,%d0
    bpl 5f
    moveq #5,%d0
    bra 5f
4:  btst #3,%d4                     /* 右 */
    beq 6f
    addq.w #1,%d0
    cmpi.w #5,%d0
    bls 5f
    moveq #0,%d0
5:  move.w %d0,ST_PART
    bra 3b
6:  moveq #1,%d2
    moveq #0x11,%d0                 /* A か上 */
    and.b %d4,%d0
    bne 8f
    moveq #-1,%d2
    moveq #0x22,%d0                 /* B か下 */
    and.b %d4,%d0
    beq 3b
8:  bsr st_edit_step
    bra 3b
7:  bsr st_edit_set
    bra 3b
9:  rts
/* 選んでいる値を D2 だけ動かし、範囲を出たら反対の端にする。月や年を変えて日が多すぎる時は、その月の最後の日にする。D0・D1・D2・A0・A1 を壊す。 */
st_edit_step:
    move.w ST_PART,%d1
    lea ST_EDIT,%a1
    adda.w %d1,%a1
    moveq #0,%d0
    move.b (%a1),%d0
    add.w %d2,%d0
    move.w %d0,-(%sp)
    bsr st_month_days               /* D0＝その月の日数 */
    move.w %d0,%d2
    move.w (%sp)+,%d0
    lea st_edit_max(%pc),%a0
    adda.w ST_PART,%a0
    moveq #0,%d1
    move.b (%a0),%d1
    cmpi.w #2,ST_PART
    bne 1f
    move.w %d2,%d1
1:  move.b 6(%a0),%d2               /* 下限 */
    ext.w %d2
    cmp.w %d2,%d0
    bge 2f
    move.w %d1,%d0
2:  cmp.w %d1,%d0
    ble 3f
    move.w %d2,%d0
3:  move.b %d0,(%a1)
    bsr st_month_days
    cmp.b ST_EDIT+2,%d0
    bhs 4f
    move.b %d0,ST_EDIT+2
4:  rts
st_edit_max:                        /* 年・月・日・時・分・秒の上限（日は月ごと）と、下限 */
    .byte 99,12,31,23,59,59
    .byte 0,1,1,0,0,0
/* ST_EDIT の年・月の日数を D0 に返す。2000〜2099 年は、4 で割り切れる年がうるう年。D1・A0 を壊す。 */
st_month_days:
    moveq #0,%d1
    move.b ST_EDIT+1,%d1
    lea st_days(%pc),%a0
    moveq #0,%d0
    move.b -1(%a0,%d1.w),%d0
    cmpi.w #2,%d1
    bne 1f
    moveq #3,%d1
    and.b ST_EDIT,%d1
    bne 1f
    addq.w #1,%d0
1:  rts
st_days:
    .byte 31,28,31,30,31,30,31,31,30,31,30,31
/* 直している日時を「2026-12-27 23:16:30」の形で書く。選んでいる値は赤。D0〜D4・A0〜A2 を壊す。 */
st_edit_draw:
    FIXAT 5,13,%d0
    lea st_t_20(%pc),%a0
    moveq #ST_WHITE,%d1
    bsr st_put
    moveq #0,%d4                    /* D4＝何番目の値か */
    moveq #0,%d3                    /* st_color に、選んでいる行だと伝える */
1:  move.w %d0,-(%sp)
    lea ST_EDIT,%a2
    moveq #0,%d0
    move.b (%a2,%d4.w),%d0
    bsr st_to_bcd
    lea ST_LINE,%a1
    bsr st_two
    clr.b (%a1)
    move.w (%sp)+,%d0
    move.w %d4,%d2
    bsr st_color
    lea ST_LINE,%a0
    bsr st_put
    lea ST_LINE,%a0                 /* 後ろの区切り */
    lea st_t_marks(%pc),%a1
    move.b (%a1,%d4.w),(%a0)
    clr.b 1(%a0)
    moveq #ST_WHITE,%d1
    bsr st_put
    addq.w #1,%d4
    cmpi.w #6,%d4
    blo 1b
    rts
/* 直した日時を時計へ書く。曜日は日付から計算する。D0〜D3・A0〜A2 を壊す。 */
st_edit_set:
    lea ST_EDIT,%a2
    lea RTC_BUF,%a1
    moveq #0,%d0
    move.b 5(%a2),%d0               /* 秒 */
    bsr st_to_bcd
    move.b %d0,(%a1)
    move.b 4(%a2),%d0               /* 分 */
    bsr st_to_bcd
    move.b %d0,1(%a1)
    move.b 3(%a2),%d0               /* 時 */
    bsr st_to_bcd
    move.b %d0,2(%a1)
    move.b 2(%a2),%d0               /* 日 */
    bsr st_to_bcd
    move.b %d0,3(%a1)
    move.b (%a2),%d0                /* 年 */
    bsr st_to_bcd
    move.b %d0,5(%a1)
    /* 曜日：2000 年 1 月 1 日（土曜＝6）からの日数を 7 で割った余り。
       日数＝年×365＋過ぎたうるう日＋今年の前の月までの日数＋日−1 */
    moveq #0,%d3
    move.b (%a2),%d3
    move.l %d3,%d0
    mulu #365,%d3
    addq.w #3,%d0                   /* 前の年までのうるう日の数（2000 年を含む） */
    lsr.w #2,%d0
    add.l %d0,%d3
    moveq #0,%d0
    move.b 2(%a2),%d0
    addq.w #5,%d0                   /* 6−1：土曜から数え、1 日を 0 日目にする */
    add.l %d0,%d3
    lea st_days(%pc),%a0
    moveq #0,%d1
    move.b 1(%a2),%d1               /* D1＝月 */
    move.w %d1,%d2
    subq.w #1,%d2
    beq 2f
    subq.w #1,%d2
1:  moveq #0,%d0
    move.b (%a0,%d2.w),%d0
    add.l %d0,%d3
    dbra %d2,1b
    cmpi.w #2,%d1                   /* 3 月から後は、今年のうるう日も足す */
    bls 2f
    moveq #3,%d0
    and.b (%a2),%d0
    bne 2f
    addq.l #1,%d3
2:  divu #7,%d3
    swap %d3                        /* 余り＝曜日 */
    lsl.b #4,%d1
    or.b %d3,%d1
    move.b %d1,4(%a1)               /* 上位＝月（2 進数）、下位＝曜日 */
    bra rtc_write

/* ---- 画面の字 ---- */
st_t_title:
    .asciz "SERVICE MENU"
st_t_dipsw:
    .asciz "DIP SWITCHES"
st_t_soft:
    .asciz "GAME SETTINGS"
st_t_code:
    .asciz "CODE NUMBER"
st_t_save:
    .asciz "D:SAVE"
st_t_saved:                         /* 次の空白と同じ長さにする */
    .asciz "SAVED"
st_t_unsaved:
    .asciz "     "
st_t_clock:
    .asciz "DATE AND TIME"
st_t_exit:
    .asciz "EXIT"
st_t_off:
    .asciz "TURN OFF DIP SWITCH 1 TO EXIT"
st_t_back:
    .asciz "C:BACK"
st_t_choose:
    .asciz "A:SELECT  C:BACK"
st_t_change:
    .asciz "A:+  B:-  LEFT/RIGHT:MOVE  C:BACK"
st_t_set:
    .asciz "D:SET THE CLOCK"
st_t_sw:                            /* スイッチ 1〜8 の名前。長さをそろえる */
    .asciz "SETTING MODE     "
    .asciz "EXTRA CHUTES     "
    .asciz "MAHJONG PANEL    "
    .asciz "LINK ID          "
    .asciz "LINK ID          "
    .asciz "LINK PLAY        "
    .asciz "FREE PLAY        "
    .asciz "FREEZE           "
st_t_on:
    .asciz "ON "
st_t_off3:
    .asciz "OFF"
st_t_cabinet:
    .asciz "CABINET"
st_t_normal:
    .asciz "NEW GAME"
st_t_coin_rate:                     /* 日本版の、枚数とクレジットの行の名前 */
    .asciz "COINS"
st_t_continue:
    .asciz "CONTINUE"
st_t_select:
    .asciz "GAME SELECT"
st_t_timer:
    .asciz "START TIMER"
st_t_demo:
    .asciz "DEMO SOUND"
st_t_coins:
    .asciz " COIN = "
st_t_credits:
    .asciz " CREDIT"
st_t_credited:
    .asciz "WITH CREDITS"
st_t_free:
    .asciz "ANY TIME    "
st_t_each:
    .asciz "GAME SETTING"
st_t_none:
    .asciz "OFF         "
st_t_infinite:
    .asciz "NO LIMIT"
st_t_min:
    .asciz " MIN "
st_t_seconds:
    .asciz " SEC"
    .if .-st_t_seconds-5
    .error "字の長さが違います"
    .endif
st_t_current:
    .asciz "CURRENT TIME"
st_t_new:
    .asciz "NEW TIME"
st_t_20:
    .asciz "20"
st_t_marks:                         /* 年・月・日・時・分・秒の後ろに付ける字 */
    .ascii "-- :: "
st_t_days:
    .ascii "SUNMONTUEWEDTHUFRISAT"
st_t_spaces:
    .asciz "                                     "
    .even
