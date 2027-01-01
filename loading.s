/* CD 版のローディング画面：表示板・ゲージ・小さな絵。cd.s が読み込む。絵は tools/cd/make_loading.py が作る。
   起動の時と、ゲームが LOADFILE（$C00552）で CD から読む時に出す。LOADFILEX（$C00564）では出さない。
   全部を FIX の層に描く。ゲームの絵を壊さないように、使う範囲（タイル 0〜$2FF、画面の配置、色の組 0〜15）を先に RAM へ
   取っておき、読み終わったら元に戻す。
   ディスクに LOGO_J.PRG（米国は LOGO_U、欧州は LOGO_E）があれば、ゲームごとの絵が入っている。起動の時に $120000 へ読む。
   中身の形：旗の 1 語の後に {種類, 番地} のロングの組が並び、種類 -1 で終わる。
     旗：ビット 0＝表示板を描かない、1＝ゲージを描かない、2＝絵を動かさない
     種類 1＝タイル {転送領域の先, バイト数, 中身。2 バイトずつ下位が先}、2＝色 {組の番号, 16 語}、3＝配置 {VRAM の番地, 横, 縦, タイル…}、
     種類 4＝動く絵 {VRAM の番地, 横, 縦, 枚数, 待ち時間, タイル…} */
    .include "loading_data.s"
    .equ LOGO,0x120000
    .equ LOGO_MAX,0x5800            /* 読む大きさの上限。73 本の実物は、どれもこれより小さい */
    /* 次の 7 つは、本物の BIOS と同じ番地に置く（ゲームが書き換えて、自分の画面にする事があるため）。 */
    .equ LD_SHOW,0x10fddc           /* 1＝画面を出して読む（LOADFILE）、0＝出さない（LOADFILEX） */
    .equ LD_INIT,0x11c808           /* 画面の配置を描く処理の番地 */
    .equ LD_GAUGE,0x11c80c          /* 垂直帰線ごとに進み具合を描く処理の番地 */
    .equ LD_ANIM,0x11c810           /* 動く絵の番地（種類 4 の形） */
    .equ LD_WAIT,0x11c814           /* 次の絵までの残り（1 語） */
    .equ LD_FRAME,0x11c816          /* 次に描く絵の番号 */
    .equ LD_FLAGS,0x11c817          /* 旗 */
    .equ LD_HALF,0x10fb64           /* 垂直帰線の回数の偶数・奇数 */
    .equ LD_HIDE,0x10fb65           /* 起動の時だけ：画面が見えるまでの残り（垂直帰線の回数。1 バイト） */
    .equ LD_DELAY,118               /* その始まりの値。起動画面の後、本物と同じ約 1 秒の黒い画面をはさみ、1050 フレーム目（本物の実測）に出す */
    .equ LD_RUNPOS,0x7000+17        /* 走るロボットの上の端：左端の列の、上から 17 行目（見える所の 120 ドット目） */
    .equ LD_STEP,3                  /* 走るロボットが 4 ドット進む間隔（垂直帰線の回数）。端から端まで約 3.2 秒 */
    .equ LD_MAP,0x110804            /* 画面の配置の控え（1280 語） */
    .equ LD_FIX,0x115e06            /* FIX のタイル 0〜$2FF の控え（24KB）。真説サムライスピリッツ 武士道烈伝 が、自分で読み込んだ後に
                                       ここから FIX を元に戻すので、本物と同じ番地に置く */
    .equ LD_PAL,0x11c520            /* 色の組 0〜15 と背景の色の控え */
    .equ LD_MAPEND,0x11c724         /* LD_MAP の最後の 4 語の控え。LD_MAP のすぐ後ろは SECBUF で、PAT のファイルを読む時の
                                       余り（pat_sector。最大 8 バイト）が、この 4 語の場所を使う */
    .equ LD_LIST,0x11c7f8           /* 使う一覧の番地。LOGO か、空の一覧 logo_none */
    .equ FIX_END,0x40000            /* FIX の RAM（128KB）の終わり（転送領域の番地） */
    .equ LD_LIMIT,0x300*64          /* 控えを取るタイルの終わり（転送領域の番地） */

