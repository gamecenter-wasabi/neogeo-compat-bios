/* コインとプレイの集計（MVS 版）。前半は数える処理（起動時・毎フレームの割り込み・ゲームが BIOS を呼んだ時〈CREDIT_DOWN と SYSTEM_RETURN〉に動く）、後半は設定画面の表。boot.s が .include で読み込む。
   表はバックアップ RAM にあり、番地と形は本物と同じ。1 行は 16 バイト：日付（年・月・日・曜日の BCD。月ごとの表では使わない）、4 バイトの数が 3 つ。
     コインの表：+4＝コイン 1、+8＝コイン 2、+12＝サービス
     プレイの表：+4＝始めた回数（コンティニューも含む）、+8＝コンティニューの回数、+12＝遊んだ秒数
   日ごとの表は 36 行を順に使い回し、月ごとの表は 12 行（行＝月−1）。 */
    .equ BK_DATE,0xd00104           /* 最後に起動した日：年・月・日・曜日（BCD） */
    .equ BK_GROW,0xd0011a           /* ゲームごとの、今日の行（1 バイト×8。並びはブロック番号） */
    .equ BK_ROW,0xd00122            /* 筐体の、今日の行 */
    .equ BK_GDAY,0xd08320           /* ゲームの日ごと（$240×8） */
    .equ BK_GMON,0xd09520           /* ゲームの月ごと（$C0×8） */
    .equ BK_GSUM,0xd09b20           /* ゲームの合計（16×8） */
    .equ BK_CDAY,0xd09ba0           /* 筐体のコイン、日ごと。$240 後ろが、プレイの日ごと */
    .equ BK_CMON,0xd0a020           /* 筐体のコイン、月ごと。$C0 後ろが、プレイの月ごと */
    .equ BK_GHOUR,0xd0a1a0          /* ゲームの時間帯ごとの回数（$60×8。1 時間に 4 バイト） */
    .equ BK_ENTRY,0xd00124          /* ゲームの登録表（番号・ブロック番号の 2 語×8） */
    .equ BP_COIN,0x10fb20           /* 今日と今月のコインの行の番地（2 つ） */
    .equ BP_PLAY,0x10fb28           /* プレイの行の番地（5 つ）：筐体の今日・今月、ゲームの今日・今月・合計 */
    .equ BP_HOUR,0x10fb3c           /* ゲームの時間帯の表の番地 */
    .equ PLAY_SEC,0x10fb40          /* まだ表に足していない、遊んだ秒数（4 バイト） */
    .equ PLAY_TICK,0x10fb44         /* 1 秒を数える残りフレーム数（1 語） */
    .equ CLOCK_TICK,0x10fb46        /* 1 分を数える残りフレーム数（1 語） */
    .equ CLOCK_MIN,0x10fb48         /* 今の時刻（0 時からの分。1 語）。起動時の時計から数え続ける */
    .equ PREV_MODE,0x10fdba         /* 前のフレームの PLAYER_MODE の写し（本物と同じ場所） */
    .equ FRAMES_MINUTE,3551         /* 1 分のフレーム数。垂直帰線は 1 秒に約 59.185 回 */

/* 起動時に、時計を読み、ゲームを登録した後で呼ぶ。日付が変わっていれば新しい行を用意し、今日と今月の行の番地を控える。
   D0＝0 なら、今登録したばかりのゲーム（表に前のゲームの数が残っているので消す）。レジスターは全部戻す。 */
book_open:
    movem.l %d0-%d7/%a0-%a3,-(%sp)
    move.b #0,0x3a001d
    move.b CAL+1,%d5                /* D5＝今月の行（月−1）×16 */
    move.b %d5,%d1
    andi.w #15,%d5
    btst #4,%d1                     /* BCD の 10 の位 */
    beq 1f
    addi.w #10,%d5
