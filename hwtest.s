/* MVS 版の設定画面の、ハードウェアテスト。settings.s のメニューから st_hw を呼ぶ。boot.s が .include で読み込む。
   格子 → 色 → 入力 → 音 → メモリーカード → バックアップ RAM の消去 の順に、スタートで進む。最後の次にメニューへ戻る。格子・色・音・メモリーカードのページは、C でもメニューへ戻る。
   絵は、sfix.sfix の $914〜$91E（board_roms.py が作る。本物の ROM では何も無い番号）を使う。 */
    .equ HW_GRID,0x914              /* 格子の絵：横線と縦線、横線だけ、縦線だけ の 3 枚。色番号 1 で描いてある */
    .equ HW_FILL,0x917              /* 塗りつぶし 8 枚。色番号 3〜10 */
    .equ HW_HOLD,ST_VARS+0xf0       /* スタートや A＋B＋C を押し続けているフレーム数（1 語） */
    .equ HW_LAMP,ST_VARS+0xf2       /* ランプの表示の段階 0〜9（1 語） */
    .equ HW_COUNT,ST_VARS+0xf4      /* 次の段階までのフレーム数（1 語） */
    .equ HW_TONES,ST_VARS+0xf6      /* 0 以外＝sm1.s が動いていて、テストの音を出せる（1 バイト） */
    .equ LAMP_LATCH,0x380031        /* どのランプへ送るかを選ぶ。そのビットを 0 にして 1 に戻すと、LAMP_DATA の値が入る */
    .equ LAMP_DATA,0x380041         /* 送る値。0 と 1 を反対にして書く */
    .equ SOUND_CPU,0x320000         /* 音の CPU への命令 */
    .equ TONE,0x10                  /* sm1.s の命令：$10＝音を全部止める、$11＝左、$12＝右、$13＝中央 */

/* メニューから呼ばれる。格子・色・音・メモリーカードのページは、Z＝1（次へ）か Z＝0（メニューへ）を返す。 */
st_hw:
    bsr hw_grid
    bne 9f
    bsr hw_color
    bne 9f
    bsr hw_input                    /* C の確認もするので、いつも次へ進む（Z は見ない） */
    bsr hw_sound
    bne 9f
    bsr hw_card
    bne 9f
    bsr hw_erase
9:  rts
/* スタートか C が押されるまで待つ。スタートなら Z＝1、C なら Z＝0。D0・D4・D5 を壊す。 */
hw_wait:
    bsr st_wait
    bsr hw_key
    beq hw_wait
    subq.w #1,%d0
    rts
/* このフレームに押された物を D0 に返す。0＝無し、1＝スタート（1P か 2P）、2＝C。フラグも D0 に合わせる。 */
hw_key:
    moveq #5,%d0
    and.b 0x10fedd,%d0
    beq 1f
    moveq #1,%d0
    rts
1:  btst #6,%d5
    beq 2f
    moveq #2,%d0
2:  rts

/* ---- 格子（画面の端とゆがみの確認）---- */
/* 16 ドットごとの線。いちばん左と右の 8 ドットは黄色にする（この部分を表示しないエミュレーターがある）。 */
hw_grid:
    bsr st_clear
    moveq #0,%d3                    /* D3＝列（0〜39） */
1:  move.w %d3,%d0
    lsl.w #5,%d0
    addi.w #0x7002,%d0
    move.w %d0,VADDR
    moveq #0,%d1                    /* D1＝色の組 */
    tst.w %d3
    beq 2f
    cmpi.w #39,%d3
    bne 3f
2:  move.w #ST_YELLOW,%d1
3:  moveq #0,%d2                    /* D2＝行（0〜27） */
4:  moveq #0x20,%d0                 /* 奇数の行の奇数の列は、線の無い所（空白の字） */
    btst #0,%d3
    bne 5f
    move.w #HW_GRID+2,%d0           /* 偶数の列：左の端に縦線 */
    btst #0,%d2
    bne 6f
    move.w #HW_GRID,%d0             /* 偶数の行も重なれば、両方 */
    bra 6f