/* 電源投入の時に呼ぶ。描く処理と絵を、BIOS の物にする。D0・A0 を壊す。 */
loading_reset:
    move.l #loading_draw,LD_INIT
    move.l #loading_gauge,LD_GAUGE
    move.l #ld_anim,LD_ANIM
    clr.b LD_FRAME
    clr.b LD_FLAGS
    clr.w LOGO                      /* 空の一覧 */
    move.l #-1,LOGO+2
    rts
/* ディスクの LOGO_x.PRG を $120000 へ読む。無ければ何もしない。dir_read の後、ipl_parse の前に呼ぶ（FILETAB を使うため）。
   レジスターは全部壊す。 */
loading_logo:
    lea logo_name(%pc),%a0
    lea FILETAB,%a3
    movea.l %a3,%a1
    moveq #3,%d0
1:  move.l (%a0)+,(%a1)+
    dbra %d0,1b
    moveq #0,%d0
    move.b 0x10fd83,%d0             /* 地域 0〜2 */
    move.b logo_region(%pc,%d0.w),5(%a3)
    clr.b F_KIND(%a3)               /* 種類 0＝PRG：メイン RAM へ */
    clr.b F_BANK(%a3)
    move.l #LOGO,F_DEST(%a3)
    clr.b 32(%a3)
    jsr files_find
    move.l F_DIR(%a3),%d0
    beq 9f
    movea.l %d0,%a1
    cmpi.l #LOGO_MAX,D_SIZE(%a1)
    bhi 9f
    jsr load_file
9:  rts
logo_name:
    .ascii "LOGO_J.PRG\0\0\0\0\0\0"
logo_region:
    .ascii "JUE\0"

/* 画面を出す。load_all が、CD から読む物がある時だけ呼ぶ。レジスターは全部戻す。 */
loading_start:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.b #0,VIDEO_ON              /* 用意が出来るまで黒にする */
    move.w #0x7000,%d0              /* 画面の配置を取っておく。読む時は番地が自動で進まない */
    lea LD_MAP,%a0
    move.w #1279,%d1
1:  move.w %d0,VADDR
    addq.w #1,%d0
    nop
    nop
    move.w VDATA,(%a0)+
    dbra %d1,1b
    move.l -8(%a0),LD_MAPEND
    move.l -4(%a0),LD_MAPEND+4
    lea PALETTE,%a0                 /* 色を取っておく */
    lea LD_PAL,%a1
    moveq #127,%d1
2:  move.l (%a0)+,(%a1)+
    dbra %d1,2b
    move.w BG,(%a1)
    move.b #1,UP_KIND               /* FIX のタイルを取っておく。転送領域では、1 語の下位に 1 バイトずつ入っている */
    jsr bus_take
    move.b #1,A_ENABLE
    lea AREA+1,%a0
    lea LD_FIX,%a1
    move.w #LD_LIMIT/8-1,%d1
3:  move.b (%a0),(%a1)+
    move.b 2(%a0),(%a1)+
    move.b 4(%a0),(%a1)+
    move.b 6(%a0),(%a1)+
    addq.l #8,%a0
    dbra %d1,3b
    move.b #0,WD
    clr.l UP_DEST                   /* BIOS の絵を置く */
    move.l #ld_tiles,UP_SRC
    move.l #LD_BYTES,UP_SIZE
    jsr upload_copy
    bsr logo_check                  /* ゲームが $120000 を別の物で上書きした時は、BIOS の絵にする */
    movea.l LD_LIST,%a2
    addq.l #2,%a2
