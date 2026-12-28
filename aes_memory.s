/* AES 版の、メモリーカードの管理画面。aes.s が .include で読み込む。
   画面と、初期化・一覧・削除・名前は、CD 版と共用の memory.s。ここには、AES 版だけの準備・字の表示・コピーを書く。
   AES の本体には字の絵の ROM が無いので、本物の BIOS と同じく、カートリッジの FIX の絵に入っている縦 16 点の字を使う
   （上半分がタイル $100＋文字の番号、下半分が $200＋文字の番号）。字の絵が入っていないカートリッジでは読めない。 */
    .equ PL_VARS,0x100000           /* 画面の作業用のメモリー。ゲームの初期化の前なので、ゲーム用の RAM を借りられる */
    .equ MC_BUF,0x102000            /* コピーするデータを置く場所（最大 2 KiB） */
    .equ MC_SNAP,0x103000           /* 差し替えを見つけるための、カード全体の控え（2 KiB） */
    .equ MC_BACK,0x104000           /* 書いた後に読み直したデータ（最大 2 KiB） */
    .equ PF_ICON,0x2111             /* 赤い右向きの三角（上半分）：色の組 2 */

    .macro FIXAT col,row,to         /* FIX の表の番地。見える所の左上が 0,0 */
    move.w #0x7002+\col*32+\row,\to
    .endm

/* reset から、A・B・C・D を押したまま起動した時に来る。画面を終えたら、本物と同じく本体を起動し直す。戻らない。 */
aes_memory:
    move.w #0xfff,0x400000+2        /* 字の色：組 0＝白、2＝赤、3＝黄。影などの残りの色は、消した時の黒のまま */
    move.w #0xf00,0x400000+2*32+2
    move.w #0xff0,0x400000+3*32+2
    bsr memory_screen
    bra reset

    .include "text16.s"             /* 字を書く処理（MVS 版と共用） */

    .include "memory.s"

/* 選んだ 1 件をコピーする。mm_pick から来る。A2＝選んだデータの控え（一覧の 1 件）。
   メインメモリーへ読む → カードを差し替えてもらう → 同じ番号のデータがあれば確認する → 書く → 読み直して比べる。 */
mm_copy:
    bsr mc_unchanged                /* 一覧を出した時と同じカードか */
    bne mm_result
    lea MC_BUF,%a1
    bsr mc_load
    bne mm_result
    move.l %d1,%d6                  /* D6＝データのバイト数 */
    bsr mc_change
    beq 9f
    move.w 20(%a2),C_GAME
    moveq #1,%d0                    /* 命令 1：このゲームのデータの番号を、ビットの列で C_SUB に返す */
    bsr mm_card
    bne mm_result
    move.w C_SUB,%d1
    move.b 22(%a2),%d0
    btst %d0,%d1
    beq 1f
    lea mm_t_exists(%pc),%a0
    bsr mc_sure
    beq 9f
1:  move.w 20(%a2),C_GAME           /* 命令 1 が C_SUB を変えたので、入れ直す */
    move.b 22(%a2),C_SUB
    move.l #MC_BUF,C_PTR
    move.w %d6,C_SIZE
    moveq #3,%d0                    /* 命令 3：書く。空きが足りなければ、前のデータを残したまま失敗する */
    bsr mm_card
    bne mm_result
    lea MC_BACK,%a1                 /* 書けたかを、読み直して確かめる */
    bsr mc_load
    bne mm_result
    cmp.l %d1,%d6
    bne 3f
    lea MC_BUF,%a0
    lea MC_BACK,%a1
    subq.w #1,%d1                   /* 1 区画（64 バイト）以上ある */
2:  cmpm.b (%a0)+,(%a1)+
    bne 3f
    dbra %d1,2b
    moveq #0,%d0
    bra mm_result
3:  move.w #0x86,%d0                /* card.s には無い番号。「失敗」と出る */
    bra mm_result
9:  rts

/* A2 のデータを A1 へ読む。成功なら Z=1・D1＝バイト数、失敗なら Z=0・D0＝番号。 */
mc_load:
    move.w 20(%a2),C_GAME
    move.b 22(%a2),C_SUB
    move.l %a1,C_PTR
    move.w #C_BYTES,C_SIZE          /* データはカードより小さいので、最後まで読まれる */
    move.l C_PTR,%d1
    neg.l %d1
    moveq #2,%d0                    /* 命令 2：読む。C_PTR は読み終わりを指す */
    bsr mm_card
    bne 1f
    add.l C_PTR,%d1
    moveq #0,%d0
1:  rts

/* カードの中身を、管理用の表や名前も含めて全部コピーする。一覧の画面で C を押した時に来る。
   書くのは、一覧を作った時に使えるカードだと確かめた、控え（MC_SNAP）の内容。 */
mm_copy_all:
    cmpi.w #2,%d7                   /* コピーの画面の時だけ */
    bne mm_files_key
    bsr mc_unchanged
    bne mm_result
    lea MC_SNAP,%a0                 /* 控えは、差し替えたカードの物に替わる事があるので、別の場所へ写す */
    lea MC_BUF,%a1
    move.w #C_BYTES/4-1,%d1
1:  move.l (%a0)+,(%a1)+
    dbra %d1,1b
    bsr mc_change
    beq 9f
    clr.w C_SIZE                    /* 相手のカードに、データが 1 件でもあるか */
    move.l #MM_LINE,C_PTR
    moveq #5,%d0
    bsr mm_card
    cmpi.b #0x80,%d0
    beq mm_result
    cmpi.b #0x82,%d0                /* 未初期化や壊れたカードは、中に何があるか分からないので確認する */
    bne 2f
    move.w CARD+2*0x0f,%d0          /* データが無くても、使う人の名前があれば確認する */
    tst.b %d0
    beq 3f