5:  btst #0,%d2
    bne 6f
    move.w #HW_GRID+1,%d0           /* 偶数の行：上の端に横線 */
6:  or.w %d1,%d0
    move.w %d0,VDATA
    addq.w #1,%d2
    cmpi.w #28,%d2
    blo 4b
    addq.w #1,%d3
    cmpi.w #40,%d3
    blo 1b
    bra hw_wait

/* ---- 色（赤・緑・青・白の 32 段階）---- */
/* 1 色の帯を 32 列で描く。8 列ごとに色の組を変え、組の中の色番号 3〜10 に 8 段階を入れる（4 色 × 4 組＝16 組）。 */
hw_color:
    bsr st_clear
    TEXTAT 16,0,ST_YELLOW,st_t_color
    SMALLAT 4,3,ST_WHITE,st_t_red
    SMALLAT 4,9,ST_WHITE,st_t_green
    SMALLAT 4,15,ST_WHITE,st_t_blue
    SMALLAT 4,21,ST_WHITE,st_t_white
    SMALLAT 4,26,ST_WHITE,st_t_next
    moveq #0,%d3                    /* D3＝段階（0〜31） */
1:  moveq #0,%d6                    /* D6＝帯の番号（0〜3） */
2:  move.w %d6,%d7                  /* D7＝色の組＝帯×4＋段階÷8 */
    lsl.w #2,%d7
    move.w %d3,%d0
    lsr.w #3,%d0
    add.w %d0,%d7
    move.w %d7,%d1                  /* A0＝その色の場所 */
    lsl.w #5,%d1
    moveq #7,%d2                    /* D2＝組の中の番号 */
    and.w %d3,%d2
    move.w %d2,%d0
    add.w %d0,%d0
    add.w %d0,%d1
    lea 0x400006,%a0
    adda.w %d1,%a0
    /* 色の値：5 ビットの上の 4 ビットが 11〜8（赤）・7〜4（緑）・3〜0（青）、いちばん下の 1 ビットが 14・13・12 に入る */
    move.w %d3,%d1
    lsr.w #1,%d1                    /* 青の形で作り、緑・赤へずらす */
    btst #0,%d3
    beq 3f
    ori.w #0x1000,%d1
3:  move.w %d1,%d0                  /* D0＝青 */
    andi.w #0x000f,%d1
    lsl.w #4,%d1                    /* D1＝緑 */
    btst #0,%d3
    beq 4f
    ori.w #0x2000,%d1
4:  movem.l %d2,-(%sp)
    move.w %d1,%d2                  /* D2＝赤 */
    andi.w #0x00f0,%d2
    lsl.w #4,%d2
    btst #0,%d3
    beq 5f
    ori.w #0x4000,%d2
5:  cmpi.w #3,%d6                   /* 帯 0＝赤、1＝緑、2＝青、3＝白（全部） */
    beq 7f
    cmpi.w #2,%d6
    beq 8f
    move.w %d1,%d0
    cmpi.w #1,%d6
    beq 8f
    move.w %d2,%d0
    bra 8f
7:  or.w %d1,%d0
    or.w %d2,%d0
8:  movem.l (%sp)+,%d2
    move.w %d0,(%a0)
    ror.w #4,%d7                    /* 色の組は、タイルの語の上の 4 ビット */
    add.w %d2,%d7
    addi.w #HW_FILL,%d7
    move.w %d3,%d0                  /* 場所：列＝4＋段階、行＝4＋帯×6 から 4 行 */
    lsl.w #5,%d0
    addi.w #0x7002+4*32+4,%d0
    move.w %d6,%d1
    mulu #6,%d1
    add.w %d1,%d0
    move.w %d0,VADDR
    moveq #3,%d1
6:  move.w %d7,VDATA
    dbra %d1,6b
    addq.w #1,%d6
    cmpi.w #4,%d6
    blo 2b
    addq.w #1,%d3
    cmpi.w #32,%d3
    blo 1b
    bra hw_wait