4:  moveq #1,%d0                    /* ゲームの絵のタイルを重ねて置く */
    bsr logo_next
    beq 5f
    move.l (%a0)+,%d2               /* 転送領域の先 */
    move.l (%a0)+,%d3               /* バイト数 */
    btst #0,%d2
    bne 4b
    cmpi.l #FIX_END,%d2             /* 控えの範囲（タイル 0〜$2FF）の外へも書く。KOF'97 の対戦前の画面は、タイル $400 台まで使う。 */
    bhs 4b                          /* 外の分は元に戻さないが、本物も同じで、ゲームが後で自分の絵を読み直す */
    move.l #FIX_END,%d0
    sub.l %d2,%d0
    lsr.l #1,%d0
    cmp.l %d0,%d3
    bhi 4b
    lea AREA,%a1
    adda.l %d2,%a1
    lsr.l #1,%d3
    move.b #1,A_ENABLE              /* upload_copy が 0 に戻しているため */
    bra 2f
1:  move.w (%a0)+,%d0               /* 2 バイトずつ、下位のバイトが先に並んでいる */
    move.w %d0,(%a1)+
    lsr.w #8,%d0
    move.w %d0,(%a1)+
2:  dbra %d3,1b
    subi.l #0x10000,%d3             /* dbra は下位の 1 語しか数えないので、上位の分をくり返す */
    bpl 1b
    move.b #0,WD
    bra 4b
5:  move.b #0,A_ENABLE
    jsr bus_release
    lea ld_pal(%pc),%a0             /* 色：BIOS の物、次にゲームの物 */
    lea PALETTE,%a1
    moveq #127,%d1
6:  move.l (%a0)+,(%a1)+
    dbra %d1,6b
    move.w #0x8000,BG
    movea.l LD_LIST,%a2
    addq.l #2,%a2
7:  moveq #2,%d0
    bsr logo_next
    beq 8f
    move.w (%a0)+,%d0
    cmpi.w #15,%d0
    bhi 7b
    lsl.w #5,%d0
    lea PALETTE,%a1
    adda.w %d0,%a1
    moveq #7,%d1
1:  move.l (%a0)+,(%a1)+
    dbra %d1,1b
    bra 7b
8:  lea 0x108000,%a5                /* ゲームが置き換えた処理のための、いつもの基準 */
    tst.b LD_HIDE
    beq 1f
    jsr fix_clear                   /* 起動の時は黒一色にしておき、loading_tick が後で描く。読み込みはこの間も進む。 */
    bra 2f                          /* MAME は VIDEO_ON と FIX_OFF では画面を黒にしないので、描かない事で隠す */
1:  movea.l LD_INIT,%a0
    jsr (%a0)
2:  move.b #1,SPR_OFF
    move.b #0,FIX_OFF
    move.b #1,LD_ON                 /* ここから、垂直帰線の割り込みが動かす */
    move.b #1,VIDEO_ON
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
/* 画面を消し、ゲームの絵・配置・色を元に戻す。レジスターは全部戻す。 */
loading_end:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.b #0,VIDEO_ON
    clr.b LD_ON
    clr.b LD_HIDE
    moveq #0,%d0
    lea LD_FIX,%a0
    move.l #LD_LIMIT/2,%d1
    jsr fix_upload
    lea LD_PAL,%a0
    lea PALETTE,%a1
    moveq #127,%d1
1:  move.l (%a0)+,(%a1)+
    dbra %d1,1b
    move.w (%a0),BG
    move.w #1,VSTEP
    move.w #0x7000,VADDR
    lea LD_MAP,%a0
    move.l LD_MAPEND,1280*2-8(%a0)
    move.l LD_MAPEND+4,1280*2-4(%a0)
    lea VDATA,%a1
    move.w #1279,%d1
2:  move.w (%a0)+,(%a1)
    nop
    dbra %d1,2b
    move.b #0,FIX_OFF
    move.b #0,SPR_OFF
    move.b #1,VIDEO_ON
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
/* 読み込んだデータの転送。画面が使っているタイルへの分は、控えの方へ書く。それ以外は upload_copy と同じ。
   FIX のバスを受け取っている間は画面が消えるので、画面を出している間の FIX のファイルだけは、ここで必要な分だけ受け取る
   （load_file は受け取らない）。
   UP_KIND・UP_DEST・UP_SRC・UP_SIZE を使う。D0〜D3・A0〜A4 を壊す。セクターの割り込みと load_file から呼ぶ。 */