1:  subq.w #1,%d5
    lsl.w #4,%d5
    move.w BK_DATE,%d6              /* D6＝月が変わったか（0 なら同じ） */
    sub.w CAL,%d6
    move.l BK_DATE,%d1
    move.l CAL,%d2
    eor.l %d2,%d1
    andi.l #0xffffff00,%d1          /* 曜日は比べない */
    beq 5f
    move.l %d2,BK_DATE
    lea BK_ROW,%a1                  /* 筐体の表 */
    bsr book_next
    lea BK_CDAY,%a0
    adda.w %d1,%a0
    bsr book_clear
    lea BK_CDAY+0x240,%a0
    adda.w %d1,%a0
    bsr book_clear
    tst.w %d6
    beq 2f
    lea BK_CMON,%a0
    adda.w %d5,%a0
    bsr book_zero
    lea BK_CMON+0xc0,%a0
    adda.w %d5,%a0
    bsr book_zero
2:  lea BK_ENTRY,%a3                /* 登録してあるゲーム全部の表 */
    moveq #7,%d7
3:  move.w 2(%a3),%d4               /* D4＝ブロック番号 */
    cmpi.w #8,%d4
    bhs 4f
    lea BK_GROW,%a1
    adda.w %d4,%a1
    bsr book_next
    bsr book_game_day
    adda.w %d1,%a0
    bsr book_clear
    tst.w %d6
    beq 4f
    bsr book_game_month
    bsr book_zero
4:  addq.l #4,%a3
    dbra %d7,3b
5:  move.w BK_BLOCK,%d4             /* 今のゲーム */
    andi.w #7,%d4
    tst.b 3(%sp)                    /* 積んだ D0 の下位バイト */
    bne 7f
    bsr book_game_day               /* 新しいゲーム：4 つの表を全部消し、今日の行を 0 番にする */
    move.w #0x240/4-1,%d1
    bsr book_wipe
    bsr book_game_month
    suba.w %d5,%a0
    moveq #0xc0/4-1,%d1
    bsr book_wipe
    bsr book_game_sum
    moveq #3,%d1
    bsr book_wipe
    bsr book_game_hour
    moveq #0x60/4-1,%d1
    bsr book_wipe
    lea BK_GROW,%a0
    clr.b (%a0,%d4.w)
    bsr book_game_day
    bsr book_clear                  /* 月ごとの行は、上で 0 にしたまま */
7:  lea BP_COIN,%a2                 /* 行の番地を控える */
    lea BK_ROW,%a1
    bsr book_row
    lea BK_CDAY,%a0
    adda.w %d1,%a0
    move.l %a0,(%a2)+
    lea BK_CMON,%a0
    adda.w %d5,%a0
    move.l %a0,(%a2)+
    lea BK_CDAY+0x240,%a0
    adda.w %d1,%a0
    move.l %a0,(%a2)+
    lea BK_CMON+0xc0,%a0
    adda.w %d5,%a0
    move.l %a0,(%a2)+
    lea BK_GROW,%a1
    adda.w %d4,%a1
    bsr book_row
    bsr book_game_day
    adda.w %d1,%a0
    move.l %a0,(%a2)+
    bsr book_game_month
    move.l %a0,(%a2)+
    bsr book_game_sum
    move.l %a0,(%a2)+
    bsr book_game_hour
    move.l %a0,(%a2)+
    move.b #0,0x3a000d
    clr.l PLAY_SEC
    move.w #59,PLAY_TICK
    move.b CAL+6,%d0                /* 秒（BCD）。次の分までの残りフレーム数＝（60−秒）×59 */
    bsr st_from_bcd
    moveq #60,%d2
    sub.w %d0,%d2
    mulu #59,%d2
    move.w %d2,CLOCK_TICK
    move.b CAL+4,%d0                /* 時（BCD） */
    bsr st_from_bcd
    mulu #60,%d0
    move.w %d0,%d2
    move.b CAL+5,%d0                /* 分 */
    bsr st_from_bcd
    add.w %d2,%d0
    move.w %d0,CLOCK_MIN
    movem.l (%sp)+,%d0-%d7/%a0-%a3
    rts
/* A1 の行番号を 1 つ進め（0〜35 で回る）、D1 に 16 倍した値を返す。 */
book_next:
    addq.b #1,(%a1)
/* A1 の行番号を、範囲の外なら 0 に直し、D1 に 16 倍した値を返す。 */
book_row:
    moveq #0,%d1
    move.b (%a1),%d1
    cmpi.w #36,%d1
    blo 1f
    moveq #0,%d1
    move.b %d1,(%a1)