/* ---- 入力とランプ ---- */
/* 押している物に赤い ON を出す。スタートの確認もするので、1 秒間押し続けた時だけ次へ進む。
   看板のランプには、1 秒ほどごとに 00〜99 の同じ数字の並びを送る（LED2 は逆の順。EL は 1 番と 2 番を交互）。 */
hw_input:
    bsr st_clear
    TEXTAT 17,0,ST_YELLOW,st_t_input
    SMALLAT 14,3,ST_YELLOW,st_t_p1
    SMALLAT 19,3,ST_YELLOW,st_t_p2
    SMALLAT 24,5,ST_WHITE,st_t_dip
    SMALLAT 4,26,ST_WHITE,st_t_hold
    lea st_t_inputs(%pc),%a0        /* 左の名前 10 個と、右の名前 7 個 */
    FIXAT 4,5,%d0
    moveq #9,%d3
    bsr hw_names
    FIXAT 24,8,%d0
    moveq #3,%d3
    bsr hw_names
    FIXAT 24,17,%d0
    moveq #2,%d3
    bsr hw_names
    clr.w HW_LAMP
    bsr hw_lamps
1:  bsr st_wait                     /* 前のページから押したままのスタートは、離すまで数えない */
    moveq #5,%d0
    and.b 0x10fedc,%d0
    bne 1b
    clr.w HW_HOLD
2:  bsr st_wait
    move.b 0x10fedc,%d6             /* 1P：ビット 0〜7＝上・下・左・右・A〜D、8＝スタート、9＝セレクト */
    andi.w #3,%d6
    lsl.w #8,%d6
    move.b 0x10fd96,%d6
    FIXAT 14,5,%d0
    moveq #9,%d3
    bsr hw_bits
    move.b 0x10fedc,%d6             /* 2P も同じ並び */
    andi.w #12,%d6
    lsl.w #6,%d6
    move.b 0x10fd9c,%d6
    FIXAT 19,5,%d0
    moveq #9,%d3
    bsr hw_bits
    move.b 0x320001,%d6             /* ビット 0〜2＝コイン 1・コイン 2・サービス（0＝入っている） */
    not.b %d6
    andi.w #7,%d6
    add.w %d6,%d6
    btst #7,TEST_IN                 /* いちばん上はテストボタン（0＝押している） */
    bne 3f
    addq.w #1,%d6
3:  FIXAT 33,8,%d0
    moveq #3,%d3
    bsr hw_bits
    move.b DIPSW,%d6                /* ディップスイッチは、番号の字を、入っている物だけ赤にする（0＝入） */
    moveq #0,%d3
    move.w #32,VSTEP
    move.w #0x7002+28*32+5,VADDR
4:  move.w #'1',%d0
    add.w %d3,%d0
    btst %d3,%d6
    bne 5f
    addi.w #ST_RED,%d0
5:  move.w %d0,VDATA
    addq.w #1,%d3
    cmpi.w #8,%d3
    blo 4b
    move.w #1,VSTEP
    subq.w #1,HW_COUNT              /* ランプを次の段階へ */
    bne 6f
    addq.w #1,HW_LAMP
    cmpi.w #10,HW_LAMP
    blo 7f
    clr.w HW_LAMP
7:  bsr hw_lamps
6:  addq.w #1,HW_HOLD
    moveq #5,%d0
    and.b 0x10fedc,%d0
    bne 8f
    clr.w HW_HOLD
8:  cmpi.w #60,HW_HOLD
    blo 2b
    clr.w HW_LAMP                   /* ランプは 00 に戻して終わる */