loading_put:
    tst.b LD_ON
    beq 8f
    cmpi.b #1,UP_KIND
    bne 8f
    move.l UP_DEST,%d0
    move.l #LD_LIMIT,%d2
    sub.l %d0,%d2
    bls 7f
    lsr.l #1,%d2                    /* 控えに入る残りのバイト数。ファイルの先はタイルの境目なので、分けた残りも必ず偶数 */
    beq 7f
    move.l UP_SIZE,%d1
    cmp.l %d2,%d1
    bhi 1f
    move.l %d1,%d2                  /* D2＝控えに書くバイト数 */
1:  lsr.l #1,%d0
    lea LD_FIX,%a1
    adda.l %d0,%a1
    movea.l UP_SRC,%a0
    add.l %d2,UP_DEST
    add.l %d2,UP_DEST
    sub.l %d2,UP_SIZE
    /* 控えへの写しは DMA で行う。CPU で 1 バイトずつ写すと 1 セクターに約 53000 サイクルかかり、CD を 3 倍速で動かす
       FBNeo（1 セクターが約 53300 サイクル）では、次のセクターに間に合わない（読み直しで 2 秒止まるか、絵が壊れる）。
       長さと番地はいつも偶数：セクターは 2048 バイト、先に読んだファイルはその倍数、分ける所はタイルの境目。 */
    move.l %d2,%d1
    lsr.l #1,%d1
    beq 3f
    lea dma_words,%a2
    jsr dma_start                   /* A0・D1・D2 は変わらない */
3:  adda.l %d2,%a0
    move.l %a0,UP_SRC
    tst.l UP_SIZE
    beq 9f
7:  jsr bus_take
    jsr upload_copy
    jmp bus_release
8:  jmp upload_copy
9:  rts

/* 垂直帰線の割り込みから呼ぶ。進み具合と、動く絵を描く。レジスターは全部壊す。 */
loading_tick:
    tst.b LD_ON
    beq 9f
    tst.b LD_HIDE
    beq 1f
    subq.b #1,LD_HIDE
    bne 9f
    lea 0x108000,%a5
    movea.l LD_INIT,%a0             /* 見せる時刻になった */
    jsr (%a0)
1:  lea 0x108000,%a5
    movea.l LD_GAUGE,%a0
    jsr (%a0)
    tst.b LD_SHOW                   /* 読み込みの途中でゲームが表示をやめた時は、絵も動かさない */
    beq 9f
    btst #2,LD_FLAGS
    bne 9f
    cmpi.l #ld_anim,LD_ANIM         /* BIOS の絵の時は走らせる。ディスクやゲームの絵は、その場で動かす */
    beq ld_run
    addq.b #1,LD_HALF               /* 待ち時間は、垂直帰線 2 回を 1 と数える */
    btst #0,LD_HALF
    beq 9f
    subq.w #1,LD_WAIT
    bne 9f
    movea.l LD_ANIM,%a0
    move.w (%a0)+,%d1               /* VRAM の番地 */
    move.w (%a0)+,%d2               /* 横・縦・枚数 */
    move.w (%a0)+,%d3
    move.w (%a0)+,%d4
    move.w (%a0)+,LD_WAIT
    moveq #0,%d0
    move.b LD_FRAME,%d0
    cmp.w %d4,%d0
    blo 1f
    moveq #0,%d0
1:  move.b %d0,LD_FRAME
    addq.b #1,LD_FRAME
    mulu %d2,%d0                    /* この絵のタイルの表まで進む */
    mulu %d3,%d0
    add.l %d0,%d0
    adda.l %d0,%a0
    bra ld_tiles_out
