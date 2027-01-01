/* ゲーム中のメモリーカード（CD 版は内蔵バックアップ RAM）の確認・案内の画面。
   AES 版は aes.s、MVS 版は card_ask_mvs.s、CD 版は card_ask_cd.s が .include で読み込む。
   MVS 版（CE_ARCADE を決めてある時）の違いは 3 つで、どれも本物と同じ：初期化は聞かずに行う。15 秒で自動的に終わる。
   画面の控えは、BIOS の変数を避けて、見える 28 行だけを 2 か所に分けて置く。
   CD 版（CE_CD を決めてある時）の違い：字は、ゲームの FIX の絵と入れ替えて使い、終わったら戻す（card_ask_cd.s）。画面の全体を黒い空白で覆う。
   内蔵の RAM は差し替えられないので、替えられていないかは調べない。
   ゲームは、カードの処理（CARD）が失敗した後に CARD_ERROR（$C0046E）を呼ぶ。失敗の種類と命令に応じて、
   案内を出す・初期化するかを聞く・消すデータを選んでもらう、のどれかを行う。どの組み合わせで何をするかは本物と同じ。
   ゲームの途中で出すので、ゲーム用の RAM（$100000〜$10F2FF）は、保存するデータを読む以外には触らない。
   画面を出す間は、FIX の表（MVS 版は見える所だけ）と、使う色を保存しておき、終わったら戻す。スプライトはそのまま見えている。
   割り込みは、1 フレーム待つ間（ce_wait）だけ受け付ける。ゲームのタイマー割り込みの処理が VRAM の番地を変えて、
   保存や表示が崩れるのを防ぐため。 */
    .ifdef CE_ARCADE
    .equ CE_FIX,0x10f300            /* FIX の表の控え。1 列 28 語。初めの 36 列は $10F300〜$10FADF */
    .equ CE_FIX_END,0x10fae0
    .equ CE_FIX2,0x10fb80           /* 残りの 4 列は $10FB80〜$10FC5F。間の $10FB00〜は、クレジットなどの変数がある */
    .equ CE_LINE,0x10fb60           /* 1 行を組み立てる場所（29 バイト） */
    .equ CE_VARS,0x10fcc0           /* この画面だけの作業用。$10FCF1 まで */
    .equ CE_TIME,CE_VARS+48         /* 自動的に終わるまでの残りフレーム数 */
    .equ CE_SECONDS,900             /* その初めの値。約 15 秒（本物と同じ） */
    .else
    .ifdef CE_CD
    .equ CE_FIX,LD_MAP              /* FIX の表の控え。ローディング画面と同じ場所（$110804〜$111203）。2 つの画面が同時に出る事は無い。本物もここに置く */
    .equ CE_WORDS,1280              /* 40 列 × 32 行 */
    .equ CE_VARS,0x10fb80           /* この画面だけの作業用。$10FBE3 まで */
    .equ CE_LINE,CE_VARS+64         /* 1 行を組み立てる場所（29 バイト） */
    .equ CE_UP,CE_VARS+48           /* UPLOAD の引数の控え（14 バイト。card_ask_cd.s が使う） */
    .equ CE_SP,CE_VARS+96           /* ゲームのスタックの番地の控え */
    .equ CE_STACK,SECBUF+2048       /* この画面の間に使うスタック。CD から読んだセクターを置く所（2 KB）で、この間は使わない */
    .else
    .equ CE_FIX,0x10f300            /* FIX の表の控え。1,280 語（$10F300〜$10FCFF）。ゲームのスタックの上端より上。BIOS の起動の処理もスタックなどに使うが、ゲーム中は空いている */
    .equ CE_WORDS,1280              /* 40 列 × 32 行 */
    .equ CE_VARS,0x10fd00           /* この画面だけの作業用。$10FD7F まで */
    .equ CE_LINE,CE_VARS+64         /* 1 行を組み立てる場所。ゲームの番号など 8 文字・題名 20 文字・終わりの 0 */
    .endif
    .endif
    .equ CE_PAL,CE_VARS             /* 色の控え。2 語 × 2 組 */
    .equ CE_MODE,CE_VARS+8          /* SYSMODE の控え */
    .equ CE_CMD,CE_VARS+9           /* ゲームが決めた命令の控え */
    .equ CE_PTR,CE_VARS+10          /* 同じく、データの番地・大きさ・ゲームの番号・保存の番号 */
    .equ CE_SIZE,CE_VARS+14
    .equ CE_GAME,CE_VARS+16
    .equ CE_SUB,CE_VARS+18
    .equ CE_TITLE,CE_VARS+20        /* 読んだ題名（20 文字） */
    .equ CE_PICK,CE_VARS+40         /* 選んだデータの、ゲームの番号（2 バイト）と保存の番号（1 バイト） */
    .equ CE_PREV,CE_VARS+43         /* 前のフレームに押されていたボタン（1P と 2P を合わせた物） */
    .equ CE_SUM,CE_VARS+44          /* カード全体の合計（4 バイト）。画面を出している間に、別のカードへ替えられていないかを調べる */
    .equ CE_RED,0x1000              /* FIX の色の組 1＝赤 */
    .ifdef CE_CD
    .equ CE_ICON,0x107f             /* 赤い右向きの三角。card_ask_cd.s がタイル $7F へ入れる */
    .equ CE_BLANK,0x1ff             /* 黒い空白のタイル。同じく card_ask_cd.s が入れる */
    .else
    .equ CE_ICON,0x1111             /* 赤い右向きの三角（上半分） */
    .equ CE_BLANK,MM_BLANK          /* 印を消す時の空白 */
    .endif
    .equ CE_LIMIT,7500              /* 1 フレーム待つ時の上限。約 2 フレーム分（1 回は約 50 サイクル、1 フレームは約 20 万サイクル） */
    .ifndef CE_CD
    .macro CE_CARD                  /* カードの処理（card）を呼ぶ。CD 版は、割り込みを受け付けながら行う処理（ce_card）にする */
    bsr card
    .endm
    .macro CE_CARD_END              /* 同じ事をして、呼び出し元へ戻る */
    bra card
    .endm
    .endif