1:  lsl.w #4,%d1
    rts
/* A0 の 1 行を、今日の日付（曜日も）と 0 にする。 */
book_clear:
    bsr book_zero
    move.l CAL,(%a0)
    rts
/* A0 の 1 行を 0 にする（月ごとの表。日付は入れない）。 */
book_zero:
    clr.l (%a0)
    clr.l 4(%a0)
    clr.l 8(%a0)
    clr.l 12(%a0)
    rts
/* A0 から（D1＋1）×4 バイトを 0 にする。D1・A0 を壊す。 */
book_wipe:
    clr.l (%a0)+
    dbra %d1,book_wipe
    move.b #0,WD
    rts
/* ブロック D4 のゲームの表の番地を A0 に返す。日ごとの先頭・今月の行（D5 を足した所）・合計・時間帯。D0 を壊す。 */
book_game_day:
    lea BK_GDAY,%a0
    move.w #0x240,%d0
    bra 1f
book_game_month:
    lea BK_GMON,%a0
    adda.w %d5,%a0
    move.w #0xc0,%d0
    bra 1f
book_game_sum:
    lea BK_GSUM,%a0
    moveq #16,%d0
    bra 1f
book_game_hour:
    lea BK_GHOUR,%a0
    moveq #0x60,%d0
1:  mulu %d4,%d0
    adda.w %d0,%a0
    rts

/* コインが 1 枚入った。D1＝0：コイン 1、1：コイン 2、2：サービス。coin_and_start から呼ぶ。D3・A1 を壊す。 */
book_coin:
    move.w %d1,%d3
    addq.w #1,%d3
    lsl.w #2,%d3
    move.b #0,0x3a001d
    movea.l BP_COIN,%a1
    addq.l #1,(%a1,%d3.w)
    movea.l BP_COIN+4,%a1
    addq.l #1,(%a1,%d3.w)
    move.b #0,0x3a000d
    rts
/* ゲームが始まった（コンティニューも）。D1＝0：1P、1：2P。始まる前の状態が 0 でなければ、コンティニューとしても数える。レジスターは全部戻す。 */
book_play:
    movem.l %d0-%d1/%a0-%a1,-(%sp)
    lea PREV_MODE,%a0
    move.b (%a0,%d1.w),%d1          /* D1＝始まる前の状態 */
    move.b #0,0x3a001d
    lea BP_PLAY,%a0
    moveq #4,%d0
1:  movea.l (%a0)+,%a1
    addq.l #1,4(%a1)
    tst.b %d1
    beq 2f
    addq.l #1,8(%a1)
2:  dbra %d0,1b
    moveq #0,%d0                    /* 今の時間帯の回数。続いて BP_HOUR が並んでいる */
    move.w CLOCK_MIN,%d0
    divu #60,%d0
    lsl.w #2,%d0
    movea.l (%a0),%a1
    addq.l #1,(%a1,%d0.w)
    move.b #0,0x3a000d
    movem.l (%sp)+,%d0-%d1/%a0-%a1
    rts
/* 毎フレーム、開始の処理の後に呼ばれる。時刻と、どちらかの人が遊んでいる（PLAYER_MODE＝1）間の秒数を進め、状態の写しを取る。フラグだけを壊す。 */
book_tick:
    subq.w #1,CLOCK_TICK
    bne 1f
    move.w #FRAMES_MINUTE,CLOCK_TICK
    addq.w #1,CLOCK_MIN
    cmpi.w #24*60,CLOCK_MIN
    blo 1f
    clr.w CLOCK_MIN
1:  cmpi.b #1,0x10fdb6
    beq 2f
    cmpi.b #1,0x10fdb7
    bne 3f
2:  subq.w #1,PLAY_TICK
    bne 3f
    move.w #59,PLAY_TICK
    addq.l #1,PLAY_SEC
3:  move.l 0x10fdb6,PREV_MODE
    rts
/* ゲームが処理を返した時に sys_return から呼ばれる。ためた秒数を、5 つのプレイの表に足す。D0・D1・A0・A1 を壊す。 */
book_return:
    move.l PLAY_SEC,%d1
    beq 2f
    clr.l PLAY_SEC
    move.b #0,0x3a001d
    lea BP_PLAY,%a0
    moveq #4,%d0
