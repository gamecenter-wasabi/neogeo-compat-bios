/* ---- セーブデータ ---- */
/* CD 版の内蔵バックアップ RAM と、AES 版・MVS 版のメモリーカードの処理。形は同じで、大きさだけが違う。
   cd.s・aes.s・boot.s（MVS 版）が .include で読み込む。使う側が次の値を決めておく：
     CARD・CDIR・CFAT・CFAT2＝見出し・一覧・つながりの表・その控えの番地（1 番地おきに 1 バイト）
     C_BYTES＝全体のバイト数  C_LAST＝最後の区画の番号（一覧の件数−1 と同じ）  C_FIRST＝データに使える最初の区画
     C_FATS＝つながりの表の個数  C_KIND・C_RANGE・C_VER＝見出しに書く種類・番地の範囲の上位・版
     CARD_LOCK＝書き込みの前に許可が要る物（AES・MVS のカード）なら定義する。以下の注釈の「AES 版」は、MVS 版も同じ */
/* カードの読み書き。AES のカードはワード（2 バイト）でしか読み書き出来ない（下位の 1 バイトだけが意味を持つ）ので、
   AES 版はワードの命令、CD 版はバイトの命令にする。どちらも、上位のバイトは使わない。
   AES 版だけが、メインメモリーとのやり取りや比べる時に t のレジスターを壊す（決めなければ D4）。 */
    .ifdef CARD_LOCK
    .macro C_READ from,to           /* カード → レジスター。フラグは CD 版と同じく、下位の 1 バイトで決める（上位は $FF で読めるため） */
    move.w \from,\to
    tst.b \to
    .endm
    .macro C_COPY from,to           /* カード → カード */
    move.w \from,\to
    .endm
    .macro C_WRITE from,to          /* レジスターか決まった値 → カード */
    move.w \from,\to
    .endm
    .macro C_CLEAR to
    move.w #0,\to
    .endm
    .macro C_GET from,to,t=%d4      /* カード → メインメモリー */
    move.w \from,\t
    move.b \t,\to
    .endm
    .macro C_PUT from,to,t=%d4      /* メインメモリー → カード */
    move.b \from,\t
    move.w \t,\to
    .endm
    .macro C_CMP from,with,t=%d4
    move.w \from,\t
    cmp.b \t,\with
    .endm
    .macro C_ADD from,to,t=%d4
    move.w \from,\t
    add.b \t,\to
    .endm
    .macro C_EMPTY from,t=%d4       /* 一覧の空き（$FF）なら Z=1 */
    move.w \from,\t
    cmpi.b #0xff,\t
    .endm
    .macro C_TEST from,t=%d4        /* 0 なら Z=1 */
    move.w \from,\t
    tst.b \t
    .endm
    .else
    .macro C_READ from,to
    move.b \from,\to
    .endm
    .macro C_COPY from,to
    move.b \from,\to
    .endm
    .macro C_WRITE from,to
    move.b \from,\to
    .endm
    .macro C_CLEAR to
    clr.b \to
    .endm
    .macro C_GET from,to,t
    move.b \from,\to
    .endm
    .macro C_PUT from,to,t
    move.b \from,\to
    .endm
    .macro C_CMP from,with,t
    cmp.b \from,\with
    .endm
    .macro C_ADD from,to,t
    add.b \from,\to
    .endm
    .macro C_EMPTY from,t
    cmpi.b #0xff,\from
    .endm
    .macro C_TEST from,t
    tst.b \from
    .endm
    .endif
/* ゲームが呼ぶ（CARD）。C_CMD の処理を行い、結果を C_ANS に入れる。汎用レジスターは全部戻す。
   結果：0＝成功、$80＝カードが無い、$81＝初期化されていない、$82＝データが無い、$83＝管理用の表が壊れている、$84＝空きが無い、$85＝書き込めない。 */
card:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    moveq #0,%d0
    move.b %d0,0x3a0019             /* 通常のデータの読み書きを選ぶ */
    move.b %d0,0x380011             /* カードのバンク 0 */
    move.w #0x80,%d0
    move.b 0x380000,%d1             /* ビット 4・5＝カードが無い、ビット 6＝書き込み禁止 */
    move.b %d1,%d2
    andi.b #0x30,%d2
    bne 9f
    moveq #0,%d2
    move.b C_CMD,%d2
    cmpi.b #7,%d2
    bhi 8f
    btst #6,%d1
    beq 1f
    move.w #0x85,%d0
    lea card_writes(%pc),%a0
    tst.b (%a0,%d2.w)
    bne 9f
1:
    .ifdef CARD_LOCK
    bsr card_unlock
    .endif
    tst.b %d2
    beq 2f
    bsr card_marked
    beq 2f
    move.w #0x81,%d0
    bra 9f
2:  add.w %d2,%d2
    move.w card_table(%pc,%d2.w),%d2
    jsr card_table(%pc,%d2.w)
    bra 9f
8:  moveq #0,%d0
9:  move.b %d0,C_ANS
    .ifdef CARD_LOCK
    bsr card_lock
    .endif
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
    .ifdef CARD_LOCK
/* カードへの書き込みを禁止する・許可する。それぞれ 2 か所に書く。レジスターは壊さない。 */
card_lock:
    move.b %d0,0x3a0015
    move.b %d0,0x3a0007
    rts
card_unlock:
    move.b %d0,0x3a0005
    move.b %d0,0x3a0017
    rts
    .endif
card_table:
    .word card_format-card_table,card_search-card_table,card_load-card_table,card_save-card_table
    .word card_delete-card_table,card_title-card_table,card_name_set-card_table,card_name_get-card_table
card_writes:                        /* 書き込みをする処理。ほかの処理も、つながりの表の片方が壊れている時だけは、card_check が直して書く */
    .byte 1,0,0,1,1,0,1,0
card_mark:                          /* 初期化済みの目印 */
    .ascii "NEO-GEO"
    .byte 0x80
/* 目印があれば Z=1。D0・D1・A0・A1 を壊す。 */
card_marked:
    lea CARD+0x40,%a0
    lea card_mark(%pc),%a1
    moveq #7,%d1
1:  C_READ (%a0),%d0
    addq.l #4,%a0
    cmp.b (%a1)+,%d0
    bne 2f
    dbra %d1,1b
    moveq #0,%d0
2:  rts
/* CD 版が、起動の時に呼ぶ（AES 版と MVS 版では使わない。card_ask.s が初期化の命令を呼ぶ）。1 度も使っていない（全部 0 か全部 $FF の）物なら、初期化しておく。
   ほかのデータが入っている時は消さない。 */
card_boot:
    lea CARD,%a0
    C_READ (%a0),%d0
    beq 1f
    cmpi.b #0xff,%d0
    bne 9f
1:  move.w #C_BYTES-1,%d1
2:  C_CMP (%a0),%d0
    bne 9f
    addq.l #2,%a0
    dbra %d1,2b
/* 初期化する。D0＝0 を返す。 */
card_format:
    move.b #0,WD
    lea CARD,%a0
    moveq #15,%d1                   /* 見出しの前半は 0 */
1:  C_CLEAR (%a0)
    addq.l #2,%a0
    dbra %d1,1b
    moveq #15,%d1                   /* 名前は空白 */
2:  C_WRITE #0x20,(%a0)
    addq.l #2,%a0
    dbra %d1,2b
    lea card_mark(%pc),%a1
    moveq #7,%d1
3:  C_PUT (%a1)+,(%a0)
    addq.l #4,%a0
    dbra %d1,3b
    C_PUT 0x10fd83,(%a0)           /* 地域 */
    C_WRITE #C_KIND,CARD+2           /* 本物の BIOS が書く種類と版の値。+$14・+$16 は番地の範囲の上位と下位 */
    C_WRITE #C_RANGE,CARD+0x14
    C_WRITE #C_VER,CARD+0x18
    lea CDIR,%a0
    moveq #C_LAST,%d1
4:  C_WRITE #0xff,(%a0)
    addq.l #8,%a0
    dbra %d1,4b
    lea CFAT,%a0
    moveq #C_FATS-1,%d1