/* ゲームが呼ぶ（CARD_ERROR）。C_ANS＝失敗の種類、C_CMD＝失敗した命令。後始末をして、保存が出来た時だけ C_ANS を 0 にする。
   何もしない組み合わせでは、C_ANS も C_CMD も変えずに戻る。汎用レジスターは全部戻し、割り込みの受け付け方も呼ばれた時と同じにする。 */
aes_card_error:
ce_card_error:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    moveq #0,%d0
    move.b C_ANS,%d0
    subi.b #0x81,%d0                /* $81〜$85 だけを扱う。成功（0）とカードなし（$80）は、引くと 5 以上になる */
    cmpi.b #5,%d0
    bhs 9f
    lsl.w #3,%d0
    moveq #7,%d1
    and.b C_CMD,%d1
    or.b %d1,%d0
    move.b ce_table(%pc,%d0.w),%d0
    bmi 9f
    .ifdef CE_ARCADE
    cmpi.b #3,%d0
    beq ce_auto
ce_show:                            /* D0＝表の値。画面を出す */
    .endif
    .ifdef CE_CD
    /* CD の読み込みや転送の途中では、画面を出さずに失敗のまま戻る。下で使うスタックは、読んだセクターが DMA で書き込まれる場所にあり、
       字の絵を取っておく場所も、ローディング画面が使っているため。判定の途中で読み込みが始まらないように、割り込みを止めてから見る。
       CD_LEFT（残りのセクター数）も見るのは、ゲームが自分で読み込む時は、ほかのフラグが全部 0 の事があるため。 */
    move.w %sr,-(%sp)
    move.w #0x2700,%sr
    move.b CD_BUSY,%d1
    or.b CD_LOAD,%d1
    or.b UP_BUSY,%d1
    or.b LOADING,%d1
    or.b LD_ON,%d1
    bne 1f
    tst.w CD_LEFT
    beq 2f
1:  move.w (%sp)+,%sr
    bra 9f