9:  rts
/* BIOS のロボットを、画面の左右の端の間で走らせる。loading_tick から呼ばれる。レジスターは全部壊す。
   FIX の層は 8 ドット単位でしか置けず左右の反転も無いので、1 コマおきに 4 ドットずらした絵と、左向きの絵を別に持つ。
   LD_FRAME の下位 7 ビット：0〜63＝右へ（左の端は 8＋4×番号 ドット目）、64〜127＝左へ（260−4×（番号−64）ドット目）。 */
ld_run:
    subq.w #1,LD_WAIT
    bgt 9f
    move.w #LD_STEP,LD_WAIT
    moveq #0,%d0
    move.b LD_FRAME,%d0
    andi.w #127,%d0
    move.w %d0,%d4
    andi.w #7,%d4                   /* 絵の番号：右向き 0〜7、左向き 8〜15 */
    addq.b #1,LD_FRAME
    cmpi.w #64,%d0
    bhs 1f
    addq.w #2,%d0                   /* 右へ：置く列は（番号＋2）÷2、消す列はその左隣 */
    lsr.w #1,%d0
    move.w %d0,%d5
    subq.w #1,%d5
    bra 2f
1:  neg.w %d0                       /* 左へ：置く列は（65−（番号−64））÷2、消す列は絵のすぐ右 */
    addi.w #129,%d0
    lsr.w #1,%d0
    move.w %d0,%d5
    addq.w #8,%d5
    addq.w #8,%d4
2:  cmpi.w #39,%d5                  /* 向きを変えた直後は、消す列が画面の外になる */
    bhi 4f
    lsl.w #5,%d5
    addi.w #LD_RUNPOS,%d5
    lea VDATA,%a1
    move.w #1,VSTEP                 /* 1 語ごとに下へ 1 つ進む */
    move.w %d5,VADDR
    moveq #7,%d3
3:  move.w #0x00ff,(%a1)            /* 黒一色のタイル */
    nop
    dbra %d3,3b
4:  move.w %d0,%d1
    lsl.w #5,%d1
    addi.w #LD_RUNPOS,%d1
    lsl.w #7,%d4                    /* 絵 1 枚は 8×8 タイル＝128 バイト */
    lea ld_anim+10(%pc),%a0
    adda.w %d4,%a0
    moveq #8,%d2
    moveq #8,%d3
    bra ld_tiles_out
9:  rts
/* A0 の横 D2・縦 D3 のタイルの表を、VRAM の D1 から描く。D0〜D3・A0・A1 を壊す。横か縦が画面より大きい物は描かない。 */
ld_tiles_out:
    subq.w #1,%d2
    cmpi.w #39,%d2
    bhi 9f
    subq.w #1,%d3
    cmpi.w #31,%d3
    bhi 9f
    lea VDATA,%a1
    move.w #32,VSTEP                /* 1 語ごとに右へ 1 つ進む */
1:  move.w %d1,VADDR
    addq.w #1,%d1
    move.w %d2,%d0
2:  move.w (%a0)+,(%a1)
    nop
    dbra %d0,2b
    dbra %d3,1b
    move.w #1,VSTEP
9:  rts
/* 画面の配置を描く（LD_INIT の最初の値）。表示板、ゲームの固定の絵の順。動く絵は、すぐに 1 枚目が出るようにする。
   レジスターは全部壊す。 */
loading_draw:
    tst.b LD_SHOW                   /* 画面を出さずに読む間は何もしない。ゲームがこの処理を直接呼ぶ事がある（真説サムライスピリッツ 武士道烈伝） */
    beq 4f
    jsr fix_clear
    movea.l LD_LIST,%a2
    move.b 1(%a2),LD_FLAGS
    btst #0,LD_FLAGS
    bne 1f
    lea ld_board(%pc),%a0
    bsr ld_map
1:  movea.l LD_LIST,%a2
    addq.l #2,%a2
2:  moveq #3,%d0
    bsr logo_next
    beq 3f
    bsr ld_map
    bra 2b