5:  moveq #0,%d0
    cmpi.w #C_FATS-C_FIRST,%d1      /* 先頭の C_FIRST 個が管理用 */
    blo 6f
    moveq #2,%d0
6:  C_WRITE %d0,(%a0)
    addq.l #2,%a0
    dbra %d1,5b
/* CFAT の内容を確定して控えに写し、検査の値（合計）を書く。D0＝0 を返す。D1・A0（AES 版は D4 も）を壊す。
   途中で電源が切れても、CFAT か控えのどちらかが正しく残るように、CFAT の検査の値を先に書き、その後で控えを替える。
   始める前の控えが正しく、書き込みが成功する事が前提で、書いた後の確認はしない。 */
card_sync:
    lea CFAT,%a0
    moveq #C_FATS-1,%d1
    moveq #0,%d0
1:  C_ADD (%a0),%d0
    addq.l #2,%a0
    dbra %d1,1b
    C_WRITE %d0,CARD+0x1a
    lea CFAT,%a0
    moveq #C_FATS-1,%d1
2:  C_COPY (%a0),CFAT2-CFAT(%a0)
    addq.l #2,%a0
    dbra %d1,2b
    C_WRITE %d0,CARD+0x1c
9:  moveq #0,%d0
    rts
/* 表の検査。片方だけ壊れていれば、もう片方から直す。使えるなら D0＝0・Z=1、だめなら D0＝$83。D1〜D3・A0・A1（AES 版は D4 も）を壊す。 */
card_check:
    move.b #0,WD
    lea CFAT,%a0
    bsr 5f
    move.b %d0,%d2
    bsr 5f                        /* 控えは CFAT の直後にある */
    C_CMP CARD+0x1c,%d0
    sne %d3
    C_CMP CARD+0x1a,%d2
    beq 2f
    tst.b %d3
    beq 1f
    move.w #0x83,%d0
    rts
1:  lea CFAT2,%a0                   /* 控えから戻す */
    moveq #C_FATS-1,%d1
4:  C_COPY (%a0),CFAT-CFAT2(%a0)
    addq.l #2,%a0
    dbra %d1,4b
    bra card_sync
2:  tst.b %d3
    bne card_sync
    moveq #0,%d0
    rts
5:  moveq #0,%d0                    /* A0 からの C_FATS 個の合計 */
    moveq #C_FATS-1,%d1
6:  C_ADD (%a0),%d0
    addq.l #2,%a0
    dbra %d1,6b
    rts
/* C_GAME・C_SUB のファイルを一覧から探す。あれば A0＝その 1 件・D1≧0、無ければ D1 の下位ワード＝$FFFF（N=1）。D0 を壊す。 */
card_find:
    lea CDIR,%a0
    moveq #C_LAST,%d1
1:  C_READ (%a0),%d0
    cmpi.b #0xff,%d0
    beq 2f
    cmp.b C_SUB,%d0
    bne 2f
    C_READ 2(%a0),%d0
    cmp.b C_GAME,%d0
    bne 2f
    C_READ 4(%a0),%d0
    cmp.b C_GAME+1,%d0
    beq 3f
2:  addq.l #8,%a0
    dbra %d1,1b
3:  tst.w %d1
    rts
/* D3＝区画の番号。A3＝その区画の先頭、A1＝CFAT の中のその区画の場所。D3 の上位は 0 にする。D0 を壊す。 */
card_block:
    andi.l #C_LAST,%d3
    move.l %d3,%d0
    lsl.l #7,%d0
    lea CARD,%a3
    adda.l %d0,%a3
    lea CFAT,%a1
    adda.l %d3,%a1
    adda.l %d3,%a1
    rts
/* D3 から始まる区画のつながりを、全部空きにする。データ用の番号でなければ、そこで終わる
   （一覧や表が壊れていた時に、管理用の区画を空きにしないため）。D0・D3・A1・A3 を壊す。 */