2:
    .else
    move.w %sr,-(%sp)
    move.w #0x2700,%sr
    .endif
    .ifdef CE_CD
    move.l %sp,CE_SP                /* ゲームのスタックを本物より深く使わない。スタックのすぐ下に、ゲームのデータがあるかもしれないため */
    lea CE_STACK,%sp
    .endif
    ext.w %d0
    move.w %d0,-(%sp)
    bsr ce_open
    move.w (%sp)+,%d0
    add.w %d0,%d0
    move.w ce_jobs(%pc,%d0.w),%d0
    jsr ce_jobs(%pc,%d0.w)
    bsr ce_close
    .ifdef CE_CD
    movea.l CE_SP,%sp
    .endif
    move.w (%sp)+,%sr
    tst.b SYSMODE                   /* 本物と同じく、画面を出した後は Z=0・N=1 で戻る（ビット 7 は、ゲームが垂直帰線を受け持つ印） */
9:  movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
/* 行＝失敗の種類、列＝命令 0〜7。0＝データが無い、1＝壊れている、2＝書き込み禁止、3＝初期化するかを聞く、4＝消すデータを選ぶ、-1＝何もしない。 */
ce_table:
    .byte -1,-1, 0, 3,-1,-1, 3, 0   /* $81 未初期化 */
    .byte -1,-1,-1,-1,-1,-1,-1,-1   /* $82 データが無い */
    .byte -1,-1, 1, 3,-1,-1,-1,-1   /* $83 管理用の表が壊れている */
    .byte -1,-1,-1, 4,-1,-1,-1,-1   /* $84 容量が足りない */
    .byte  2,-1, 0, 2, 2,-1, 2, 0   /* $85 書き込めない */
ce_jobs:
    .word ce_nodata-ce_jobs,ce_broken-ce_jobs,ce_protected-ce_jobs,ce_format-ce_jobs,ce_full-ce_jobs

    .ifdef CE_ARCADE
/* 聞かずに初期化して、失敗した命令をやり直す。成功すれば画面は出ない。処理の途中は CARD_BUSY を立て、テストボタンで打ち切られないようにする。 */
ce_auto:
    move.b C_CMD,%d2
    move.b #1,CARD_BUSY
    clr.b C_CMD                     /* 命令 0：初期化 */
    bsr card
    move.b %d2,C_CMD
    tst.b C_ANS
    bne 1f
    bsr card                        /* C_PTR などはゲームが決めた値のまま */
    clr.b CARD_BUSY
    bra 9b
1:  clr.b CARD_BUSY
    moveq #3,%d0                    /* 初期化に失敗した。案内を出す */
    bra ce_show
    .endif

    .ifdef CE_ARCADE
/* FIX の表の見える所（40 列 × 28 行）を、1 語ずつ順に処理する繰り返し。この 2 つの間に、1 語分の処理を書く。
   A1＝VDATA。A0 が控えの前半の終わりまで来たら、後半の場所へ移す。D1＝書く番地（上位）と残りの行（下位）。 */
    .macro CE_COLUMNS
    move.w #1,VSTEP
    lea VDATA,%a1
    move.w #0x7002,%d1
101:
    move.w %d1,VADDR
    move.b %d1,WD
    swap %d1
    move.w #27,%d1
102:
    .endm
    .macro CE_COLUMNS_END
    dbra %d1,102b
    cmpa.l #CE_FIX_END,%a0
    bne 103f
    lea CE_FIX2,%a0
103:
    swap %d1
    addi.w #32,%d1
    cmpi.w #0x7502,%d1
    bne 101b
    .endm
    .endif