/* HW_LAMP の段階の値を、看板のランプへ送って画面にも出す。次の段階までのフレーム数も入れ直す。D0〜D3 を壊す。 */
hw_lamps:
    move.w #64,HW_COUNT
    move.w HW_LAMP,%d3
    moveq #1,%d0                    /* EL：点ける看板の番号 0・1 */
    and.w %d3,%d0
    move.w %d0,%d2
    moveq #3,%d1
    bsr hw_lamp
    FIXAT 33,17,%d0
    addq.w #1,%d2                   /* 画面では 1 から数える */
    move.w %d0,VADDR
    addi.w #'0',%d2
    move.w %d2,VDATA
    move.w %d3,%d2                  /* LED1：上がっていく数字 */
    moveq #4,%d1
    FIXAT 33,19,%d0
    bsr 1f
    moveq #0,%d2                    /* LED2：下がっていく数字（0・9・8…） */
    tst.w %d3
    beq 2f
    moveq #10,%d2
    sub.w %d3,%d2
2:  moveq #5,%d1
    FIXAT 33,21,%d0
/* 数字 D2 を 2 桁並べて、画面の D0 と、LAMP_LATCH のビット D1 のランプへ出す。 */
1:  move.w %d0,VADDR
    move.w #32,VSTEP
    move.w %d2,%d0
    addi.w #'0',%d0
    move.w %d0,VDATA
    nop
    move.w %d0,VDATA
    move.w #1,VSTEP
    move.w %d2,%d0                  /* 1 桁が 4 ビット */
    lsl.w #4,%d0
    or.w %d2,%d0
/* 値 D0 を、LAMP_LATCH のビット D1 のランプへ送る。D0・D1 を壊す。 */
hw_lamp:
    not.b %d0
    move.b #0xff,LAMP_LATCH
    move.b %d0,LAMP_DATA
    moveq #-1,%d0
    bclr %d1,%d0
    move.b %d0,LAMP_LATCH
    bsr 1f
    move.b #0xff,LAMP_LATCH
1:  moveq #15,%d1                   /* ランプの回路が受け取るのを待つ（約 200 サイクル） */
2:  dbra %d1,2b
    rts
/* 名前を 2 行おきに D3＋1 個書く。A0＝名前（続けて並ぶ）、D0＝場所。A0 は次の名前へ進む。D0〜D3 を壊す。 */
hw_names:
    moveq #ST_WHITE,%d1
    bsr st_small                    /* A0 は、終わりの 0 の次まで進む */
    addq.w #2,%d0
    dbra %d3,hw_names
    rts
/* D6 のビット 0 から順に D3＋1 個、2 行おきに ON（赤）か -- を書く。D0＝場所。D0〜D3・D6 を壊す。 */
hw_bits:
    move.w #32,VSTEP
1:  move.w %d0,VADDR
    moveq #'-',%d1
    moveq #'-',%d2
    lsr.w #1,%d6
    bcc 2f
    move.w #ST_RED+'O',%d1
    move.w #ST_RED+'N',%d2
2:  move.w %d1,VDATA
    move.w %d2,VDATA
    addq.w #2,%d0
    dbra %d3,1b
    move.w #1,VSTEP
    rts

/* ---- 音（左・右・中央）---- */
/* 選んでいる間、音の CPU（sm1.s）に 440Hz の音を出させる。 */
st_hw_tones:
    .word st_t_quiet-st_hw_tones,st_t_left-st_hw_tones,st_t_right-st_hw_tones,st_t_center-st_hw_tones
hw_sound:
    bsr st_clear
    TEXTAT 17,0,ST_YELLOW,st_t_sound
    SMALLAT 4,26,ST_WHITE,st_t_next
    tst.b HW_TONES
    bne 3f
    TEXTAT 5,6,ST_WHITE,st_t_no_tones
    bra hw_wait
3:  moveq #0,%d6
    lea st_hw_tones(%pc),%a3
    moveq #4,%d3
    bsr st_list
1:  bsr st_wait
    bsr hw_key                      /* 終わるキーを先に見る。音の CPU へは、1 フレームに 1 つしか命令を送らない（処理の途中で次が届くと、音が残る） */
    bne 2f
    move.w %d6,-(%sp)
    bsr st_updown
    cmp.w (%sp)+,%d6
    beq 1b
    moveq #TONE,%d0                 /* 印が動いた時だけ、音を替える */
    add.w %d6,%d0
    move.b %d0,SOUND_CPU
    bra 1b