1:  movea.l (%a0)+,%a1
    add.l %d1,12(%a1)
    dbra %d0,1b
    move.b #0,0x3a000d
2:  rts

/* ---- 設定画面の表 ---- */
    .equ BV_COIN,ST_VARS+0x48       /* 1＝コインの表、0＝プレイの表（1 語） */
    .equ BV_DAY,ST_VARS+0x4a        /* 日ごとの表の先頭（4 バイト） */
    .equ BV_ROW,ST_VARS+0x4e        /* 今日の行（1 語） */
    .equ BV_MONTH,ST_VARS+0x50      /* 月ごとの表の先頭（4 バイト） */
    .equ BV_HOUR,ST_VARS+0x54       /* 時間帯の表。0＝無し（4 バイト） */
    .equ BV_SUM,ST_VARS+0x58        /* 合計の行。0＝12 か月を足す（4 バイト） */
    .equ BV_ADD,ST_VARS+0x5c        /* 12 か月を足す所（12 バイト） */
    .equ BV_LINES,18                /* 1 画面に出す日数。36 日を 2 画面に分ける */
/* どの表を見るかを選ぶ。設定画面のメニューから呼ばれる。 */
st_books:
    TEXTAT 13,0,ST_YELLOW,st_t_books
    lea st_books_list(%pc),%a3
    moveq #3,%d3
    bsr st_list
    SMALLAT 5,26,ST_WHITE,st_t_choose
1:  bsr st_wait
    bsr st_updown
    btst #6,%d5
    bne 9f
    btst #4,%d5
    beq 1b
    move.w %d6,-(%sp)
    bsr st_books_view
    bsr st_clear
    move.w (%sp)+,%d6
    bra st_books
9:  rts
st_books_list:
    .word st_t_bk_coin-st_books_list,st_t_bk_play-st_books_list,st_t_bk_game-st_books_list
/* D6＝0：筐体のコイン、1：筐体のプレイ、2：今のゲーム。左右でページを替え、C で戻る。
   ページ：0＝今日から 18 日、1＝その前の 18 日、2＝月ごとと合計、3＝時間帯ごと（ゲームだけ） */
st_books_view:
    clr.w BV_COIN
    clr.l BV_HOUR
    clr.l BV_SUM
    lea BK_ROW,%a1
    cmpi.w #1,%d6
    beq 1f
    bhi 2f
    move.w #1,BV_COIN
    move.l #BK_CDAY,BV_DAY
    move.l #BK_CMON,BV_MONTH
    bra 3f
1:  move.l #BK_CDAY+0x240,BV_DAY
    move.l #BK_CMON+0xc0,BV_MONTH
    bra 3f
2:  move.w BK_BLOCK,%d4
    andi.w #7,%d4
    moveq #0,%d5
    bsr book_game_day
    move.l %a0,BV_DAY
    bsr book_game_month
    move.l %a0,BV_MONTH
    bsr book_game_sum
    move.l %a0,BV_SUM
    bsr book_game_hour
    move.l %a0,BV_HOUR
    lea BK_GROW,%a1
    adda.w %d4,%a1
3:  moveq #0,%d0
    move.b (%a1),%d0
    cmpi.w #36,%d0
    blo 4f
    moveq #0,%d0
4:  move.w %d0,BV_ROW
    moveq #0,%d6                    /* D6＝ページ */
5:  bsr st_books_page
6:  bsr st_wait
    btst #6,%d5
    bne 9f
    moveq #2,%d3                    /* D3＝最後のページ */
    tst.l BV_HOUR
    beq 7f
    addq.w #1,%d3
7:  btst #3,%d4                     /* 右 */
    beq 8f
    addq.w #1,%d6
    cmp.w %d3,%d6
    bls 5b
    moveq #0,%d6
    bra 5b
8:  btst #2,%d4                     /* 左 */
    beq 6b
    subq.w #1,%d6
    bpl 5b
    move.w %d3,%d6
    bra 5b