3:  move.w #1,LD_WAIT
    clr.b LD_FRAME
    movea.l LD_LIST,%a2
    addq.l #2,%a2
    moveq #4,%d0
    bsr logo_next
    beq 4f
    move.l %a0,LD_ANIM
4:  rts
/* A0 の {VRAM の番地, 横, 縦, タイル…} を描く。 */
ld_map:
    move.w (%a0)+,%d1
    move.w (%a0)+,%d2
    move.w (%a0)+,%d3
    bra ld_tiles_out
/* 進み具合を描く（LD_GAUGE の最初の値）。中の横 128 ドットを、LOAD_POS の上位の語（0〜$80）と同じ長さだけ塗る。
   上下 2 段のタイルで出来ていて、塗りは 1 区切り 8 ドット。レジスターは全部壊す。 */
loading_gauge:
    tst.b LD_SHOW                   /* loading_draw と同じ理由 */
    beq 9f
    btst #1,LD_FLAGS
    bne 9f
    lea VDATA,%a0
    move.w #LD_GPOS,%d1
    moveq #1,%d5                    /* 上の段、下の段 */
    move.w #LD_GTILE,%d4            /* その段のタイルの頭：塗り 0〜8 ドット、左の端、右の端 */
    move.w #32,VSTEP
1:  move.w %d1,VADDR
    addq.w #1,%d1
    move.w %d4,%d0
    addi.w #9,%d0
    move.w %d0,(%a0)                /* 左の端 */
    move.w LOAD_POS,%d3
    moveq #15,%d2
2:  move.w %d3,%d0                  /* この区切りの塗り：残りを 0〜8 に収める */
    bpl 3f
    moveq #0,%d0
3:  cmpi.w #8,%d0
    bls 4f
    moveq #8,%d0
4:  add.w %d4,%d0
    move.w %d0,(%a0)
    subq.w #8,%d3
    dbra %d2,2b
    move.w %d4,%d0
    addi.w #10,%d0
    move.w %d0,(%a0)                /* 右の端 */
    addi.w #11,%d4
    dbra %d5,1b
    move.w #1,VSTEP
9:  rts
/* A2 の一覧から、次の種類 D0 の物を探す。A0＝その中身、A2＝続きの場所。無ければ Z=1。D1 を壊す。 */
logo_next:
1:  move.l (%a2)+,%d1
    bmi 2f
    movea.l (%a2)+,%a0
    cmp.l %d0,%d1
    bne 1b
    moveq #1,%d1
    rts
2:  subq.l #4,%a2                   /* 終わりの印の所にとどまる */
    moveq #0,%d1
    rts
/* $120000 の一覧が正しい形かを調べる。組が 64 個以内で終わり、番地が全部、本体の RAM（$1FFFFF まで）の偶数なら、正しいとみなす。
   絵の中身は $120000 より前にある事もある（KOF'98 は、選手を選んだ後の読み込みで $946A4 の絵を使う）。
   違えば空の一覧を使う。この場所はゲームが自分のデータに使う事があるので、ここへは書き込まない。D0〜D2・A0 を壊す。 */
logo_check:
    move.l #LOGO,LD_LIST
    lea LOGO+2,%a0
    moveq #63,%d2
1:  move.l (%a0)+,%d0
    cmpi.l #-1,%d0
    beq 3f
    subq.l #1,%d0
    cmpi.l #3,%d0
    bhi 2f
    move.l (%a0)+,%d1
    btst #0,%d1
    bne 2f
    cmpi.l #0x200000,%d1
    bhs 2f
    dbra %d2,1b
2:  move.l #logo_none,LD_LIST
    move.l LD_ANIM,%d0              /* ディスクの絵を指していた時だけ、BIOS の絵に戻す。ゲームが自分で決めた番地は変えない */
    subi.l #LOGO,%d0
    cmpi.l #LOGO_MAX,%d0
    bhs 3f
    move.l #ld_anim,LD_ANIM
3:  rts
logo_none:                          /* 空の一覧 */
    .word 0
    .long -1