card_free:
1:  cmpi.b #C_FIRST,%d3             /* 符号付きの比較なので、128 以上も「小さい」になる */
    blt 2f
    .ifdef CARD_LOCK                /* AES 版は 32 区画なので、大きすぎる番号も調べる。card_block は下のビットだけを使うので、
                                       調べないと、壊れたカードで別のデータの区画を空きにしてしまう */
    cmpi.b #C_LAST,%d3
    bgt 2f
    .endif
    bsr card_block
    C_READ (%a1),%d3
    C_CLEAR (%a1)
    bra 1b
2:  rts
/* 1：このゲームのデータの番号を、C_SUB のビットの列で返す。 */
card_search:
    lea CDIR,%a0
    moveq #C_LAST,%d1
    moveq #0,%d2
1:  C_READ (%a0),%d0
    cmpi.b #0xff,%d0
    beq 2f
    C_READ 2(%a0),%d3
    cmp.b C_GAME,%d3
    bne 2f
    C_READ 4(%a0),%d3
    cmp.b C_GAME+1,%d3
    bne 2f
    andi.w #15,%d0
    bset %d0,%d2
2:  addq.l #8,%a0
    dbra %d1,1b
    move.w %d2,C_SUB
    moveq #0,%d0
    rts
/* 2：データを C_PTR へ、多くて C_SIZE バイト読む。データが先に終わった時は、そこでやめて成功を返す。C_PTR は読み終わりを指す。 */
card_load:
    bsr card_check
    bne 9f
    andi.b #15,C_SUB
    bsr card_find
    bmi 8f
    movea.l C_PTR,%a4
    move.w C_SIZE,%d7
    C_READ 6(%a0),%d3
1:  bsr card_block
    moveq #63,%d6
2:  tst.w %d7
    beq 3f
    C_GET (%a3),(%a4)+
    addq.l #2,%a3
    subq.w #1,%d7
    dbra %d6,2b
    C_READ (%a1),%d3
    cmpi.b #3,%d3
    bhs 1b
3:  move.l %a4,C_PTR
    moveq #0,%d0
9:  rts
8:  move.w #0x82,%d0
    rts
/* 3：C_PTR から C_SIZE バイトを保存する。先に空きを数え、足りなければ新しいデータは書かない。
   途中で電源が切れても古いデータか新しいデータが残るように、新しいデータの区画を確定 → 一覧の 1 バイトを切り替え →
   古い区画を空きにする、の順に行う。 */
card_save:
    bsr card_check
    bne 9f
    andi.b #15,C_SUB
    lea CDIR,%a2                    /* 一覧の空き */
    moveq #C_LAST,%d1
1:  C_EMPTY (%a2),%d2
    beq 2f
    addq.l #8,%a2
    dbra %d1,1b
    bra 8f
2:  moveq #0,%d7
    move.w C_SIZE,%d7
    beq 9f
    move.l %d7,%d5
    addi.l #63,%d5
    lsr.l #6,%d5                    /* 要る区画の数 */
    lea CFAT+C_FIRST*2,%a0          /* 管理用の区画は、空きに見えても使わない */
    moveq #C_LAST-C_FIRST,%d1
3:  C_TEST (%a0),%d2
    bne 4f
    subq.w #1,%d5
4:  addq.l #2,%a0
    dbra %d1,3b
    tst.w %d5
    bgt 8f
    movea.l C_PTR,%a4
    lea 6(%a2),%a5                  /* 次の区画の番号を書く場所 */
    moveq #C_FIRST,%d4
5:
    .ifdef CARD_LOCK                /* 差し替えられるカード：数えた後に中身が変わっても、管理用の区画へ戻って書かないように止める */
    cmpi.w #C_LAST,%d4
    bhi 8f
    .endif
    move.w %d4,%d3                  /* 空きの区画を順に使う */
    addq.w #1,%d4
    bsr card_block
    C_TEST (%a1),%d2
    bne 5b
    C_WRITE #1,(%a1)
    C_WRITE %d3,(%a5)
    movea.l %a1,%a5
    moveq #63,%d6
6:  C_PUT (%a4)+,(%a3),%d2
    addq.l #2,%a3
    subq.l #1,%d7
    beq 7f
    dbra %d6,6b
    move.b #0,WD
    bra 5b