9:  rts
/* ページ D6 を書く。D6 以外を壊す。 */
st_books_page:
    bsr st_clear
    lea st_t_bk_coin(%pc),%a0
    tst.w BV_COIN
    bne 1f
    lea st_t_bk_play(%pc),%a0
    tst.l BV_HOUR
    beq 1f
    lea st_t_bk_game(%pc),%a0
    cmpi.w #3,%d6
    bne 1f
    lea st_t_bk_hour(%pc),%a0
1:  FIXAT 13,0,%d0
    move.w #ST_YELLOW,%d1
    bsr pl_text
    SMALLAT 5,26,ST_WHITE,st_t_bk_keys
    cmpi.w #3,%d6
    beq st_books_hours
    lea st_t_bk_head_c(%pc),%a0     /* 見出し */
    tst.w BV_COIN
    bne 2f
    lea st_t_bk_head_p(%pc),%a0
2:  FIXAT 4,4,%d0
    move.w #ST_YELLOW,%d1
    bsr st_small
    FIXAT 4,6,%d7                   /* D7＝書く場所 */
    cmpi.w #2,%d6
    beq st_books_months
    /* 日ごと。新しい日から順に。記録の無い行（日付が 0）は飛ばす */
    move.w BV_ROW,%d5
    tst.w %d6
    beq 3f
    subi.w #BV_LINES,%d5
3:  moveq #BV_LINES-1,%d3
4:  tst.w %d5
    bpl 5f
    addi.w #36,%d5
5:  move.w %d5,%d0
    lsl.w #4,%d0
    movea.l BV_DAY,%a2
    adda.w %d0,%a2
    tst.l (%a2)
    beq 7f
    lea ST_LINE,%a1                 /* 日付「12-27」 */
    move.b 1(%a2),%d0
    bsr st_two
    move.b #'-',(%a1)+
    move.b 2(%a2),%d0
    bsr st_two
    move.w #ST_WHITE,%d4
    cmp.w BV_ROW,%d5
    bne 6f
    move.w #ST_RED,%d4              /* 今日は赤 */
6:  addq.l #4,%a2
    bsr st_books_line
7:  subq.w #1,%d5
    dbra %d3,4b
    rts
/* 月ごと：1 月から 12 月と、合計 */
st_books_months:
    lea BV_ADD,%a0
    clr.l (%a0)+
    clr.l (%a0)+
    clr.l (%a0)
    movea.l BV_MONTH,%a3
    moveq #0,%d3
1:  lea st_t_months(%pc),%a0
    move.w %d3,%d0
    add.w %d0,%d0
    add.w %d3,%d0
    adda.w %d0,%a0
    lea ST_LINE,%a1
    move.b (%a0)+,(%a1)+
    move.b (%a0)+,(%a1)+
    move.b (%a0)+,(%a1)+
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    lea 4(%a3),%a2
    movem.l (%a2),%d0-%d2           /* 合計に足す */
    add.l %d0,BV_ADD
    add.l %d1,BV_ADD+4
    add.l %d2,BV_ADD+8
    moveq #ST_WHITE,%d4
    bsr st_books_line
    lea 16(%a3),%a3
    addq.w #1,%d3
    cmpi.w #12,%d3
    blo 1b
    addq.w #1,%d7
    lea st_t_bk_total(%pc),%a0
    lea ST_LINE,%a1
    bsr st_copy
    lea BV_ADD,%a2
    move.l BV_SUM,%d0               /* ゲームは、消えない合計の行を使う */
    beq 2f
    movea.l %d0,%a2
    addq.l #4,%a2
2:  move.w #ST_RED,%d4
/* 1 行を書く。ST_LINE の先頭 5 文字は書いてあり、A1＝その後ろ、A2＝3 つの数、D4＝色、D7＝場所。D7 を次の行へ進める。
   コインの表は数を 3 つ、プレイの表は回数・コンティニュー・1 回の平均時間（分:秒）を出す。D0〜D2・A0〜A2 を壊す。 */
st_books_line:
    move.l (%a2)+,%d0
    move.l %d0,-(%sp)
    bsr st_number
    move.l (%a2)+,%d0
    bsr st_number
    move.l (%a2),%d0
    move.l (%sp)+,%d1               /* D1＝回数 */
    tst.w BV_COIN
    bne 3f
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    tst.l %d1
    beq 4f                          /* 0 回なら 00:00 */