/* 画面を出す準備。割り込みを止めた状態で呼ぶ。D0・D1・A0・A1 を壊す。 */
ce_open:
    move.b SYSMODE,CE_MODE
    bclr #7,SYSMODE                 /* 垂直帰線の割り込みを BIOS が受け持つ。ゲームの処理は進まない */
    move.l #MESS_BASE,MESS_POINT    /* ゲームが書きかけた表示の命令は捨てる（本物と同じ） */
    clr.b MESS_BUSY
    .ifdef CE_ARCADE
    move.w #CE_SECONDS,CE_TIME
    lea CE_FIX,%a0
    CE_COLUMNS
    move.w (%a1),%d0                /* 読んでも番地は進まないので、同じ値を書いて進める */
    move.w %d0,(%a1)
    move.w %d0,(%a0)+
    CE_COLUMNS_END
    .else
    move.w #1,VSTEP
    move.w #0x7000,VADDR
    lea VDATA,%a1
    lea CE_FIX,%a0
    moveq #CE_WORDS/32-1,%d1        /* 1 列 32 語ずつ */
1:  move.b %d0,WD
    swap %d1
    move.w #31,%d1
2:  move.w (%a1),%d0                /* 読んでも番地は進まないので、同じ値を書いて進める */
    move.w %d0,(%a1)
    move.w %d0,(%a0)+
    dbra %d1,2b
    swap %d1
    dbra %d1,1b
    .endif
    bsr ce_pads                     /* 画面を出す前から押しているボタンは、押した事にしない */
    move.b %d0,CE_PREV
    move.l 0x400000+2,CE_PAL        /* 色の組 0 と 1 の、1 番と 2 番の色だけを使う */
    move.l 0x400000+1*32+2,CE_PAL+4
    move.l #0x0fff0000,0x400000+2   /* 組 0：白い字と黒い影 */
    move.l #0x0f000000,0x400000+1*32+2      /* 組 1：赤い字と黒い影 */
    .ifdef CE_CD
    bra ce_font_in                  /* 自作の字を入れて、画面を消して戻る（card_ask_cd.s） */
    .endif
/* FIX の表を全部空白にする。D0・D1・A1 を壊す（MVS 版は A0 も）。 */
ce_clear:
    .ifdef CE_ARCADE
    move.w #0x20,%d0
    CE_COLUMNS
    move.w %d0,(%a1)
    CE_COLUMNS_END
    .else
    move.w #1,VSTEP
    move.w #0x7000,VADDR
    lea VDATA,%a1
    .ifdef CE_CD
    move.w #CE_BLANK,%d0
    .else
    moveq #0x20,%d0
    .endif
    move.w #CE_WORDS-1,%d1
1:  move.b %d0,WD
    move.w %d0,(%a1)
    dbra %d1,1b
    .endif
    rts

/* 画面を元に戻す。D0・D1・A0・A1 を壊す（CD 版は D2・D3・A2〜A4 も）。 */
ce_close:
    .ifdef CE_CD
    bsr ce_clear                    /* 字を消してから、ゲームの FIX の絵に戻す */
    bsr ce_font_out
    .endif
    .ifdef CE_ARCADE
    lea CE_FIX,%a0
    CE_COLUMNS
    move.w (%a0)+,(%a1)
    CE_COLUMNS_END
    .else
    move.w #1,VSTEP
    move.w #0x7000,VADDR
    lea VDATA,%a1
    lea CE_FIX,%a0
    move.w #CE_WORDS-1,%d1
1:  move.b %d0,WD
    move.w (%a0)+,(%a1)
    dbra %d1,1b
    .endif
    .ifdef CE_CD
    bsr ce_font_last                /* 空白に使ったタイルも戻す */
    .endif
    move.l CE_PAL,0x400000+2
    move.l CE_PAL+4,0x400000+1*32+2
    move.l #MESS_BASE,MESS_POINT
    clr.b MESS_BUSY
    .ifdef CE_CD
    move.w #0x2000,%sr              /* 止めていた間に来た垂直帰線を、BIOS が受け持っている間に済ませる。 */
    nop                             /* 済ませないと、ゲームへ戻る前に、ゲームの垂直帰線の処理が動く */
    move.w #0x2700,%sr
    .endif
    move.b CE_MODE,SYSMODE
    rts