2:  move.b #TONE,SOUND_CPU          /* 止めてから、次かメニューへ */
    subq.w #1,%d0
    rts

/* ---- メモリーカード ---- */
/* カードの有無と書き込み禁止を、いつも出す。A で、全部の番地に書けるかを試す。1 バイトずつ、反対の値を書いて元の値へ戻しながら進む。
   元に戻せれば、中のデータは残る。1 つでも違えばそこで止め、残りの場所には書かない。 */
hw_card:
    bsr st_clear
    TEXTAT 14,0,ST_YELLOW,st_t_card
    SMALLAT 4,26,ST_WHITE,st_t_card_keys
    moveq #0,%d6                    /* D6＝前に出した状態（0＝まだ） */
1:  bsr st_wait
    move.b 0x380000,%d3             /* ビット 4・5＝カードが無い、6＝書き込み禁止 */
    andi.w #0x70,%d3
    addq.w #1,%d3                   /* 0 と区別する */
    cmp.w %d3,%d6
    beq 3f
    move.w %d3,%d6
    lea st_t_card_no(%pc),%a0
    moveq #0x30,%d0
    and.w %d6,%d0
    bne 2f
    lea st_t_card_lock(%pc),%a0
    btst #6,%d6
    bne 2f
    lea st_t_card_yes(%pc),%a0
2:  FIXAT 9,6,%d0
    moveq #ST_WHITE,%d1
    bsr pl_text
    lea st_t_card_blank(%pc),%a0    /* 抜き差しや書き込み禁止の状態が変わったら、前の結果を消す */
    FIXAT 9,10,%d0
    bsr pl_text
3:  bsr hw_key
    bne 8f
    cmpi.w #1,%d6                   /* 差してあって、書き込めるカードだけを試す */
    bne 1b
    btst #4,%d5
    beq 1b
    move.b %d0,0x3a0019             /* 通常のデータの読み書きを選ぶ。選ばずに読むと全部 $FF になり、それを元の値として書き戻してカードを消してしまう */
    move.b %d0,0x380011             /* カードのバンク 0 */
    bsr card_unlock
    lea CARD,%a0
    move.w #C_BYTES-1,%d3
    moveq #0,%d2                    /* D2＝1 つでも違えば 0 以外 */
4:  move.w (%a0),%d0                /* 意味があるのは下位の 1 バイトだけ */
    move.w %d0,%d1
    not.w %d1
    move.w %d1,(%a0)
    nop
    move.w (%a0),%d4                /* カードはワードでしか読めない。1 バイトで読むと、いつも $FF になる */
    cmp.b %d4,%d1
    beq 5f
    moveq #1,%d2
5:  move.w %d0,(%a0)                /* 元に戻して、それも読み直す */
    nop
    move.w (%a0),%d4
    cmp.b %d4,%d0
    beq 6f
    moveq #1,%d2
6:  addq.l #2,%a0
    move.b #0,WD
    tst.w %d2
    dbne %d3,4b                     /* 違いがあれば、そこで止める */
    bsr card_lock
    lea st_t_card_ok(%pc),%a0
    moveq #ST_WHITE,%d1
    tst.w %d2
    beq 7f
    lea st_t_card_bad(%pc),%a0
    move.w #ST_RED,%d1
7:  FIXAT 9,10,%d0
    bsr pl_text
    bra 1b
8:  subq.w #1,%d0
    rts

/* ---- バックアップ RAM の消去 ---- */
/* 1P か 2P の A・B・C を 1 秒間いっしょに押すと、設定・集計・全部のゲームの保存を消す。印を消して起動し直せば、backup_check が初めの状態に作り直す。 */
hw_erase:
    bsr st_clear
    TEXTAT 13,0,ST_YELLOW,st_t_erase
    TEXTAT 5,6,ST_WHITE,st_t_erase1
    TEXTAT 5,9,ST_WHITE,st_t_erase2
    TEXTAT 5,14,ST_RED,st_t_erase3
    SMALLAT 4,26,ST_WHITE,st_t_menu