2:  lea mm_t_format2(%pc),%a0
    bsr mc_sure
    beq 9f
3:  bsr mc_present
    bne mm_result
    btst #6,0x380000                /* 書き込み禁止 */
    beq 4f
    move.w #0x85,%d0
    bra mm_result
/* 初期化済みの目印の 1 文字目を先に壊し、ほかを全部書いて読み直した後に、目印を書く。
   途中で抜かれたカードは「未初期化」になり、半分だけ書いたデータが正しい物に見える事は無い。 */
4:  move.b #0,WD
    bsr card_unlock
    move.w #0,CARD+0x40
    lea CARD,%a0
    lea MC_BUF,%a1
    move.w #C_BYTES-1,%d1
5:  move.b (%a1)+,%d0
    cmpa.l #CARD+0x40,%a0
    beq 6f
    move.w %d0,(%a0)
6:  addq.l #2,%a0
    dbra %d1,5b
    move.b #0,WD
    move.b MC_BUF+0x20,MC_SNAP+0x20 /* 比べる間だけ、目印を 0 とみなす */
    clr.b MC_BUF+0x20
    lea MC_BUF,%a1
    bsr mc_compare
    bne 7f
    move.b MC_SNAP+0x20,%d0
    move.b %d0,MC_BUF+0x20
    move.w %d0,CARD+0x40
    lea MC_BUF,%a1
    bsr mc_compare
7:  bne 8f
    bsr card_lock
    bsr mc_present
    bra mm_result
8:  bsr card_lock
    move.w #0x86,%d0
    bra mm_result
9:  rts

/* カードが入っていれば Z=1・D0＝0、無ければ Z=0・D0＝$80。 */
mc_present:
    moveq #0,%d0
    move.b 0x380000,%d0
    andi.b #0x30,%d0                /* ビット 4・5＝カードが無い */
    beq 1f
    move.w #0x80,%d0
1:  rts
/* 今のカードの全部を MC_SNAP へ控える。レジスターは全部戻す。 */
mc_snap:
    movem.l %d0-%d1/%a0-%a1,-(%sp)
    lea CARD,%a0
    lea MC_SNAP,%a1
    move.w #C_BYTES-1,%d1
1:  move.w (%a0)+,%d0
    move.b %d0,(%a1)+
    dbra %d1,1b
    move.b #0,WD
    movem.l (%sp)+,%d0-%d1/%a0-%a1
    rts
/* カードの全部を A1 からの控えと比べる。同じなら Z=1。A1 を壊す。 */
mc_compare:
    movem.l %d0-%d1/%a0,-(%sp)      /* movem はフラグを変えないので、戻した後も結果が残る */
    lea CARD,%a0
    move.b #0,WD
    move.w #C_BYTES-1,%d1
1:  move.w (%a0)+,%d0
    cmp.b (%a1)+,%d0
    bne 2f
    dbra %d1,1b
    moveq #0,%d0                    /* Z=1 */
2:  movem.l (%sp)+,%d0-%d1/%a0
    rts
/* 控えた時と同じカードなら Z=1・D0＝0。違えば Z=0・D0＝$87、カードが無ければ $80。ほかのレジスターは戻す。 */
mc_unchanged:
    bsr mc_present
    bne 1f
    move.l %a1,-(%sp)
    lea MC_SNAP,%a1
    bsr mc_compare
    movea.l (%sp)+,%a1              /* movea もフラグを変えない */
    beq 1f
    move.w #0x87,%d0
1:  rts
/* 差し替えの案内を出して、A（書く）か B（やめる）を待つ。書いてよければ Z=0。
   やめる時と、カードが無い・差し替えていない時（案内を出した後）は Z=1。D0〜D2・D4・D5・A0 を壊す。 */
mc_change:
    jsr fix_clear
    TEXTAT 6,8,0,mm_t_change1
    TEXTAT 6,11,0,mm_t_change2
    TEXTAT 6,17,0,mm_t_change3
    bsr mm_yes
    beq 9f
    bsr mc_unchanged
    beq 1f
    cmpi.b #0x80,%d0
    bne 9f                          /* 別のカード：Z=0 で戻る */
    bra 2f
1:  move.w #0x88,%d0
2:  bsr mm_result
    moveq #0,%d0
9:  rts
/* A0 の注意を赤で出して、続けるかを聞く。続けてよければ Z=0。
   やめる時と、聞いている間にカードを替えられた時（案内を出した後）は Z=1。MC_SNAP を今のカードの控えに替える。D0〜D2・D4・D5・A0 を壊す。 */
mc_sure:
    bsr mc_snap
    move.l %a0,-(%sp)
    jsr fix_clear
    movea.l (%sp)+,%a0
    FIXAT 6,8,%d0
    move.w #MM_RED,%d1
    bsr pl_text
    TEXTAT 6,11,0,mm_t_over
    TEXTAT 6,17,0,mm_t_yesno
    bsr mm_yes
    beq 9f
    bsr mc_unchanged
    bne 1f
    moveq #1,%d0                    /* Z=0 */
    rts
1:  bsr mm_result
    moveq #0,%d0
9:  rts
mm_t_change1:
    .asciz "THE DATA HAS BEEN READ"
mm_t_change2:
    .asciz "INSERT THE CARD TO WRITE TO"
mm_t_change3:
    .asciz "A:WRITE   B:CANCEL"
mm_t_exists:
    .asciz "THE CARD HAS THE SAME DATA"
mm_t_over:
    .asciz "OVERWRITE IT?"
    .even