/* 1P と 2P の、今押されているボタンと方向を合わせて D0 に返す。ビット 0〜3＝上・下・左・右、4〜7＝A・B・C・D。押していれば 1。 */
ce_pads:
    .ifdef CE_ARCADE
    move.b #0x1b,PORT_OUT           /* パドルのある筐体で、十字キーとボタンを読む（sys_io と同じ） */
    cmpi.b #PAD_MAHJONG,0x10fd94
    bne 1f
    move.b 0x340000,%d0             /* 1P が麻雀パネルの時は、sys_io が十字キーとボタンの形に直した値を使う：A〜D＝ボタン、E〜H＝上下左右 */
    move.b #0,PORT_OUT
    not.b %d0
    or.b 0x10fee9,%d0
    rts
1:
    .endif
    .ifdef CE_CD
    move.b #0x1b,PAD_OUT            /* ふつうの十字キーとボタンを読む（理由は pads.s の read_pads） */
    .endif
    move.b 0x300000,%d0             /* 入力の回路は、押している間が 0 */
    and.b 0x340000,%d0
    .ifdef CE_ARCADE
    move.b #0,PORT_OUT
    .endif
    .ifdef CE_CD
    move.b #0,PAD_OUT
    .endif
    not.b %d0
    rts
/* 1 フレーム待って、入力を返す。D4＝方向（押した瞬間と連射。ビット 0〜3＝上・下・左・右）、D5＝ボタン（押した瞬間。ビット 4〜7＝A・B・C・D）。
   どちらも、ほかのビットには意味が無い。ほかのレジスターは戻す。割り込みは、この中だけで受け付け、止めて戻る。
   ゲームの垂直帰線の処理が BIOS の処理を呼ばない時も止まらないように、待つ長さに上限を付ける。
   押した瞬間は、BIOS の入力の値を使わず、ここで前のフレームと比べて決める。ゲームが入力の処理を余分に呼んでいると、BIOS の値では消えてしまうため。 */
ce_wait:
    movem.l %d0-%d1,-(%sp)
    moveq #0,%d4
    move.b #1,VBL_WAIT
    move.w #CE_LIMIT,%d1
    move.w #0x2000,%sr
1:  tst.b VBL_WAIT
    beq 2f
    move.b %d0,WD
    dbra %d1,1b
    bra 3f                          /* 上限まで待った時は、BIOS の入力の値が古いので、連射は使わない */
2:  move.w #0x2700,%sr
    move.b 0x10fd97,%d1             /* 連射だけを取り出す：BIOS の「押した瞬間と連射」から、押した瞬間を除く */
    or.b 0x10fd9d,%d1
    not.b %d1
    move.b 0x10fd98,%d4
    or.b 0x10fd9e,%d4
    and.b %d1,%d4
3:  move.w #0x2700,%sr
    bsr ce_pads
    move.b CE_PREV,%d5
    move.b %d0,CE_PREV
    not.b %d5
    and.b %d0,%d5
    or.b %d5,%d4
    .ifdef CE_ARCADE
    subq.w #1,CE_TIME               /* 時間が来たら、B だけが押された事にする。案内は終わり、確認は「いいえ」、一覧は「やめる」になる */
    bhi 4f
    clr.w CE_TIME                   /* 次に待つ時も、すぐに同じ結果にする */
    moveq #0,%d4
    moveq #0x20,%d5
4:
    .endif
    movem.l (%sp)+,%d0-%d1
    rts
/* A（はい）か B（いいえ）を待つ。A だけなら Z=0。同時に押した時は、データを消さないように B を優先する。D4・D5 を壊す。
   CD 版は、まず A と B の両方が離されるまで待つ。画面を出すまでに時間がかかり（字の入れ替え）、その間にゲームのつもりで押した A で、
   見ていない確認に「はい」と答えた事になって、データが消えるのを防ぐため。 */
ce_yes:
    .ifdef CE_CD
1:  bsr ce_wait
    move.b CE_PREV,%d5              /* 今、押されているボタン */
    andi.b #0x30,%d5
    bne 1b
    .endif
2:  bsr ce_wait
    andi.b #0x30,%d5
    beq 2b
    eori.b #0x20,%d5
    btst #5,%d5
    rts

/* 案内だけの画面。A0 の文を出し、どれかのボタンが押されるまで待つ。C_ANS は変えない。 */
ce_nodata:
    lea ce_t_nodata(%pc),%a0
    bra ce_notice