0:  bsr st_wait                     /* 前のページから押したままのボタンで消さないように、A・B・C が全部離れるのを待つ */
    moveq #5,%d0                    /* スタート：消さずにメニューへ */
    and.b 0x10fedd,%d0
    bne 9f
    move.b 0x10fd96,%d0
    or.b 0x10fd9c,%d0
    andi.b #0x70,%d0
    bne 0b
1:  clr.w HW_HOLD
2:  bsr st_wait
    moveq #5,%d0
    and.b 0x10fedd,%d0
    bne 9f
    moveq #0x70,%d0
    and.b 0x10fd96,%d0
    cmpi.b #0x70,%d0
    beq 4f
    moveq #0x70,%d0
    and.b 0x10fd9c,%d0
    cmpi.b #0x70,%d0
    bne 1b
4:  addq.w #1,HW_HOLD
    cmpi.w #60,HW_HOLD
    blo 2b
    move.b #0,0x3a001d
    clr.l 0xd00010                  /* 使用中の印（16 バイト）のうち 4 バイトを消す */
    move.b #0,0x3a000d
    TEXTAT 5,18,ST_WHITE,st_t_erased
    moveq #59,%d3
3:  bsr st_wait
    dbra %d3,3b
    move.l #SERVICE_SIGN,SERVICE    /* 起動し直した後、また設定画面へ来る */
    bra reset
9:  rts

st_t_hw:
    .asciz "HARDWARE TEST"
st_t_color:
    .asciz "COLOR"
st_t_red:
    .asciz "RED"
st_t_green:
    .asciz "GREEN"
st_t_blue:
    .asciz "BLUE"
st_t_white:
    .asciz "WHITE"
st_t_next:
    .asciz "START:NEXT  C:MENU"
st_t_menu:
    .asciz "START:MENU"
st_t_hold:
    .asciz "HOLD START:NEXT"
st_t_input:
    .asciz "INPUT"
st_t_p1:
    .asciz "1P"
st_t_p2:
    .asciz "2P"
st_t_dip:
    .asciz "DIP"
st_t_inputs:                        /* hw_input が、続けて 3 回に分けて書く */
    .asciz "UP"
    .asciz "DOWN"
    .asciz "LEFT"
    .asciz "RIGHT"
    .asciz "A"
    .asciz "B"
    .asciz "C"
    .asciz "D"
    .asciz "START"
    .asciz "SELECT"
    .asciz "TEST"
    .asciz "COIN 1"
    .asciz "COIN 2"
    .asciz "SERVICE"
    .asciz "EL PANEL"
    .asciz "LED 1"
    .asciz "LED 2"
st_t_sound:
    .asciz "SOUND"
st_t_no_tones:
    .asciz "NO SOUND ROM ON THIS BOARD"
st_t_quiet:
    .asciz "OFF"
st_t_left:
    .asciz "LEFT"
st_t_right:
    .asciz "RIGHT"
st_t_center:
    .asciz "CENTER"
st_t_card:
    .asciz "MEMORY CARD"
st_t_card_keys:
    .asciz "A:TEST  START:NEXT  C:MENU"
st_t_card_no:                       /* 状態の 3 つと、結果の 3 つは、それぞれ同じ長さにする */
    .asciz "NO CARD        "
st_t_card_yes:
    .asciz "CARD INSERTED  "
st_t_card_lock:
    .asciz "WRITE PROTECTED"
st_t_card_ok:
    .asciz "TEST OK   "
st_t_card_bad:
    .asciz "TEST ERROR"
st_t_card_blank:
    .asciz "          "
st_t_erase:
    .asciz "BACKUP MEMORY"
st_t_erase1:
    .asciz "ERASE ALL GAME SAVES,"
st_t_erase2:
    .asciz "SETTINGS AND BOOKKEEPING"
st_t_erase3:
    .asciz "HOLD A+B+C TO ERASE"
st_t_erased:
    .asciz "ERASED"
    .even