1:  cmpi.l #0xffff,%d1              /* 割り算の割る数を 1 語に収める */
    bls 2f
    lsr.l #1,%d1
    lsr.l #1,%d0
    bra 1b
2:  divu %d1,%d0
    bvs 5f
    andi.l #0xffff,%d0
    divu #60,%d0                    /* 下位＝分、上位＝秒 */
    cmpi.w #99,%d0
    bls 6f
5:  move.l #59*0x10000+99,%d0       /* 長過ぎる時は 99:59 */
6:  move.l %d0,%d2
    bsr st_to_bcd
    bsr st_two
    move.b #':',(%a1)+
    swap %d2
    move.w %d2,%d0
    bsr st_to_bcd
    bsr st_two
    bra 7f
4:  moveq #0,%d0
    bra 6b
3:  bsr st_number
7:  clr.b (%a1)
    lea ST_LINE,%a0
    move.w %d7,%d0
    move.w %d4,%d1
    bsr st_small
    addq.w #1,%d7
    rts
/* D0（4 バイトの 2 進数）を、右にそろえた 8 文字にして (A1)+ へ書く。999999 より大きい時は 999999。D0〜D2・A0 を壊す。 */
st_number:
    cmpi.l #999999,%d0
    bls 1f
    move.l #999999,%d0
1:  lea 8(%a1),%a0
    moveq #7,%d2
2:  divu #10,%d0                    /* 999999÷10 は 1 語に入らないので、上位と下位に分けて割る */
    bvc 3f
    move.l %d0,%d1
    clr.w %d1
    swap %d1
    divu #10,%d1                    /* D1＝上位の商（下位の語）と余り（上位の語） */
    move.w %d1,-(%sp)
    move.w %d0,%d1                  /* 余り×65536＋元の下位 */
    divu #10,%d1
    move.w (%sp)+,%d0
    swap %d0
    move.w %d1,%d0                  /* D0＝32 ビットの商 */
    swap %d1                        /* D1 の下位＝余り */
    bra 4f
3:  move.l %d0,%d1
    swap %d1
    andi.l #0xffff,%d0
4:  addi.b #'0',%d1
    move.b %d1,-(%a0)
    subq.w #1,%d2
    tst.l %d0
    bne 2b
5:  move.b #' ',-(%a0)              /* 残りを空白にする */
    dbra %d2,5b
    addq.l #8,%a1
    rts
/* 時間帯ごとの回数を、12 時間ずつ 2 列に並べる。 */
st_books_hours:
    movea.l BV_HOUR,%a2
    moveq #0,%d3
1:  lea ST_LINE,%a1
    move.w %d3,%d0
    bsr st_to_bcd
    bsr st_two
    move.b #':',(%a1)+
    move.b #'0',(%a1)+
    move.b #'0',(%a1)+
    move.l (%a2)+,%d0
    bsr st_number
    clr.b (%a1)
    move.w %d3,%d1
    FIXAT 4,2,%d0
    cmpi.w #12,%d3
    blo 2f
    FIXAT 21,2,%d0
    subi.w #12,%d1
2:  add.w %d1,%d0
    add.w %d1,%d0
    lea ST_LINE,%a0
    moveq #ST_WHITE,%d1
    bsr st_small
    addq.w #1,%d3
    cmpi.w #24,%d3
    blo 1b
    rts
st_t_books:
    .asciz "BOOKKEEPING"
st_t_bk_coin:
    .asciz "CABINET COINS"
st_t_bk_play:
    .asciz "CABINET PLAYS"
st_t_bk_game:
    .asciz "THIS GAME"
st_t_bk_hour:
    .asciz "PLAYS BY HOUR"
st_t_bk_keys:
    .asciz "LEFT/RIGHT:PAGE  C:BACK"
st_t_bk_head_c:
    .asciz "DATE   COIN 1  COIN 2 SERVICE"
st_t_bk_head_p:
    .asciz "DATE    PLAYS   CONT. AV.TIME"
st_t_bk_total:
    .asciz "TOTAL"
st_t_months:
    .ascii "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
    .even