ce_broken:
    lea mm_t_broken(%pc),%a0
    bra ce_notice
ce_protected:
    lea mm_t_protected(%pc),%a0
ce_notice:
    .ifdef CE_ARCADE
    move.l %a0,-(%sp)
    bsr ce_clear
    movea.l (%sp)+,%a0
    move.w #CE_SECONDS,CE_TIME
    .else
    bsr ce_clear
    .endif
    FIXAT 6,11,%d0
    moveq #0,%d1
    bsr pl_text
    TEXTAT 6,14,0,mm_t_any
1:  bsr ce_wait
    andi.b #0xf0,%d5
    beq 1b
    rts

    .ifndef CE_CD                   /* 内蔵の RAM は差し替えられないので、CD 版では使わない */
/* カード全体の合計を D0 に求める。値だけでなく、順番の違いでも変わるように、1 バイトごとにビットを回して足す。ほかのレジスターは戻す。 */
ce_sum:
    movem.l %d1-%d2/%a0,-(%sp)
    lea CARD,%a0
    moveq #0,%d0
    moveq #0,%d1
    move.w #C_BYTES-1,%d2
1:  move.w (%a0)+,%d1
    andi.w #0xff,%d1                /* 上位のバイトには意味が無い */
    rol.l #1,%d0
    add.l %d1,%d0
    dbra %d2,1b
    movem.l (%sp)+,%d1-%d2/%a0
    rts
/* CE_SUM を求めた時と同じカードなら Z=1。D0 を壊す。 */
ce_same:
    bsr ce_sum
    cmp.l CE_SUM,%d0
    rts
    .endif

    .ifdef CE_ARCADE
ce_format:                          /* 聞かずに行った初期化（ce_auto）の失敗 */
    .else
/* 初期化するかを聞き、「はい」なら初期化して、失敗した保存をやり直す。「いいえ」なら何もしない（C_ANS は失敗のまま）。 */
ce_format:
    bsr ce_clear
    lea ce_t_new(%pc),%a0
    cmpi.b #0x83,C_ANS
    bne 1f
    lea mm_t_broken(%pc),%a0
1:  FIXAT 6,8,%d0
    moveq #0,%d1
    bsr pl_text
    TEXTAT 6,11,0,mm_t_format1
    TEXTAT 6,14,CE_RED,mm_t_format2
    TEXTAT 6,19,0,mm_t_yesno
    .ifdef CE_CD
    bsr ce_yes
    bne 2f                          /* 「はい」：下の初期化へ */
    rts
    .else
    bsr ce_sum
    move.l %d0,CE_SUM
    bsr ce_yes
    beq 9f
    bsr ce_same
    beq 2f
    bsr card                        /* 聞いている間に別のカードへ替えられた：初期化せずに、失敗した命令をそのカードでやり直す */
    cmpi.b #0x81,C_ANS
    beq ce_format                   /* そのカードも初期化が要るなら、もう一度聞く */
    cmpi.b #0x83,C_ANS
    beq ce_format
9:  rts
    .endif
2:  move.b C_CMD,CE_CMD
    clr.b C_CMD                     /* 命令 0：初期化 */
    CE_CARD
    move.b CE_CMD,C_CMD
    tst.b C_ANS
    bne 3f
    CE_CARD_END                     /* 失敗した命令をやり直す。C_PTR などはゲームが決めた値のまま */
    .endif
3:  lea ce_t_failed(%pc),%a0
    bra ce_notice

/* 容量が足りない時。消すデータを選んでもらい、消した後に保存をやり直す。まだ足りなければ繰り返す。
   B でやめると、C_ANS は $84 のまま。
   D3＝データの件数、D6＝選んでいる番号。 */
ce_full:
    cmpi.w #C_BYTES-C_FIRST*64,C_SIZE       /* 全部消しても入らない大きさなら、消させない */
    bls 1f
    lea mm_t_full(%pc),%a0
    bra ce_notice