7:  bsr card_sync                   /* 新しい区画を確定する */
    bsr card_find
    bmi 10f
    C_READ 6(%a0),%d3               /* 同じ番号の古いデータがある：一覧の場所は使い続け、中身だけ替える */
    C_COPY 6(%a2),6(%a0)
    bsr card_free
    bra card_sync
10: C_PUT C_GAME,2(%a2),%d2
    C_PUT C_GAME+1,4(%a2),%d2
    C_PUT C_SUB,(%a2),%d2              /* 番号を最後に書くと、この 1 件が有効になる */
    moveq #0,%d0
    rts
8:  move.w #0x84,%d0
9:  rts
/* 4：データを消す。 */
card_delete:
    bsr card_check
    bne 9f
    bsr card_find
    bmi 8f
    C_WRITE #0xff,(%a0)
    C_READ 6(%a0),%d3
    bsr card_free
    bra card_sync
8:  move.w #0x82,%d0
9:  rts
/* 5：C_SIZE 番目（0 から）のデータの、先頭 20 バイト（題名）を C_PTR へ読む。C_GAME・C_SUB にその持ち主を入れ、C_SIZE を 1 進める。 */
card_title:
    bsr card_check
    bne 9f
    lea CDIR,%a0
    moveq #C_LAST,%d1
    move.w C_SIZE,%d2
    .ifdef CARD_LOCK                /* 件数より大きな番号は、データなしにする */
    cmpi.w #C_LAST,%d2
    bhi 4f
    .endif
1:  C_EMPTY (%a0)
    beq 2f
    subq.w #1,%d2
    bmi 3f
2:  addq.l #8,%a0
    dbra %d1,1b
4:  move.w #0x82,%d0
    rts
3:  C_READ (%a0),%d0
    andi.b #15,%d0
    move.b %d0,C_SUB
    C_GET 2(%a0),C_GAME
    C_GET 4(%a0),C_GAME+1
    addq.w #1,C_SIZE
    C_READ 6(%a0),%d3
    bsr card_block
    movea.l %a3,%a0
    moveq #19,%d1
/* A0 の D1＋1 文字を C_PTR へ写す。$FF（何も無い）は 0 にする。 */
card_text:
    movea.l C_PTR,%a1
1:  C_READ (%a0),%d0
    addq.l #2,%a0
    cmpi.b #0xff,%d0
    bne 2f
    moveq #0,%d0
2:  move.b %d0,(%a1)+
    dbra %d1,1b
    moveq #0,%d0
9:  rts
/* 6：使う人の名前 16 文字を書く。 */
card_name_set:
    movea.l C_PTR,%a1
    lea CARD+0x1e,%a0
    C_WRITE #0xff,(%a0)
    moveq #15,%d1
1:  addq.l #2,%a0
    C_PUT (%a1)+,(%a0)
    dbra %d1,1b
    moveq #0,%d0
    rts
/* 7：使う人の名前 16 文字を読む。 */
card_name_get:
    lea CARD+0x1e,%a0
    C_TEST (%a0)
    bne 1f
    move.w #0x82,%d0
    rts
1:  addq.l #2,%a0
    moveq #15,%d1
    bra card_text
/* ゲームが呼ぶ（CARD_ERROR）。カードの失敗の後始末。初期化されていない時は、ここで初期化する。ほかの失敗では何もしない。
   AES 版と MVS 版では使わず、案内の画面を出す card_ask.s の処理が代わりをする。 */
card_error:
    cmpi.b #0x81,C_ANS
    bne 1f
    .ifdef CARD_LOCK                /* 差し替えられるカード：別の機械のデータを消さないよう、未使用の物だけを初期化する */
    movem.l %d0-%d4/%a0-%a1,-(%sp)
    bsr card_unlock
    bsr card_boot
    bsr card_lock
    bsr card_marked
    bne 2f
    clr.b C_ANS
2:  movem.l (%sp)+,%d0-%d4/%a0-%a1
    .else
    movem.l %d0-%d1/%a0-%a1,-(%sp)
    bsr card_format
    movem.l (%sp)+,%d0-%d1/%a0-%a1
    clr.b C_ANS
    .endif
1:  rts
    .even