1:  move.b C_CMD,CE_CMD
    move.l C_PTR,CE_PTR
    move.w C_SIZE,CE_SIZE
    move.w C_GAME,CE_GAME
    move.b C_SUB,CE_SUB
    moveq #0,%d6
ce_reload:
    .ifdef CE_ARCADE
    move.w #CE_SECONDS,CE_TIME
    .endif
    moveq #0,%d3                    /* 件数を数える */
1:  move.w %d3,%d0
    bsr ce_title
    bne 2f
    addq.w #1,%d3
    cmpi.w #C_LAST+1,%d3
    blo 1b
2:  tst.w %d3
    bne 3f
    bsr ce_params                   /* 1 件も無い（カードを抜かれた・替えられた時など）。保存を 1 度だけやり直して、その結果を返す */
    CE_CARD_END
3:
    cmp.w %d3,%d6
    blo ce_page
    move.w %d3,%d6
    subq.w #1,%d6
/* 選んでいる番号を含む画面を書く。1 画面に MM_ROWS（8）件。 */
ce_page:
    bsr ce_clear
    TEXTAT 5,2,CE_RED,mm_t_full
    TEXTAT 5,4,0,ce_t_select
    TEXTAT 5,25,0,ce_t_keys
    move.w %d6,%d7
    andi.w #-MM_ROWS,%d7            /* D7＝書いている番号 */
    move.w %d7,%d0
    addq.w #MM_ROWS,%d0
    cmp.w %d3,%d0
    bhs 3f
    TEXTAT 5,23,0,ce_t_more         /* 次の画面にもデータがある */
3:  move.w #0x7002+5*32+7,%d5       /* D5＝書く場所 */
1:  cmp.w %d3,%d7
    bhs ce_drawn
    move.w %d7,%d0
    bsr ce_title
    bne ce_reload                   /* 数えた後に読めなくなった */
    moveq #0,%d1
    bsr ce_row
    addq.w #2,%d5
    addq.w #1,%d7
    move.w %d7,%d0
    andi.w #MM_ROWS-1,%d0
    bne 1b
/* 印を、選んでいる行だけに出す。 */
ce_drawn:
    .ifndef CE_CD
    bsr ce_sum                      /* この一覧のカードを覚えておく */
    move.l %d0,CE_SUM
    .endif
ce_marks:
    move.w #1,VSTEP
    moveq #0,%d2
1:  move.w #CE_BLANK,%d0
    move.w %d6,%d1
    andi.w #MM_ROWS-1,%d1
    cmp.w %d1,%d2
    bne 2f
    move.w #CE_ICON,%d0
2:  move.w #0x7002+3*32+7,%d1
    add.w %d2,%d1
    add.w %d2,%d1
    move.w %d1,VADDR
    MM_PUT
    addq.w #1,%d2
    cmpi.w #MM_ROWS,%d2
    blo 1b
ce_key:
    bsr ce_wait
    btst #5,%d5                     /* B：やめる */
    bne ce_cancel
    btst #4,%d5                     /* A：選ぶ */
    bne ce_pick
    move.w %d6,%d2
    btst #0,%d4                     /* 上 */
    beq 1f
    subq.w #1,%d2
    bmi ce_key
    bra 2f
1:  btst #1,%d4                     /* 下 */
    beq ce_key
    addq.w #1,%d2
    cmp.w %d3,%d2
    bhs ce_key
2:  move.w %d6,%d0                  /* 同じ画面の中なら、印だけを動かす */
    eor.w %d2,%d0
    move.w %d2,%d6
    andi.w #-MM_ROWS,%d0
    beq ce_marks
    bra ce_page
/* 選んだデータを消してよいかを聞き、「はい」なら消して、保存をやり直す。
   消す処理（命令 4）は、番号で先頭から探す。壊れたカードで、同じ番号のデータがほかにもある時は、選んでいない方が消える事があるので、消さずに案内を出す。 */
ce_pick:
    .ifndef CE_CD
    bsr ce_same
    bne ce_changed
    .endif
    move.w %d6,%d0
    bsr ce_title
    bne ce_reload
    move.w C_GAME,CE_PICK
    move.b C_SUB,CE_PICK+2
    moveq #0,%d7
1:  cmp.w %d6,%d7
    beq 2f
    move.w %d7,%d0
    bsr ce_title
    bne ce_reload
    move.w CE_PICK,%d0
    cmp.w C_GAME,%d0
    bne 2f
    move.b CE_PICK+2,%d0
    cmp.b C_SUB,%d0
    bne 2f
    lea mm_t_broken(%pc),%a0
    bsr ce_notice
    bra ce_page
2:  addq.w #1,%d7
    cmp.w %d3,%d7
    blo 1b
    move.w %d6,%d0                  /* 選んだデータを読み直す。C_GAME・C_SUB も、そのデータの番号になる */
    bsr ce_title
    bne ce_reload
    bsr ce_clear
    moveq #0,%d1
    move.w #0x7002+5*32+11,%d5
    bsr ce_row
    TEXTAT 5,15,CE_RED,mm_t_sure
    bsr ce_yes
    beq ce_page
    .ifndef CE_CD
    bsr ce_same                     /* 聞いている間に別のカードへ替えられていないか */
    bne ce_changed
    .endif
    move.b #4,C_CMD                 /* 命令 4：消す */
    CE_CARD
ce_again:
    bsr ce_params
    CE_CARD                         /* 保存をやり直す。消せなかった時も、この結果で決める */
    cmpi.b #0x84,C_ANS
    beq ce_reload
    rts
    .ifndef CE_CD
/* 別のカードに替えられていた。何も消さずに、そのカードへの保存を試す。 */
ce_changed:
    lea mm_t_changed(%pc),%a0
    bsr ce_notice
    bra ce_again
    .endif
/* やめる。ゲームが決めた値と、元の失敗の種類に戻す。 */
ce_cancel:
    bsr ce_params
    move.b #0x84,C_ANS
    rts
/* カードの処理に渡す値を、ゲームが決めた物に戻す。 */
ce_params:
    move.b CE_CMD,C_CMD
    move.l CE_PTR,C_PTR
    move.w CE_SIZE,C_SIZE
    move.w CE_GAME,C_GAME
    move.b CE_SUB,C_SUB
    rts
/* D0 番目のデータの題名を CE_TITLE へ、持ち主を C_GAME・C_SUB へ読む。成功なら Z=1。D0 を壊す。 */
ce_title:
    move.w %d0,C_SIZE
    move.l #CE_TITLE,C_PTR
    move.b #5,C_CMD                 /* 命令 5：題名を読む */
    CE_CARD
    tst.b C_ANS
    rts
/* 今読んだデータの 1 行（ゲームの番号-保存の番号 題名）を、D5 の場所へ書く。D1＝色の組。D0・D2・A0・A1 を壊す。 */
ce_row:
    movem.l %d1/%d4,-(%sp)
    lea CE_LINE,%a1
    move.w C_GAME,%d0
    moveq #3,%d4
1:  rol.w #4,%d0
    bsr mm_hex
    dbra %d4,1b
    move.b #'-',(%a1)+
    move.b C_SUB,%d0
    bsr mm_hex
    move.b #' ',(%a1)+
    move.b #' ',(%a1)+
    lea CE_TITLE,%a0
    moveq #19,%d4
2:  move.b (%a0)+,%d0
    bsr mm_char
    dbra %d4,2b
    clr.b (%a1)
    movem.l (%sp)+,%d1/%d4
    lea CE_LINE,%a0
    move.w %d5,%d0
    bra pl_text

    .ifndef CE_CD                   /* CD 版の文は card_ask_cd.s にある */
ce_t_nodata:
    .asciz "NO SAVE DATA ON THIS CARD"
    .ifndef CE_ARCADE
ce_t_new:
    .asciz "THE CARD IS NOT INITIALIZED"
    .endif
ce_t_failed:
    .asciz "COULD NOT INITIALIZE THE CARD"
    .endif
ce_t_select:
    .asciz "SELECT DATA TO DELETE"
ce_t_more:
    .asciz "DOWN:MORE DATA"
ce_t_keys:
    .asciz "A:DELETE   B:DO NOT SAVE"
    .even
