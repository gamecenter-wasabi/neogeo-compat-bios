/* ネオジオ CD（CDZ）の互換 BIOS の本体（68000）。CD-ROM を読み、IPL.TXT に書かれたファイルを各メモリーへ転送して、
   ゲームへ渡す。ゲームが $C004xx・$C005xx から呼ぶ処理は、公開資料（NeoGeo Development Wiki）の説明に従い、独自のコードで実装した。
   割り込みのレベル：垂直帰線＝1、CD（セクター・ドライブの通信）＝2、タイマー＝3。 */
    .cpu 68000
    .text
    .equ STACK,0x10f300             /* ゲームへ渡す時のスタック */
    .equ WD,0x300001                /* 監視タイマー */
    .equ LSPCMODE,0x3c0006
    .equ IRQACK,0x3c000c
    .equ VADDR,0x3c0000
    .equ VDATA,0x3c0002
    .equ VSTEP,0x3c0004
    .equ BG,0x401ffe
    .equ PALETTE,0x400000
    .equ RAM_END,0x200000           /* 主メモリーの終わり（2MB） */
    .equ AREA,0xe00000              /* 転送領域。中に見えるメモリーは A_KIND で選ぶ */

    /* CD 版だけにある制御レジスター（公開資料と MAME の neogeocd.cpp の説明による） */
    .equ IRQ_EN,0xff0002            /* CD の割り込みの許可：$0050＝通信、$0500＝セクター */
    .equ IRQ_EN2,0xff0004
    .equ CD_ACK,0xff000f            /* CD の割り込みの確認：$20＝セクター、$10＝通信、$08・$04＝ほか */
    .equ DMA,0xff0000               /* DMA のレジスターの基準。+$61 開始、+$64 元、+$68 先、+$6C 値、+$70 語数、+$7E 命令列 */
    .equ LC_REG,0xff0101            /* CD-ROM デコーダー LC8951 のレジスター番号 */
    .equ LC_DAT,0xff0103            /* 同、値。アクセスするたびに番号が 1 進む */
    .equ A_KIND,0xff0105            /* 転送領域の種類：0＝スプライト、1＝PCM、4＝Z80、5＝FIX */
    .equ SPR_OFF,0xff0111           /* 1＝スプライトを表示しない */
    .equ FIX_OFF,0xff0115           /* 1＝FIX を表示しない */
    .equ VIDEO_ON,0xff0119          /* 0＝画面を黒にする */
    .equ REGION,0xff011c
    .equ DRV_IN,0xff0161            /* ドライブからの 4 ビットと、ビット 4＝受け渡しの合図 */
    .equ DRV_OUT,0xff0163
    .equ DRV_CTL,0xff0165
    .equ VEC_RAM,0xff016d           /* 0＝例外ベクターは BIOS の物、0 以外＝RAM（ゲーム）の物 */
    .equ VEC_TO_BIOS,0x3a0003       /* 書くと、例外ベクターが BIOS の物になる */
    .equ VEC_TO_GAME,0x3a0013       /* 書くと、例外ベクターが RAM（ゲーム）の物になる */
    /* 例外ベクターの切り替え。エミュレーターによって見る番地が違う（NeoCD は $3A0003・$3A0013 だけ）ので、いつも両方へ書く。 */
    .macro VEC_BIOS
      move.b #0,VEC_RAM
      move.b #0,VEC_TO_BIOS
    .endm
    .macro VEC_GAME
      move.b #0xff,VEC_RAM
      move.b #0,VEC_TO_GAME
    .endm
    .equ A_ENABLE,0xff016f          /* 1＝BIOS が転送している間 */
    .equ CD_IRQ,0xff0181            /* 0＝CD の割り込みを止める */
    .equ Z80_RUN,0xff0183           /* 0＝Z80 と音源をリセット */
    .equ SPR_BANK,0xff01a1
    .equ PCM_BANK,0xff01a3

    /* ゲームと BIOS が共有する作業 RAM（公開資料の名前と番地） */
    .equ AU_READY,0x10f6d9          /* 1＝CD-DA の準備が出来ている。0＝曲の頭出し中 */
    .equ AU_LEFT,0x10f6e0           /* 曲の頭へ戻るまでの残り（垂直帰線の回数、1 語） */
    .equ LOAD_POS,0x10f690          /* 読み込みの進み具合。上位の語が 0〜$80 */
    .equ PAT_BASE,0x10f736          /* PAT を当てる時に足す PCM の番地÷256 */
    /* 真説サムライスピリッツ 武士道烈伝 は、CD の読み込みの手順を自分で持ち、BIOS の割り込み処理とは次の変数だけで
       やり取りする。BIOS の読み込みも同じ変数を使い、どちらからでも割り込み処理が動くようにする。 */
    .equ Q_OUT,0x10f650             /* 命令の待ち行列の、次に取り出す番号と、次に入れる番号 */
    .equ Q_IN,0x10f651
    .equ QUEUE,0x10f472             /* 命令：9＝CD_WANT から読む、5・6＝止める、14＝速さを変える（何もしない） */
    .equ CD_LEFT,0x10f688           /* 残りのセクター数 */
    .equ LOAD_STEP,0x10f68c         /* 1 セクターごとに LOAD_POS へ足す値 */
    .equ ROOT_SECS,0x10f6a6         /* ルートディレクトリのセクター数（1 語）と、位置の分・秒・フレーム（BCD）・0。同じゲームが、 */
    .equ ROOT_MSF,0x10f6a8          /* ファイルの一覧を自分で作る時に使う。0 だと何も読めず、次の読み込みで止まる */
    .equ LOADING,0x10fec4           /* 0 以外＝ゲームが自分で読み込みの手順をしている。転送領域を BIOS が切り替えてはいけない */
    .equ CD_MODEL,0x10fedf          /* 本体の種類。2＝ネオジオ CDZ。同じゲームが、読み込みの手順を選ぶのに使う */
    .equ VEC_COPY,0x110004          /* 0 番地へ読んだプログラムの、先頭 $800 バイトの控え。同じゲームが、ファイルを 1 つ読むたびに
                                       ここから例外ベクターを書き戻す */
    .equ CD_BUSY,0x10f6b6           /* 1＝読み込み中。最後のセクターで 0 に戻す */
    .equ CD_WANT,0x10f6c8           /* 次に欲しいセクターの分・秒・フレーム（BCD） */
    .equ SEC_KIND,0x10fe0f          /* セクターの転送先の種類（UP_KIND と同じ番号）。15＝SECBUF に置くだけ */
    .equ INDEX_N,0x10fe84           /* 読み込み中に、市販の CD かどうかを判定した回数（およそ 4 セクターに 1 回。1 バイト。一周したら INDEX_OK も 0 に戻す） */
    .equ INDEX_OK,0x10fe85          /* 市販の CD と判定した回数。ゲームが見る。いつも INDEX_N と同じにする（index_check の説明） */
    .equ SYSMODE,0x10fd80           /* ビット 7＝ゲームが垂直帰線を受け持っている */
    .equ REQ_NEXT,0x10fd81
    .equ REQ,0x10fdae
    .equ MODE,0x10fdaf
    .equ STAT,0x10fdac
    .equ START_FLAG,0x10fdb4
    .equ UP_KIND,0x10feda           /* UPLOAD の引数：種類・バンク・先・元・大きさ */
    .equ UP_BANK,0x10fedb
    .equ UP_DEST,0x10fef4
    .equ UP_SRC,0x10fef8
    .equ UP_SIZE,0x10fefc

    /* この BIOS だけが使う変数。73 本の記録で、$10FB00〜$10FBFF に書くのは全体を消す 1 本だけだった。
       $10FB80〜$10FBE3 は、保存・読み込みの失敗の案内の画面が使う（card_ask.s の CE_VARS）。 */
    .equ CD_PEND,0x10fb00           /* 1＝CD_TX の命令をまだ送っていない */
    .equ CD_TAIL,0x10fb6f           /* 命令を送った後の、残りの通信の回数。0 になるまで、cdda_tick は CD の割り込みを止めない。返事の検査の値が合わなくても、送り終われば数える */
    .equ CD_LOAD,0x10fb01           /* 1＝ファイルを読み込んでいる間 */
    .equ CD_TX,0x10fb02             /* 送る命令（4 ビットずつ 10 個） */
    .equ CD_RX,0x10fb0c             /* 正しく受け取った最後の返事（同じ形） */
    .equ CD_TMP,0x10fb16            /* 受け取り中の返事 */
    .equ CD_SEQ,0x10fb20            /* 検査の値が合った返事を受け取った回数 */
    .equ CD_TICK,0x10fb22           /* 通信の割り込みの回数。75 で 1 秒 */
    .equ CD_LBA,0x10fb28            /* 読み始める位置（セクター番号）。1 セクター読むごとに 1 進む */
    .equ CD_ASK,0x10fb2c            /* 読み込み中にドライブへ聞く内容の順番（下位 2 ビット） */
    .equ VBL_WAIT,0x10fb2e          /* 垂直帰線の割り込みで 0 に戻る */
    .equ AU_STATE,0x10fb2f          /* 0＝止まっている、1＝再生が始まるのを待つ、2＝再生中 */
    .equ AU_CMD,0x10fb30
    .equ AU_TRACK,0x10fb31          /* トラック番号（BCD） */
    .equ AU_SEQ,0x10fb32
    .equ AU_MAIL,0x10fb34           /* Z80 が CD-DA の命令を書く場所（転送領域の番地）。0＝使わない */
    .equ AU_VEC,0x10fb24            /* 「待つ」命令の間に預かる、ゲームの垂直帰線のベクター。0＝預かっていない */
    .equ AU_KEEP,0x10fb66           /* 0 以外＝鳴っている途中で止めた事がある。再開しても、曲の残り時間（AU_LEFT）を入れ直さない。
                                       新しい曲を始める時と、ゲームを始める時に 0 に戻す */
    .equ AU_LOCK,0x10fb67           /* 0 以外＝ゲームが呼んだ CD-DA の命令を処理している間。cdda_tick と irq_drive は、何もせずに次の回を待つ */
    .equ AU_FIRST,0x10fb3c          /* 0＝ゲームが始まってから、CD-DA の命令がまだ来ていない */
    .equ SP_ON,0x10fb3e             /* 1＝起動画面を動かしている間 */
    .equ UP_BUSY,0x10fb3f           /* 1＝ゲームが呼んだ UPLOAD の転送中 */
    .equ LD_ON,0x10fb3d             /* 1＝ローディング画面を出している間（loading.s） */
    .equ TOC_LAST,0x10fb38          /* 最後のトラック（BCD） */
    .equ TOC_OK,TOC+2               /* 1＝一覧を全部読めた。0＝途中で返事が来なかった曲がある（使い回さない） */
    .equ TOC_DATA,0x10fb6c          /* 1＝1 曲目がデータ（ゲームのディスク）、0＝音楽 CD */
    .equ PL_ON,0x10fb6d             /* 1＝CD プレーヤーの画面（player.s）。ドライブに今の位置を聞き続ける。2＝位置と、曲の番号を交互に聞く */
    .equ PL_WANT,0x10fb6e           /* 0 以外＝起動し直した後、ゲームを始めずに CD プレーヤーへ行く */
    .equ DIR_N,0x10fb3a             /* DIRTAB の件数 */
    .equ DIR_MORE,0x10fb39          /* 1＝DIRTAB に入り切らなかったファイルがある */
    .equ ROOT_LBA,0x10fb54          /* ルートディレクトリの位置と、セクター数 */
    .equ ROOT_LEN,0x10fb58

    .equ DIR_BUF,0x10fb68           /* 起動の時に、ルートディレクトリの全体を置いた番地。0＝置いていない（1 セクターずつ CD から読む） */
    .equ DIR_ALL,0x20000            /* 起動の時だけ、ルートディレクトリ全体を置く所（最大 256 セクター、$20000〜$9FFFF）。ゲームのファイルを読む前に消す（dir_drop） */
    .equ PAT_REM,0x10fb5c           /* PAT：前のセクターの終わりで余ったバイト数。負＝終わりの印まで読んだ */
    .equ PAT_END,0x10fb60           /* PAT：読んでよい範囲の終わり。0＝決めない（全体が RAM にある時） */

    .equ NAME,0x10fb40              /* 比べるファイル名（16 バイト、余りは 0） */
    .equ ERR,0x10fb50               /* 止まった理由の番号 */
    /* 大きな表は、公開資料で CD の BIOS が使うとされる $110000〜$11FFFF に置く。 */
    .equ SECBUF,0x111204            /* 読んだセクター（2048 バイト） */
    .equ DIRTAB,0x111a10            /* ルートディレクトリの一覧。1 件 32 バイト：名前 16・位置 4・大きさ 4・RAM の番地 4・予備 4 */
    .equ DIR_MAX,512                /* DIRTAB に入る数。入り切らないファイルは、必要な時にルートディレクトリから探す（files_find） */
    .equ DIRNEW,0x11be20            /* その時に見つけた物を入れる場所。loading.s の LD_FIX と LD_PAL の間 */
    .equ DIRNEW_MAX,39              /* その件数。終わりは $11C300 */
    .equ FILETAB,0x11c820           /* 読み込むファイルの一覧。1 件 32 バイト：名前 16・種類 1・バンク 1・先 4・DIRTAB の番地 4 */
                                    /* 206 件まで入る（次の TOC は $11E200）。IPL.TXT は 2048 バイトまで読むので、いちばん短い行でも 190 件以下 */
    .equ TOC,0x11e200               /* トラックごとの開始位置（分・秒・フレーム・0）。番号×4。1〜99 と、最後のトラックの終わり */
    .equ F_KIND,16
    .equ F_BANK,17
    .equ F_DEST,18
    .equ F_DIR,22
    .equ D_LBA,16
    .equ D_SIZE,20
    .equ D_RAM,24

    /* 内蔵バックアップ RAM（8KB）。奇数番地だけにデータがある。本物の BIOS で作ったセーブも読めるように、同じ配置にする。 */
    .equ CARD,0x800001              /* 見出し：+$1A・+$1C＝表の検査の値、+$1E＝名前の有無、+$20 から名前 16 文字、+$40 から目印、+$60＝地域 */
    .equ CDIR,CARD+0x80             /* ファイルの一覧 128 件。1 件は 1 番地おきに {番号（$FF＝空き）, ゲームの番号の上位, 下位, 最初の区画} */
    .equ CFAT,CARD+0x480            /* 区画のつながりの表 128 個：0＝空き、1＝最後、2＝管理用、3 以上＝次の区画 */
    .equ CFAT2,CARD+0x580           /* その控え */
    /* 区画は 64 バイト。番地は CARD＋番号×128。0〜12 番は上の管理用の場所 */
    /* ゲームがカードの処理に渡す変数（公開資料の名前：BIOS_CARD_…） */
    .equ C_BYTES,8192               /* バックアップ RAM の大きさ。1 区画 64 バイト × 128 */
    .equ C_LAST,127                 /* 最後の区画の番号（一覧の件数−1 と同じ） */
    .equ C_FIRST,13                 /* 0〜12 番は管理用 */
    .equ C_FATS,128
    .equ C_KIND,5                   /* 見出しに書く種類・番地の範囲の上位・版の値 */
    .equ C_RANGE,0x40
    .equ C_VER,2
    .equ C_CMD,0x10fdc4
    .equ C_ANS,0x10fdc6
    .equ C_PTR,0x10fdc8
    .equ C_SIZE,0x10fdcc
    .equ C_GAME,0x10fdce
    .equ C_SUB,0x10fdd0

    /* 例外ベクター（64 個）。番地は上のレベルの説明と対応する。 */
    .long STACK,reset
    .rept 19
    .long fault
    .endr
    /* 割り込みは、入口表の番地を指す。このベクターから入口表の飛び先を読み取るゲームがある（真説サムライスピリッツ 武士道烈伝）。 */
    .long 0xc004f2,0xc004ec,0xc004e6,0xc004e0,0xc004da,0xc00438
    .rept 37
    .long fault
    .endr

    .macro ABS_JMP target
      .word 0x4ef9
      .long \target
    .endm
    /* ゲームが決められた番地から呼ぶための入口表 */
    .org 0x402,0xff
    .rept 9
    ABS_JMP reset
    .endr
    .org 0x438,0xff
    ABS_JMP irq_vblank              /* 438 */
    ABS_JMP nothing
    ABS_JMP sys_return              /* 444 */
    ABS_JMP sys_io                  /* 44A */
    ABS_JMP credit_check            /* 450 */
    ABS_JMP nothing                 /* 456 */
    ABS_JMP nothing                 /* 45C */
    ABS_JMP nothing                 /* 462 */
    ABS_JMP card                    /* 468 */
    ABS_JMP ce_card_error           /* 46E：カードの失敗の後始末（card_ask.s） */
    .rept 13
    ABS_JMP nothing
    .endr
    .org 0x4c2,0xff
    ABS_JMP fix_clear               /* 4C2 */
    ABS_JMP sprites_clear           /* 4C8 */
    ABS_JMP mess_out                /* 4CE */
    ABS_JMP controller_setup        /* 4D4 */
    ABS_JMP irq_timer               /* 4DA */
    ABS_JMP irq_cd4                 /* 4E0 */
    ABS_JMP irq_cd3                 /* 4E6 */
    ABS_JMP irq_drive               /* 4EC */
    ABS_JMP irq_sector              /* 4F2 */
    .rept 7
    ABS_JMP nothing                 /* 4F8〜51C：本物でも何もしない */
    .endr
    .org 0x522,0xff
    .rept 5
    ABS_JMP trap_return             /* 522〜53A：TRAP 命令 */
    .endr
    ABS_JMP nothing                 /* 540 */
    ABS_JMP upload                  /* 546 */
    ABS_JMP nothing                 /* 54C */
    ABS_JMP loadfile                /* 552 */
    ABS_JMP nothing                 /* 558 */
    ABS_JMP reset_player            /* 55E：CD プレーヤーへ */
    ABS_JMP loadfilex               /* 564 */
    ABS_JMP cdda_command            /* 56A */
    ABS_JMP video_enable            /* 570 */
    ABS_JMP nothing                 /* 576 */
    ABS_JMP cdd_mode                /* 57C */
    ABS_JMP start_game              /* 582 */
    ABS_JMP nothing                 /* 588 */
    /* 58E〜6FC：本物も、初めの 2 つのほかは何もしない。初めの 2 つは、電源を入れた後の処理に似ているが、役割は確認していない（呼ぶゲームは見つかっていない）。 */
    .rept 62
    ABS_JMP nothing
    .endr

    /* $2000〜$42FF は、組み立てた後に tables.py が表を入れる（角度・距離・正弦と、$4200 から乱数の表） */
    .org 0x2000,0xff
    .org 0x4300,0xff
    .include "mess_out.s"           /* MESS_OUT（MVS 版と共有） */

    /* 処理の本体。番地が決められている表より後ろに置く。 */
    .org 0x5000,0xff
/* 電源投入時に呼ばれる。ハードウェアと作業 RAM を初期状態にし、CD を読んでゲームへ渡す。戻らない。 */
reset:
    moveq #1,%d7                    /* 起動画面を出す */
    bra 1f
reset_player:                       /* ゲーム中の A+B+C+スタートと、ゲームが $C0055E を呼んだ時：起動画面を出さず、CD プレーヤーへ */
    moveq #-1,%d7
    bra 1f
reset_quick:                        /* 案内の画面から起動し直す時：起動画面を出さない */
    moveq #0,%d7
    bra 1f
/* CD プレーヤーのスタートから起動し直す時：起動画面を出さない。曲の一覧が全部読めていれば、使い回せるように、
   最後の曲の番号と TOC_DATA を、作業 RAM を消しても残る一覧の 0 番目（曲の番号は 1 からなので使っていない）に移す。
   ほかの入り口では 0 番目を 0 にして、必ず全部読み直す。ゲームが一覧を書き換えている事があるため。 */
reset_same_disc:
    move.w #0x2700,%sr
    moveq #0,%d7
    tst.b TOC_OK
    beq 1f
    move.b TOC_LAST,TOC
    move.b TOC_DATA,TOC+1
    bra 2f
1:  move.w #0x2700,%sr
    clr.b TOC
2:
    movea.l #STACK,%sp
    move.b #0,WD
    VEC_BIOS
    move.b #0,CD_IRQ
    move.w #0,IRQ_EN
    move.b #0,VIDEO_ON
    move.b #1,SPR_OFF
    move.b #1,FIX_OFF
    move.b #0,A_ENABLE              /* ゲームが転送の途中だった時のために、4 つのメモリーを元の回路へ戻す */
    move.b #0,0xff0141              /* スプライト */
    move.b #0,0xff0143              /* PCM */
    move.b #0,0xff0147              /* Z80 */
    move.b #0,0xff0149              /* FIX */
    move.b #0,Z80_RUN
    move.b #0,0xff0167              /* ドライブのリセット */
    move.b #0,0x3a0001              /* 影を消す */
    move.b #0,0x3a000f              /* 色テーブルのバンク 0 */
    move.w #0,LSPCMODE
    move.w #7,IRQACK
    lea 0x100000,%a0                /* 作業 RAM 64KB を 0 にする */
    move.w #0x3fff,%d0
1:  clr.l (%a0)+
    move.b #0,WD
    dbra %d0,1b
    bsr palette_clear
    bsr fix_clear
    bsr sprites_clear
    tst.b %d7
    smi PL_WANT
    ble 1f
    jsr splash_start
1:
    /* 地域：レジスターの上位バイトを反転した下位 3 ビット。0＝日本、1＝米国、2＝欧州 */
    move.w REGION,%d0
    lsr.w #8,%d0
    not.b %d0
    andi.b #7,%d0
    cmpi.b #2,%d0
    bls 1f
    moveq #2,%d0
1:  move.b %d0,0x10fd83
    move.b #2,CD_MODEL
    move.l #0x10ff00,0x10fdbe       /* 表示命令の待ち行列は空 */
    bsr controller_setup
    jsr loading_reset
    bsr card_boot
    /* CD の割り込みを使えるようにする */
    move.b #0x3c,CD_ACK
    move.b #1,DRV_CTL
    move.b #1,0xff0167
    bsr cd_idle_packet
    move.w #0x0731,IRQ_EN2
    move.w #0x0050,IRQ_EN
    move.b #1,CD_LOAD               /* 起動が済むまで、CD の割り込みを止めない */
    move.b #1,CD_IRQ
    move.w #0x2000,%sr
    tst.b SP_ON                     /* 起動画面を出していない＝ゲーム中か案内の画面から来た */
    bne 1f
    moveq #6,%d0                    /* 命令 6：一時停止。ドライブは起動し直しても止まらず、前のゲームの曲を読み込みの間も鳴らし続けるため */
    moveq #0,%d1
    bsr cd_send
    moveq #2,%d0                    /* 命令が送られて、返事が来るまで（通信 2 回分） */
    bsr cd_wait_seq
1:
    bsr toc_same                    /* CD プレーヤーから、同じディスクのまま来た時は、残っている一覧を使う */
    beq 1f
    bsr toc_read                    /* 起動画面の裏で読む。画面の長さが曲の数で変わらないようにするため */
1:  jsr splash_end
    /* 本物は、起動画面の処理に使った値がゲームの作業 RAM に残ったまま、ゲームを読み込む。
       戦国伝承は $100080 の語を初期化せずにデモの番号として使うので、本物が残す値（記録した値は $0081）と同じにする。
       0 のままだと、交互に流れる 2 種類のデモの順番が逆になる。起動画面を省く再起動でも、同じ値にそろえる。 */
    move.w #0x0081,0x100080
    tst.b TOC_LAST
    bne 1f
    lea msg_no_disc(%pc),%a0        /* ディスクが無い：入れられるまで待つ */
    bra disc_wait
1:  tst.b PL_WANT                   /* 音楽 CD か、プレーヤーへ行く起動なら、ゲームを読まない */
    bne 2f
    tst.b TOC_DATA
    bne 1f
2:  jmp player_main
1:  bsr dir_read
    jsr loading_logo
    bsr ipl_parse
    move.b #1,LD_SHOW
    bsr load_all
/* 読み終わったゲームを始める。電源投入の最後と、ゲームが $C00582 を呼んだ時に来る。戻らない。 */
start_game:
    move.w #0x2700,%sr
    movea.l #STACK,%sp
    clr.b AU_LOCK                   /* CD-DA の命令の処理の途中で、割り込みからここへ来た時のために消す。残ると、通信が止まったままになる */
    bsr vector_release              /* ゲームから来た時に預かっていれば、先に戻す（理由は sys_return）。電源投入の時は 0 で、何もしない */
    VEC_BIOS
    bsr sprites_clear
    bsr fix_clear
    bsr palette_clear
    move.b #0,FIX_OFF
    move.b #0,SPR_OFF
    move.b #1,VIDEO_ON
    move.b #0xff,Z80_RUN            /* ゲームの Z80 のプログラムを動かし始める */
    clr.w SYSMODE                   /* 次に渡す要求は 0（初期化） */
    clr.b MODE
    clr.b CD_LOAD
    clr.b AU_STATE
    clr.b AU_KEEP
    clr.b AU_FIRST
    move.b #1,AU_READY
    /* CD-DA の命令を Z80 から受け取る場所。見出しの $107（ビット 7 を除く）が 0・1 なら Z80 の $FEF8、
       2 以上なら $13A の語が番地。0 なら使わない。 */
    move.l #AREA+2*0xfef8,%d1
    move.b 0x107,%d0
    andi.b #0x7f,%d0
    cmpi.b #1,%d0
    bls 1f
    moveq #0,%d1
    move.w 0x13a,%d1
    beq 1f
    add.l %d1,%d1
    addi.l #AREA,%d1
1:  move.l %d1,AU_MAIL
    /* ソフトディップの初期値。見出しの $116 から、地域ごとの番地が並ぶ。先頭 16 バイトは名前。 */
    moveq #0,%d0
    move.b 0x10fd83,%d0
    lsl.w #2,%d0
    lea 0x116,%a0
    movea.l (%a0,%d0.w),%a0
    lea 16(%a0),%a0
    lea 0x10fd84,%a1
    move.l (%a0)+,(%a1)+            /* 時間・回数の項目 6 バイト */
    move.w (%a0)+,(%a1)+
    moveq #9,%d1
2:  move.b (%a0)+,%d0               /* 残り 10 項目は、上位 4 ビットが初期値 */
    lsr.b #4,%d0
    move.b %d0,(%a1)+
    dbra %d1,2b
/* 要求の番号を決めてゲームの USER（$122）へ進む。start_game と sys_return から来る。
   REQ_NEXT が 0 なら要求 0（初期化）、それ以外は要求 2（デモとタイトル。家庭用は 3 を使わない）。 */
enter_user:
    move.w #0x2700,%sr
    movea.l #STACK,%sp
    VEC_BIOS
    bclr #7,SYSMODE
    moveq #0,%d0
    tst.b REQ_NEXT
    beq 1f
    moveq #2,%d0
    move.b #1,MODE
1:  move.w %d0,-(%sp)
    clr.l 0x10fdb6
    clr.l 0x10fdba
    move.w #7,IRQACK
    move.w #0x2000,%sr
    move.b #3,0x320000              /* 音源の初期化（公開資料の命令 3） */
    bsr wait_vblank
    bsr wait_vblank
    bsr wait_vblank
    move.w #0x2700,%sr
    move.w (%sp)+,%d0
    move.b %d0,REQ
    ori.b #0x80,%d0
    move.b %d0,SYSMODE
    VEC_GAME                        /* ここから、割り込みはゲームのベクターへ */
    bsr clear_data_regs
    move.b REQ,%d0
    lea 0x108000,%a5                /* 公開資料の BIOS の作業 RAM の基準 */
    /* 餓狼伝説は、A4 を決めないうちに clr.b $1F(a4) を行う。前の処理の値が残っていると、ゲームの作業 RAM が変わるので、
       A4 には BIOS の ROM の中の番地を入れておく。(a4) からの差で届く範囲（前後 32 KiB）も、全部 ROM の中。
       本物も、デモへ渡す時の A4 は、作業 RAM の外を指す（MVS・AES・CD で測った）。 */
    lea 0xc10000,%a4
    jmp 0x122
/* ゲームの処理を呼ぶ直前に、D0〜D7 を 0 にする。上位のビットに前の値が残ると動きが変わるゲームがある。 */
clear_data_regs:
    moveq #0,%d0
    moveq #0,%d1
    moveq #0,%d2
    moveq #0,%d3
    moveq #0,%d4
    moveq #0,%d5
    moveq #0,%d6
    moveq #0,%d7
    rts
/* ゲームが要求の処理を終えた時に呼ぶ。次の要求を決めて、もう一度ゲームへ渡す。戻らない。 */
sys_return:
    move.w #0x2700,%sr
    movea.l #STACK,%sp
    /* 「待つ」命令の曲が鳴り始める前にここへ来た時は、預かったゲームの垂直帰線のベクターを先に戻す。
       BIOS のベクターへ切り替えた後に曲が鳴り始めると、cdda_tick が戻そうとする値は、エミュレーターによっては
       ゲームの RAM に届かない（MAME では届き、NeoCD では届かなかった）。届かないと、次の題名の画面で
       ゲームの垂直帰線の処理が 1 回も呼ばれずに止まる（Karnov's Revenge のゲームオーバーの後）。 */
    clr.b AU_LOCK                   /* 理由は start_game と同じ */
    bsr vector_release
    VEC_BIOS
    bclr #7,SYSMODE
    move.w #0x4000,LSPCMODE         /* タイマー割り込みを止める */
    move.l #0x10ff00,0x10fdbe
    clr.b 0x10fdc2
    move.b #2,REQ_NEXT
    bra enter_user

/* 未処理の例外。背景を赤にして止まる。 */
fault:
    move.w #0x2700,%sr
    move.b #1,ERR
/* 続けられない時に来る。理由の番号は ERR：1＝プログラムの異常、2＝ゲームのディスクではない、3＝IPL.TXT が無い、
   4＝読み込めない。1 は止まったままにし、ほかはドライブの状態が変わるのを待つ。 */
halt:
    lea msg_disc_error(%pc),%a0
    cmpi.b #1,ERR
    bne disc_wait
    lea msg_fault(%pc),%a0
    bsr message
1:  move.b #0,WD
    bra 1b
/* A0 の案内を出し、ドライブの状態が変わったら（ディスクが入った時など）最初から起動し直す。戻らない。
   目次を聞いて調べてはいけない：MAME は、起動した後に入れたディスクの目次を聞くと異常終了する。 */
disc_wait:
    bsr message
    clr.b AU_STATE
    clr.b CD_BUSY
    move.b Q_IN,Q_OUT               /* ゲームが待ち行列に残した命令を捨てる */
    move.b #1,CD_LOAD
    move.w #0x0731,IRQ_EN2
    move.w #0x0050,IRQ_EN
    move.b #1,CD_IRQ
    move.w #0x2000,%sr
    moveq #0,%d2                    /* 同じ状態が続いた回数 */
1:  move.b CD_RX,%d3
    moveq #1,%d0
    bsr cd_wait_seq
    cmp.b CD_RX,%d3
    beq 2f
    cmpi.w #150,%d2                 /* 2 秒続いて落ち着いた後の変化だけを見る */
    bhs reset_quick
    moveq #0,%d2
    bra 1b
2:  cmpi.w #150,%d2
    bhs 1b
    addq.w #1,%d2
    bra 1b
/* A0 の案内だけの画面にする。ゲームの途中からも来るので、音・スプライト・文字の絵を全部入れ替える。
   割り込みは止めたまま戻る。案内の形：{FIX の表の番地, 文字…, 0} の繰り返しで、番地 0 で終わる。 */
message:
    move.w #0x2700,%sr
    movea.l (%sp)+,%a5              /* 戻り先を取り出して、スタックを作り直す */
    movea.l #STACK,%sp
    VEC_BIOS
    move.b #0,VIDEO_ON
    move.b #0,Z80_RUN
    move.b #1,SPR_OFF
    move.b #0,0x3a000f              /* 色テーブルのバンク 0 */
    clr.b LD_ON
    clr.b UP_BUSY
    move.b #0,A_ENABLE              /* 転送の途中で来た時のために、4 つのメモリーを全部元の回路へ戻す */
    move.b #0,0xff0141              /* スプライト */
    move.b #0,0xff0143              /* PCM */
    move.b #0,0xff0147              /* Z80 */
    move.b #0,0xff0149              /* FIX */
    move.l %a0,-(%sp)
    move.l #0x20*64,%d0             /* 字は、タイルの番号＝文字コードになる所へ置く */
    lea font_tiles,%a0
    move.l #96*32,%d1
    bsr fix_upload
    move.l #0xff*64,%d0             /* fix_clear が使う $0FF は空白にする */
    lea font_tiles,%a0
    moveq #32,%d1
    bsr fix_upload
    bsr palette_clear
    bsr fix_clear
    movea.l (%sp)+,%a0
    move.w #0x7fff,PALETTE+2        /* 色の組 0 の 1 番：白 */
    move.w #0x8002,BG               /* 背景：とても暗い青 */
    move.w #32,VSTEP                /* 横に進む */
1:  move.w (%a0)+,%d0
    beq 3f
    move.w %d0,VADDR
2:  moveq #0,%d0
    move.b (%a0)+,%d0
    beq 4f
    move.w %d0,VDATA
    bra 2b
4:  move.l %a0,%d0                  /* 次の番地は偶数にそろえてある */
    addq.l #1,%d0
    bclr #0,%d0
    movea.l %d0,%a0
    bra 1b
3:  move.w #1,VSTEP
    move.b #0,FIX_OFF
    move.b #1,VIDEO_ON
    jmp (%a5)
/* A0 の D1 バイトを、FIX の転送領域の D0 へ転送する。D0〜D3・A0〜A4 を壊す。 */
fix_upload:
    move.b #1,UP_KIND
    move.l %d0,UP_DEST
    move.l %a0,UP_SRC
    move.l %d1,UP_SIZE
    move.b UP_BUSY,-(%sp)           /* 垂直帰線の cdda_tick が、途中で転送領域を切り替えないようにする */
    move.b #1,UP_BUSY
    bsr bus_take
    bsr upload_copy
    bsr bus_release
    move.b (%sp)+,UP_BUSY
    rts
/* 案内の 1 行。横 40 文字の中央に置く。row＝上からの行、len＝文字数。FIX の表は $7000 から縦に 32 個ずつ並ぶ。 */
    .macro LINE row,len,text
    .word 0x7000+((40-\len)/2)*32+\row
    .asciz "\text"
    .even
    .endm
msg_no_disc:
    LINE 13,18,"INSERT A GAME DISC"
    LINE 16,11,"AND RESTART"
    .word 0
msg_disc_error:
    LINE 13,27,"THIS DISC CANNOT BE STARTED"
    LINE 16,27,"CHANGE THE DISC AND RESTART"
    .word 0
msg_fault:
    LINE 13,20,"THE GAME HAS STOPPED"
    LINE 16,16,"RESTART THE GAME"
    .word 0
    .even
trap_return:
    rte
irq_timer:
    move.w #2,IRQACK
    move.b #0,WD
    rte
irq_cd3:
    move.b #8,CD_ACK
    rte
irq_cd4:
    move.b #4,CD_ACK
    rte
/* 垂直帰線の割り込み。BIOS が動いている間と、ゲームが SYSMODE のビット 7 を 0 にしている間に来る。 */
irq_vblank:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    bsr read_pads
    bsr cdda_tick
    bsr mess_out
    jsr loading_tick
    tst.b SP_ON
    beq 1f
    jsr splash_tick
1:  clr.b VBL_WAIT
    move.b #0,WD
    move.w #4,IRQACK
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rte
/* 次の垂直帰線まで待つ。 */
wait_vblank:
    move.b #1,VBL_WAIT
1:  tst.b VBL_WAIT
    bne 1b
    rts

/* ゲームが垂直帰線ごとに呼ぶ（SYSTEM_IO）。入力・開始ボタン・CD-DA を処理する。レジスターは全部戻す。 */
sys_io:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    bsr read_pads
    bsr reset_check
    bsr start_check
    bsr cdda_tick
    move.b #0,WD
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
/* A・B・C を押したまま、スタートかセレクトが押された瞬間を調べる。sys_io から、入力を読んだ直後に呼ばれる。1P・2P のどちらでもよい。
     スタート：CD プレーヤーの画面へ行く。そこでスタートを押すと、ディスクを読み直してゲームを始める。
     セレクト：ゲームが SYSTEM_RETURN を呼んだ時と同じ処理へ進み、デモとタイトルへ戻る。
   当てはまる時は、呼び出し元へ戻らない（進んだ先で、スタックと割り込みを初めの状態にする）。
   当てはまらない時は、D0・D2 だけを壊して戻る。A0 は、この後でゲームへ渡る値が変わらないように使わない。
   CD-DA の準備中（曲のくり返しを除く）と読み込み中は受け付けない。途中でやめると、読み込み中を示す変数が残り、曲の処理が止まったままになるため。
   本物が見るのは AU_READY と CD_BUSY だけ。残りは、この BIOS の読み込みの処理に合わせて足した。 */
reset_check:
    tst.b AU_READY
    beq 9f
    move.b CD_BUSY,%d0
    or.b CD_LOAD,%d0
    or.b UP_BUSY,%d0
    or.b LOADING,%d0
    bne 9f
    move.b Q_OUT,%d0                /* ゲームが頼んだ、ドライブへの命令が残っている */
    cmp.b Q_IN,%d0
    bne 9f
    moveq #0,%d2                    /* 押された瞬間のうち、A・B・C を押している人の分だけを残すマスク */
    moveq #0x70,%d0                 /* ビット 4〜6＝A・B・C */
    and.b 0x10fd96,%d0              /* 1P の、押している間 1 のボタン */
    cmpi.b #0x70,%d0
    bne 1f
    moveq #3,%d2                    /* 1P の開始・セレクト */
1:  moveq #0x70,%d0
    and.b 0x10fd9c,%d0              /* 2P */
    cmpi.b #0x70,%d0
    bne 2f
    ori.b #12,%d2                   /* 2P の開始・セレクト */
2:  and.b STAT+1,%d2                /* 押された瞬間。ビット 0・2＝スタート、1・3＝セレクト */
    moveq #5,%d0
    and.b %d2,%d0
    bne reset_player                /* 両方が同時なら、本物と同じくスタートを先に見る */
    tst.b %d2
    bne sys_return
9:  rts
/* 開始ボタンが押された瞬間に、ゲームの PLAYER_START（$128）を呼ぶ。START_FLAG のビット 0＝1P、ビット 1＝2P。
   起動の途中（MODE＝0）と、曲の頭出し中（くり返しを除く）は呼ばない。 */
start_check:
    tst.b MODE
    beq 9f
    tst.b AU_READY
    beq 9f
    move.b STAT+1,%d0
    moveq #0,%d1
    btst #0,%d0
    beq 1f
    addq.b #1,%d1
1:  btst #2,%d0
    beq 2f
    addq.b #2,%d1
2:  tst.b %d1
    beq 9f
    move.b %d1,START_FLAG
    bsr clear_data_regs
    move.b START_FLAG,%d0           /* 本物と同じく、D0 に始めたい人（上位は 0）、A5 に $108000 を入れて呼ぶ。A5 は sys_io が戻す */
    lea 0x108000,%a5
    jsr 0x128
9:  rts
    .include "pads.s"
/* 家庭用にはクレジットが無いので、要求された数をそのまま認める。 */
credit_check:
nothing:
    rts
/* D0 のビット 0＝FIX、1＝スプライト、2＝画面全体。1 なら表示する。レジスターは戻す。 */
video_enable:
    movem.l %d0-%d1,-(%sp)
    move.b %d0,%d1
    not.b %d1
    andi.b #1,%d1
    move.b %d1,FIX_OFF
    lsr.b #1,%d0
    move.b %d0,%d1
    not.b %d1
    andi.b #1,%d1
    move.b %d1,SPR_OFF
    lsr.b #1,%d0
    andi.b #1,%d0
    move.b %d0,VIDEO_ON
    movem.l (%sp)+,%d0-%d1
    rts

/* ---- ドライブとの通信 ---- */
/* 75 分の 1 秒ごとの割り込み。返事 10 個を受け取り、CD_TX の 10 個を送る（1 個は 4 ビット）。
   DRV_CTL のビット 0 を 0→1 と動かすたびに次の 1 個へ進み、DRV_IN のビット 4 が 0・1 と変わるのを待って確かめる。 */
irq_drive:
    move.b #0x10,CD_ACK
    movem.l %d0-%d4/%a0-%a3,-(%sp)
    addq.w #1,CD_TICK
    tst.b AU_LOCK                   /* CD_TX を書いている途中かもしれない。この回は通信せず、次の回に送る */
    bne 9f
    lea DRV_IN,%a1
    lea DRV_CTL,%a2
    btst #4,(%a1)
    beq 9f
    lea CD_TMP,%a0
    moveq #9,%d2
1:  move.b #2,(%a2)
    bsr drive_low
    bne 9f
    andi.b #15,%d0
    move.b %d0,(%a0)+
    move.b #3,(%a2)
    bsr drive_high
    bne 9f
    dbra %d2,1b
    /* 検査の値：9 個の合計＋5 を反転した下位 4 ビット。合わない返事は捨てる。 */
    lea CD_TMP,%a0
    bsr packet_sum
    cmp.b (%a0),%d0
    bne 3f
    move.l CD_TMP,CD_RX
    move.l CD_TMP+4,CD_RX+4
    move.w CD_TMP+8,CD_RX+8
    addq.w #1,CD_SEQ
    tst.b PL_ON
    beq 3f
    jsr player_rx                   /* CD プレーヤーに、今の位置を渡す */
3:  bsr queue_take
    lea CD_TX,%a0
    moveq #9,%d2
4:  move.b (%a0)+,DRV_OUT
    move.b #0,(%a2)
    move.b #2,(%a2)
    bsr drive_low
    bne 9f
    move.b #1,(%a2)
    move.b #3,(%a2)
    bsr drive_high
    bne 9f
    dbra %d2,4b
    /* MAME 0.276 では、命令を送った直後に通信を止めると、命令の実行が次の通信まで遅れる事がある。
       命令を送り終えたら、さらに 2 回通信する。続けて命令を送った時は、数え直す（1 回でも直った。通信の失敗に備えて 1 回足した） */
    moveq #2,%d2
    tst.b CD_PEND
    bne 5f
    move.b CD_TAIL,%d2
    beq 5f
    subq.b #1,%d2
5:  move.b %d2,CD_TAIL
    bsr cd_idle_packet            /* 命令は 1 回だけ送り、次からは「状態を聞く」に戻す */
    clr.b CD_PEND                   /* cd_idle_packet が印を立てるので、その後で消す */
9:  movem.l (%sp)+,%d0-%d4/%a0-%a3
    rte
/* ゲームが待ち行列に入れた命令を 1 つ取り出し、CD_TX に入れる。D0〜D2・A0 を壊す。 */
queue_take:
    moveq #0,%d0
    move.b Q_OUT,%d0
    cmp.b Q_IN,%d0
    beq 9f
    addq.b #1,Q_OUT
    lea QUEUE,%a0
    move.b (%a0,%d0.w),%d0
    cmpi.b #9,%d0
    beq 1f
    subq.b #5,%d0
    subq.b #2,%d0
    bcc 9f
    moveq #0,%d1
    moveq #6,%d0                    /* 5・6：一時停止 */
    bra cd_send
1:  bsr vector_release
    clr.b AU_STATE                  /* 9：曲を止めて、CD_WANT の 3 フレーム手前から読む */
    move.b #1,AU_READY
    move.b CD_WANT,%d0
    bsr from_bcd
    mulu #60,%d0
    move.l %d0,%d2
    move.b CD_WANT+1,%d0
    bsr from_bcd
    add.w %d0,%d2
    mulu #75,%d2
    moveq #0,%d0
    move.b CD_WANT+2,%d0
    bsr from_bcd
    ext.l %d0
    move.l %d2,%d1
    add.l %d0,%d1
    subi.l #153,%d1
    bsr lba_to_msf
    move.l %d2,%d1
    lsr.l #8,%d1
    moveq #3,%d0
    bra cd_send
9:  rts
/* DRV_IN のビット 4 が 0（low）・1（high）になるまで待つ。D0＝読んだ値。時間切れなら Z=0。 */
drive_low:
    moveq #32,%d1
1:  move.b (%a1),%d0
    btst #4,%d0
    beq 2f
    dbra %d1,1b
    moveq #1,%d1
2:  rts
drive_high:
    moveq #32,%d1
1:  move.b (%a1),%d0
    not.b %d0
    btst #4,%d0
    beq 2f
    dbra %d1,1b
    moveq #1,%d1
2:  rts
/* A0 から 9 個の検査の値を D0 に返す。A0 は 10 個目を指す。 */
packet_sum:
    moveq #5,%d0
    moveq #8,%d1
1:  add.b (%a0)+,%d0
    dbra %d1,1b
    not.b %d0
    andi.b #15,%d0
    rts
/* 送る命令を「状態を聞く」にする。D0・D1・A0 を壊す。
   ふだんは命令 0（全部 0）。読み込み中は、本物と同じように命令 2 で、種類 0（ディスクの位置）・1（トラックの中の位置）・
   2（トラックとインデックス）・6 を順番に聞く。聞く順番だけを本物に合わせてあり、種類 2 の返事が来た時に index_check を呼ぶ（返事の中の番号は使わない）。 */
cd_idle_packet:
    moveq #0,%d0
    moveq #0,%d1
    tst.b PL_ON                     /* CD プレーヤーの間は、命令 2 の種類 0（ディスクの位置）を聞く。PL_ON＝2 の間は、種類 2（曲の番号）と交互 */
    beq.s 2f
    moveq #2,%d0
    cmp.b PL_ON,%d0
    bne.s cd_send
    btst #0,CD_SEQ+1
    beq.s cd_send
    move.l #0x020000,%d1
    bra.s cd_send
2:  tst.b CD_BUSY
    beq.s cd_send
    addq.b #1,CD_ASK
    moveq #3,%d1
    and.b CD_ASK,%d1
    cmpi.b #3,%d1
    bne.s 1f
    moveq #6,%d1                    /* 4 番目の種類は 6 */
1:  swap %d1                        /* 引数の 2 桁目が種類（toc_query と同じ形） */
    moveq #2,%d0
/* D0＝命令の番号、D1 の下位 24 ビット＝引数（4 ビットが 6 個）を CD_TX に入れる。D0・D1・A0 を壊す。
   割り込みの中と外の両方から呼ぶので、書いている間は割り込みを止める。ユーザーモードでは止められないが、
   その時に来るのは cdda_command からだけで、AU_LOCK が立っている間は irq_drive が CD_TX を使わない。 */
cd_send:
    move.w %sr,-(%sp)
    btst #5,(%sp)                   /* SR のビット 13：1＝スーパーバイザーモード */
    beq 1f
    ori.w #0x0700,%sr
1:  move.l %d2,-(%sp)
    lea CD_TX,%a0
    move.b %d0,(%a0)
    clr.b 1(%a0)
    lsl.l #8,%d1
    moveq #5,%d2
1:  rol.l #4,%d1
    move.b %d1,%d0
    andi.b #15,%d0
    move.b %d0,2(%a0)
    addq.l #1,%a0
    dbra %d2,1b
    clr.b 2(%a0)
    lea CD_TX,%a0
    bsr packet_sum
    move.b %d0,(%a0)
    move.b #1,CD_PEND
    move.l (%sp)+,%d2
    btst #5,(%sp)
    beq 1f
    move.w (%sp)+,%sr
    rts
1:  addq.l #2,%sp
    rts
/* 通信が D0 回成功するまで待つ。通信の割り込みが 150 回（2 秒分）来ても成功しない時は、やめる。
   時間は通信の割り込みの回数で数えるので、割り込みそのものが来なくなると終わらない。D0・D1 を壊す。
   回数は、同じ値になったかだけでなく、通り過ぎたか（引いた結果が負）も見る。ゲームの垂直帰線の処理が長いと、1 回見る間に
   2 つ以上進む事があり、同じ値だけを待つと、次に同じ値になるまで約 14 分（65536 回）待ち続けるため。 */
cd_wait_seq:
    add.w CD_SEQ,%d0
    move.w CD_TICK,%d1
    addi.w #150,%d1
1:  move.b #0,WD
    cmp.w CD_SEQ,%d0
    beq 2f
    bmi 2f
    cmp.w CD_TICK,%d1
    beq 2f
    bpl 1b
2:  rts

/* 覚えている一覧が、今入っているディスクの物かを調べる。最後のトラックの番号と全体の長さを聞いて比べる。
   同じなら TOC_LAST と TOC_DATA を戻して Z=1、違う・返事が無い・覚えていない時は Z=0。 */
toc_same:
    tst.b TOC
    beq 9f
    moveq #4,%d3                    /* 種類 4：最初と最後のトラック */
    moveq #0,%d4
    bsr toc_query
    bne 8f
    move.b CD_RX+4,%d0
    lsl.b #4,%d0
    or.b CD_RX+5,%d0
    cmp.b TOC,%d0
    bne 8f
    moveq #3,%d3                    /* 種類 3：全体の長さ */
    moveq #0,%d4
    bsr toc_query
    bne 8f
    moveq #0,%d0                    /* 最後のトラックの番号（BCD）を 2 進数にする */
    move.b TOC,%d0
    move.w %d0,%d1
    andi.w #15,%d0
    lsr.w #4,%d1
    mulu #10,%d1
    add.w %d1,%d0
    lsl.w #2,%d0
    lea TOC+4,%a1                   /* 全体の長さは、最後のトラックの次の行（1 行 4 バイト） */
    adda.w %d0,%a1
    lea CD_RX+2,%a0
    moveq #2,%d1
1:  move.b (%a0)+,%d0
    lsl.b #4,%d0
    or.b (%a0)+,%d0
    tst.w %d1                       /* フレームの上位の 8 は、toc_store と同じように除く */
    bne 2f
    bclr #7,%d0
2:  cmp.b (%a1)+,%d0
    bne 8f
    dbra %d1,1b
    move.b TOC,TOC_LAST
    move.b TOC+1,TOC_DATA
    moveq #0,%d0
    rts
9:  moveq #1,%d0
8:  rts
/* 目次（トラックの数と、それぞれの開始位置）を読んで TOC に入れる。起動の時に 1 回呼ぶ。 */
toc_read:
    moveq #4,%d3                    /* 種類 4：最初と最後のトラック */
    moveq #0,%d4
    clr.b TOC_LAST
    clr.b TOC_DATA
    clr.b TOC_OK
    bsr toc_query
    bne 9f                          /* 返事が来ない時は、ディスクが無い物として扱う */
    move.b CD_RX+4,%d0
    lsl.b #4,%d0
    or.b CD_RX+5,%d0
    move.b %d0,TOC_LAST
    beq 9f                          /* 0＝ディスクが無い */
    move.b #1,TOC_OK                /* この後、返事が来ない曲が 1 つでもあれば 0 にする */
    lea TOC+4,%a2
    moveq #1,%d4                    /* 1 番のトラックから。D4 は BCD */
1:  moveq #5,%d3                    /* 種類 5：トラックの開始位置 */
    bsr toc_query
    beq 3f
    clr.b TOC_OK                    /* 返事が来なかった */
3:
    bsr toc_store
    cmp.b TOC_LAST,%d4
    beq 2f
    cmpi.b #0x99,%d4
    beq 2f
    moveq #1,%d0
    andi.b #0xef,%ccr
    abcd %d0,%d4
    bra 1b
2:  moveq #3,%d3                    /* 種類 3：全体の長さ＝最後のトラックの終わり */
    moveq #0,%d4
    bsr toc_query
    beq 3f
    clr.b TOC_OK                    /* 返事が来なかった */
3:
/* CD_RX の分・秒・フレームを (A2)+ へ入れる。フレームの上位の 8 はデータトラックの印なので除く。 */
toc_store:
    lea CD_RX+2,%a0
    moveq #2,%d1
1:  move.b (%a0)+,%d0
    lsl.b #4,%d0
    or.b (%a0)+,%d0
    move.b %d0,(%a2)+
    dbra %d1,1b
    bclr #7,-1(%a2)
    beq 2f
    cmpi.b #1,%d4                   /* 1 曲目がデータなら、ゲームのディスク */
    bne 2f
    move.b #1,TOC_DATA
2:  clr.b (%a2)+
9:  rts
/* 目次の種類 D3・トラック D4 を聞き、同じ種類の返事が来るまで待つ。最大 20 回聞き直す。返事が来れば Z=1、来なければ Z=0。 */
toc_query:
    moveq #19,%d2
1:  moveq #0,%d1
    move.b %d3,%d1
    swap %d1                        /* 引数：0・種類・トラック 2 桁・0・0 */
    move.b %d4,%d0
    lsl.w #8,%d0
    move.w %d0,%d1
    moveq #2,%d0
    bsr cd_send
    moveq #3,%d0
    bsr cd_wait_seq
    cmp.b CD_RX+1,%d3
    beq 2f
    dbra %d2,1b
2:  rts

/* ---- セクターの読み込み ---- */
/* CD_LBA から CD_LEFT セクターを読み、UP_KIND・UP_BANK・UP_DEST の場所へ順に転送し終わるまで待つ。
   2 秒の間 1 つも読めない時は、続きの位置から読み直す。 */
cd_read:
    movem.l %d0-%d5/%a0,-(%sp)
    move.b #0,A_ENABLE
    move.b UP_KIND,SEC_KIND
    moveq #0,%d5                    /* 続けて読めなかった回数 */
1:  addq.w #1,%d5
    cmpi.w #6,%d5                   /* 2 秒×5 回読めなければ、あきらめる */
    bne 5f
    move.b #4,ERR
    bra halt
5:  move.w #0x0050,IRQ_EN           /* 位置を決め直す間に、遅れて来たセクターで CD_LBA が進まないようにする */
    tst.w CD_LEFT
    beq 4f                          /* 止める直前に、最後のセクターが来ていた */
    move.l CD_LBA,%d1
    bsr lba_to_msf
    move.l %d2,CD_WANT
    move.b #1,CD_BUSY
    move.b #1,LC_REG
    move.b #0x22,LC_DAT             /* IFCTRL：セクターの割り込みと、データの出力を許可 */
    move.b #10,LC_REG
    move.b #0xa7,LC_DAT             /* CTRL0：デコードと、バッファーへの書き込みを始める */
    move.b #0xf0,LC_DAT             /* CTRL1：同期の検出と、スクランブルの解除 */
    move.w #0x0550,IRQ_EN
    move.b #1,CD_IRQ
    /* 3 フレーム手前から読み始める。位置を変えた直後の 1 回は、見出しが新しくてもデータが前の位置の物になる事がある。 */
    move.l CD_LBA,%d1
    subq.l #3,%d1
    bsr lba_to_msf
    move.l %d2,%d1
    lsr.l #8,%d1
    moveq #3,%d0                    /* 命令 3：この位置から読む */
    bsr cd_send
2:  move.w CD_LEFT,%d3
    move.w CD_TICK,%d4
    addi.w #150,%d4                 /* 2 秒 */
3:  move.b #0,WD
    tst.w CD_LEFT
    beq 4f
    cmp.w CD_LEFT,%d3
    bne 6f
    cmp.w CD_TICK,%d4               /* 通り過ぎた時（負）も時間切れにする。理由は cd_wait_seq と同じ */
    beq 1b
    bpl 3b
    bra 1b
6:  moveq #0,%d5                    /* 進んだので、数え直す */
    bra 2b
4:  move.w #0x0050,IRQ_EN
    movem.l (%sp)+,%d0-%d5/%a0
    rts
/* D1＝セクター番号。D2 に分・秒・フレーム（BCD）・0 の 4 バイトを返す。D0・D1 を壊す。
   セクター番号＋150 が、ディスクの頭からのフレーム数になる。1 秒は 75 フレーム。 */
lba_to_msf:
    addi.l #150,%d1
    divu #75,%d1                    /* 商＝秒、余り＝フレーム */
    move.l %d1,%d0
    swap %d0
    bsr to_bcd
    move.w %d0,-(%sp)               /* フレーム */
    andi.l #0xffff,%d1
    divu #60,%d1                    /* 商＝分、余り＝秒 */
    move.w %d1,%d0
    bsr to_bcd
    move.w %d0,%d2
    lsl.w #8,%d2
    swap %d1
    move.w %d1,%d0
    bsr to_bcd
    move.b %d0,%d2
    swap %d2
    move.w (%sp)+,%d2
    lsl.w #8,%d2
    rts
/* D0 の語（0〜99）を BCD にする。上位の語は壊れる。 */
to_bcd:
    andi.l #0xffff,%d0
    divu #10,%d0
    lsl.b #4,%d0
    move.b %d0,-(%sp)
    swap %d0
    or.b (%sp)+,%d0
    andi.w #0xff,%d0
    rts
/* デコーダーが 1 セクターを読み終えた時の割り込み。欲しい位置のセクターなら SECBUF へ取り出し、目的のメモリーへ転送する。 */
irq_sector:
    move.b #0x20,CD_ACK
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.b #1,LC_REG
    move.b LC_DAT,%d0               /* IFSTAT。ビット 5 が 0 なら、新しいセクターがある */
    btst #5,%d0
    bne 9f
    move.b #15,LC_REG
    move.b LC_DAT,%d0               /* STAT3 を読むと、割り込みの要求が消える */
    tst.w CD_LEFT
    beq 9f
    move.b #4,LC_REG
    move.b LC_DAT,%d0               /* 見出しの分・秒・フレーム */
    lsl.l #8,%d0
    move.b LC_DAT,%d0
    lsl.l #8,%d0
    move.b LC_DAT,%d0
    lsl.l #8,%d0
    move.l CD_WANT,%d1
    clr.b %d1
    cmp.l %d1,%d0
    bne 9f
    move.b #12,LC_REG
    move.b LC_DAT,%d0               /* STAT0 のビット 7：誤り訂正の結果が正しい */
    bpl 9f
    cmpi.b #2,CD_RX+1               /* 最後の返事が「トラックとインデックス」の時だけ数える（本物と同じ回数）。読み込み中は、聞いた 4 回のうち 1 回がこの種類 */
    bne.s 1f
    bsr index_check
1:
    move.b #8,LC_REG
    move.b LC_DAT,%d0               /* バッファーの中の、このセクターの先頭 */
    move.b LC_DAT,%d1
    lsl.w #8,%d1
    move.b %d0,%d1
    addq.w #4,%d1                   /* 見出しの 4 バイトを飛ばす */
    move.b #2,LC_REG
    move.b #0xff,LC_DAT             /* 送る長さ−1＝2047 */
    move.b #7,LC_DAT
    move.b %d1,LC_DAT               /* 送り始める番地 */
    lsr.w #8,%d1
    move.b %d1,LC_DAT
    move.b #0,LC_DAT                /* 転送の開始 */
    lea dma_from_cd(%pc),%a2
    move.l #SECBUF,%d0
    move.l #1024,%d1
    bsr dma_start_cd
    move.b #7,LC_REG
    move.b #0,LC_DAT                /* 転送の終わりの確認 */
    move.l #SECBUF,UP_SRC
    move.l #2048,UP_SIZE
    move.b SEC_KIND,%d0
    andi.b #15,%d0
    cmpi.b #15,%d0
    beq 2f
    cmpi.b #5,%d0
    beq 5f
    jsr loading_put
    bra 2f
5:  bsr pat_sector
2:  move.l LOAD_POS,%d0             /* 進み具合。$800000 を上限にする */
    add.l LOAD_STEP,%d0
    cmpi.l #0x800000,%d0
    bls 1f
    move.l #0x800000,%d0
1:  move.l %d0,LOAD_POS
    addq.l #1,CD_LBA
    subq.w #1,CD_LEFT
    bne 3f
    move.b #10,LC_REG
    move.b #0,LC_DAT                /* 最後のセクター：デコードを止める */
    clr.b CD_BUSY
    clr.w PAT_REM
3:  /* 次の位置へ進める（BCD。フレームは 75、秒は 60 で繰り上がる） */
    lea CD_WANT+3,%a0
    move.b #0x75,%d2
    bsr bcd_next
    bne 9f
    move.b #0x60,%d2
    bsr bcd_next
    bne 9f
    moveq #0,%d2
    bsr bcd_next
9:  movem.l (%sp)+,%d0-%d7/%a0-%a6
    rte
/* 市販の CD かどうかの判定。いつも合格にする。irq_sector から、最後の返事の種類が 2 の時に呼ぶ。壊すレジスターは無い（CCR だけ変わる）。
   本物の BIOS は、ドライブが返したインデックス番号を、読む位置から決まる番号と比べて、一致した回数を INDEX_OK に入れる。
   市販の CD を見分けるための処理と見られ、KOF '98 などは、ファイルを読んだ後の INDEX_OK が 8 回続けて 0 なら
   「DISK I/O ERROR」を出して止まる。エミュレーターは正しいインデックス番号を返さない（MAME はいつも 0、NeoCD はいつも 1）ので、
   市販の CD かどうかを見分けられない。そのため番号は比べず、いつも合格にする。 */
index_check:
    addq.b #1,INDEX_OK
    addq.b #1,INDEX_N
    bne.s 1f
    clr.b INDEX_OK                  /* 回数が一周したら、本物と同じく両方を 0 に戻す */
1:  rts
/* -(A0) の BCD を 1 増やす。D2 に達したら 0 に戻して Z=1 を返す。 */
bcd_next:
    move.b -(%a0),%d0
    moveq #1,%d1
    andi.b #0xef,%ccr
    abcd %d1,%d0
    cmp.b %d2,%d0
    bne 1f
    clr.b %d0
1:  move.b %d0,(%a0)
    rts

/* ---- DMA ---- */
/* A0＝元、A1＝先、D1＝語数、A2＝命令列（dma_words か dma_spread）。終わるまで CPU は止まる。D0・A2〜A4 を壊す。
   元が主メモリーの外（BIOS の ROM）の時は、DMA を使わずに copy_rom で写す。本物の BIOS は ROM からの DMA を 1 度も使わず、
   Geolith は主メモリーからの DMA しか受け付けない（転送が丸ごと飛ばされ、画面に前の絵が残る）。
   停止（+$61 へ 0）は、必ず番地より先に書く。NeoCD では、停止を書くと番地・語数・命令列が全部 0 に戻るため。 */
dma_start:
    cmpa.l #RAM_END,%a0
    bhs copy_rom
    move.l %a1,%d0
    lea DMA,%a3
    move.b #0,0x61(%a3)
    move.l %a0,0x64(%a3)
    bra 1f
/* D0＝先、D1＝語数。元はデコーダーのバッファー。この命令列では、$64 が先になる。 */
dma_start_cd:
    lea DMA,%a3
    move.b #0,0x61(%a3)
    move.l %d0,0x64(%a3)
1:  move.l %d0,0x68(%a3)
    clr.w 0x6c(%a3)
    move.l %d1,0x70(%a3)
    lea 0x7e(%a3),%a4
    moveq #8,%d0
2:  move.w (%a2)+,(%a4)+
    dbra %d0,2b
    move.b #0x40,0x61(%a3)
    rts
/* dma_start の代わりに、CPU で写す。受け取る値と壊すレジスターは dma_start と同じ。割り込みを受けるので、
   呼ぶ側は UP_BUSY か CD_LOAD を立てて、途中で転送領域を切り替えられないようにしておく。 */
copy_rom:
    move.l %d1,-(%sp)
    beq 9f
    movea.l %a0,%a3
    movea.l %a1,%a4
    cmpa.l #dma_spread,%a2
    beq 2f
1:  move.w (%a3)+,(%a4)+            /* 語のままの写し */
    subq.l #1,%d1
    bne 1b
    bra 9f
2:  lsr.l #1,%d1                    /* 1 バイトを 1 語の下位へ分ける写し。2 語ずつ写すので、語数が奇数なら先に 1 語を済ませる */
    bcc 3f
    move.b (%a3)+,1(%a4)
    move.b (%a3)+,3(%a4)
    addq.l #4,%a4
    tst.l %d1
    beq 9f
3:  move.l (%a3)+,%d0
    movep.l %d0,1(%a4)              /* 奇数番地だけに 4 バイトを書く */
    addq.l #8,%a4
    subq.l #1,%d1
    bne 3b
9:  move.l (%sp)+,%d1
    rts
/* DMA コントローラーの命令列。値はハードウェアの仕様で決まっている物で、エミュレーターは先頭の語で種類を見分ける。 */
dma_words:                          /* 語のコピー */
    .word 0xfe3d,0xfcf5,0x82bf,0x93bf,0xf629,0x02fd,0xffff,0,0
dma_spread:                         /* 1 語を、奇数番地の 2 バイトへ分けて書く */
    .word 0xe2dd,0xfcf5,0x82be,0x93da,0xbe93,0xdabe,0xf62d,0x02fd,0xffff
dma_from_cd:                        /* デコーダーのバッファーから語をコピー */
    .word 0xffc5,0xfcf5,0xa6f6,0x2602,0xfdff,0,0,0,0

/* ---- メモリーへの転送 ---- */
/* ゲームが呼ぶ（UPLOAD）。UP_KIND の種類のメモリーへ、UP_SRC から UP_SIZE バイトを転送する。
   戻る時、UP_DEST と UP_BANK は書き終わった次を指す。レジスターは全部戻す。 */
upload:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.w SYSMODE,-(%sp)
    bclr #7,SYSMODE                 /* 途中の垂直帰線を BIOS で受け、ゲームに転送領域を触らせない */
    move.b UP_BUSY,-(%sp)           /* cdda_tick も、転送が終わるまで転送領域を使わない */
    move.b #1,UP_BUSY
    bsr bus_take
    bsr upload_copy
    bsr bus_release
    move.b (%sp)+,UP_BUSY
    move.w (%sp)+,SYSMODE
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
/* UP_KIND の種類（下位 4 ビット）×4 を D0 に返す。 */
kind_index:
    moveq #0,%d0
    move.b UP_KIND,%d0
    andi.b #15,%d0
    add.w %d0,%d0
    add.w %d0,%d0
    rts
/* 転送先のメモリーを表示回路や Z80 から切り離し、転送領域に出す。A0・D0 を壊す。 */
bus_take:
    bsr kind_index
    lea bus_table(%pc),%a0
    move.b 1(%a0,%d0.w),A_KIND
    move.b (%a0,%d0.w),%d0
    beq 1f
    ext.w %d0
    lea 0xff0100,%a0
    move.b #0,(%a0,%d0.w)
1:  rts
/* 切り離したメモリーを元に戻す。要求の番地＋$20 が解放の番地。 */
bus_release:
    bsr kind_index
    lea bus_table(%pc),%a0
    move.b (%a0,%d0.w),%d0
    beq 1f
    ext.w %d0
    lea 0xff0120,%a0
    move.b #0,(%a0,%d0.w)
1:  rts
/* 種類ごとの {要求の番地の下位, 転送領域の種類, 0, 0}。順に PRG・FIX・SPR・Z80・PCM・PAT・PAL・OBJ・RAM */
bus_table:
    .byte 0,0,0,0, 0x29,5,0,0, 0x21,0,0,0, 0x27,4,0,0
    .byte 0x23,1,0,0, 0x27,4,0,0, 0,0,0,0, 0x21,0,0,0
    .rept 8
    .byte 0,0,0,0
    .endr
/* 転送の本体。セクターの割り込みからも呼ぶ。バスの受け渡しは済んでいる事。 */
upload_copy:
    move.b #1,A_ENABLE
    bsr kind_index
    move.w copy_table(%pc,%d0.w),%d0
    jsr copy_table(%pc,%d0.w)
    move.b #0,A_ENABLE
    move.b #0,WD
    rts
copy_table:
    .word copy_ram-copy_table,0,copy_fix-copy_table,0,copy_spr-copy_table,0,copy_fix-copy_table,0
    .word copy_pcm-copy_table,0,copy_pat-copy_table,0,copy_pal-copy_table,0,copy_obj-copy_table,0
    .word copy_ram-copy_table,0
    .rept 7
    .word copy_none-copy_table,0
    .endr
copy_none:
    rts
copy_pal:
    lea PALETTE,%a1
    bra 1f
copy_ram:
    suba.l %a1,%a1
1:  adda.l UP_DEST,%a1
    movea.l UP_SRC,%a0
    move.l UP_SIZE,%d1
    add.l %d1,UP_DEST
    lsr.l #1,%d1
    lea dma_words(%pc),%a2
    bra dma_start
/* FIX と Z80：1 バイトを 1 語の下位へ書くので、番地は 2 倍進む。 */
copy_fix:
    lea AREA,%a1
    adda.l UP_DEST,%a1
    movea.l UP_SRC,%a0
    move.l UP_SIZE,%d1
    move.l %d1,%d0
    add.l %d0,%d0
    add.l %d0,UP_DEST
    lsr.l #1,%d1
    lea dma_spread(%pc),%a2
    bra dma_start
/* スプライト：1MB ごとにバンクを切り替えながら、語のままコピーする。 */
copy_spr:
    move.l UP_SIZE,%d3
    movea.l UP_SRC,%a0
1:  move.b UP_BANK,SPR_BANK
    move.l #0x100000,%d2            /* このバンクの残り */
    sub.l UP_DEST,%d2
    cmp.l %d2,%d3
    bhi 2f
    move.l %d3,%d2
2:  lea AREA,%a1
    adda.l UP_DEST,%a1
    move.l %d2,%d1
    lsr.l #1,%d1
    lea dma_words(%pc),%a2
    bsr dma_start
    adda.l %d2,%a0
    move.l UP_DEST,%d0
    add.l %d2,%d0
    bsr next_bank
    sub.l %d2,%d3
    bne 1b
    move.b UP_BANK,SPR_BANK
    rts
/* PCM：FIX と同じ書き方で、1MB（中身は 512KB）ごとにバンクを切り替える。 */
copy_pcm:
    move.l UP_SIZE,%d3
    movea.l UP_SRC,%a0
1:  move.b UP_BANK,PCM_BANK
    move.l #0x100000,%d2
    sub.l UP_DEST,%d2
    lsr.l #1,%d2
    cmp.l %d2,%d3
    bhi 2f
    move.l %d3,%d2
2:  lea AREA,%a1
    adda.l UP_DEST,%a1
    move.l %d2,%d1
    lsr.l #1,%d1
    lea dma_spread(%pc),%a2
    bsr dma_start
    adda.l %d2,%a0
    move.l UP_DEST,%d0
    add.l %d2,%d0
    add.l %d2,%d0
    bsr next_bank
    sub.l %d2,%d3
    bne 1b
    move.b UP_BANK,PCM_BANK
    rts
/* D0＝新しい転送先。バンクの終わりに達したら、次のバンクの頭にする。 */
next_bank:
    cmpi.l #0x100000,%d0
    blo 1f
    moveq #0,%d0
    addq.b #1,UP_BANK
1:  move.l %d0,UP_DEST
    rts
/* PAT：Z80 のプログラムの中の、PCM の番地の表を書き換える。5 語で 1 組：
   Z80 の番地（0 で終わり）、1 つ目の音の始まりと終わり、2 つ目の音の始まりと終わり（始まりが 0 なら無し）。
   値は転送領域の番地÷256 なので、PCM の番地に直すには 2 で割る。終わりは 1 引く。
   D0＝0：終わりの印まで読んだ、1：PAT_END の手前で止めた。A0＝次に読む場所。 */
copy_pat:
    moveq #0,%d0
    move.b UP_BANK,%d0              /* バンク 1 つは 1MB */
    swap %d0
    lsl.l #4,%d0
    or.l UP_DEST,%d0
    lsr.l #8,%d0
    move.w %d0,PAT_BASE
    movea.l UP_SRC,%a0
1:  move.l PAT_END,%d1
    beq 4f
    sub.l %a0,%d1
    cmpi.l #10,%d1
    bge 4f
    moveq #1,%d0                    /* 1 組に足りない：続きは次のセクターにある */
    rts
4:  moveq #0,%d0
    move.w (%a0)+,%d0
    beq 3f
    add.l %d0,%d0
    addi.l #AREA+1,%d0
    movea.l %d0,%a1
    bsr pat_pair
    addq.l #2,%a1                   /* 2 つ目の音は 1 バイト空けて続く */
    tst.w (%a0)
    beq 2f
    bsr pat_pair
    bra 1b
2:  addq.l #4,%a0
    bra 1b
3:  rts
/* CD から読んだ PAT の 1 セクターを処理する。1 組 10 バイトがセクターの境目をまたぐので、余りを SECBUF の直前に写して
   おき、次のセクターとつなげて読む。D0〜D2・A0・A1 を壊す。 */
pat_sector:
    move.w PAT_REM,%d0
    bmi 9f
    lea SECBUF,%a0
    suba.w %d0,%a0
    move.l %a0,UP_SRC
    move.l #SECBUF+2048,PAT_END
    bsr upload_copy
    move.l PAT_END,%d1
    clr.l PAT_END
    tst.w %d0
    bne 1f
    move.w #-1,PAT_REM
    rts
1:  sub.l %a0,%d1                   /* 余り：0〜8 バイト */
    move.w %d1,PAT_REM
    lea SECBUF,%a1
    suba.w %d1,%a1
2:  subq.w #1,%d1
    bmi 9f
    move.b (%a0)+,(%a1)+
    bra 2b
9:  rts
/* 始まりと終わりを (A0)+ から読み、Z80 の並び（下位が先）で (A1) へ書く。A1 は 4 バイト分進む。 */
pat_pair:
    moveq #0,%d2
    bsr 1f
    moveq #1,%d2
1:  move.w (%a0)+,%d1
    add.w PAT_BASE,%d1
    lsr.w #1,%d1
    sub.w %d2,%d1
    move.b %d1,(%a1)
    lsr.w #8,%d1
    move.b %d1,2(%a1)
    addq.l #4,%a1
    rts
/* OBJ：0 が続く所を縮めたスプライト。先頭のロングが展開後のロングの数−1。0 の次のロングは、0 が続く数。 */
copy_obj:
    move.b UP_BANK,SPR_BANK
    lea AREA,%a1
    adda.l UP_DEST,%a1
    movea.l UP_SRC,%a0
    move.l (%a0)+,%d1
    beq 4f
1:  move.l (%a0)+,%d0
    move.l %d0,(%a1)+
    bne 3f
    move.l (%a0)+,%d2
    subq.l #1,%d2
2:  beq 3f
    move.l %d0,(%a1)+
    subq.l #1,%d1
    subq.l #1,%d2
    bra 2b
3:  subq.l #1,%d1
    bpl 1b
4:  suba.l #AREA,%a1
    move.l %a1,UP_DEST
    rts

/* ---- ファイル ---- */
/* D1＝位置から D0 セクターを SECBUF へ読む。レジスターは戻す。 */
read_secbuf:
    move.l %d1,CD_LBA
    move.b #15,UP_KIND
    move.w %d0,CD_LEFT
    bra cd_read
/* ルートディレクトリの場所を調べ、ファイルの一覧（DIRTAB）を作る。起動の時に 1 回呼ぶ。 */
dir_read:
    clr.w DIR_N
    clr.b DIR_MORE
    moveq #16,%d1                   /* ISO 9660 の基本ボリューム記述子は 16 番のセクター */
    moveq #1,%d0
    bsr read_secbuf
    cmpi.l #0x01434430,SECBUF       /* 種類 1 と "CD0"（CD001 の先頭） */
    beq 1f
    move.b #2,ERR
    bra halt
1:  move.l SECBUF+156+6,ROOT_LBA
    move.l SECBUF+156+14,%d0
    addi.l #2047,%d0
    lsr.l #8,%d0
    lsr.l #3,%d0
    move.l %d0,ROOT_LEN
    move.w %d0,ROOT_SECS
    move.l ROOT_LBA,%d1
    bsr lba_to_msf
    move.l %d2,ROOT_MSF
    /* 1 セクターずつ読むと、毎回位置を決め直すので 1 セクターに約 5.5 フレームかかる。ファイルが 3831 件（91 セクター）ある
       真説サムライスピリッツ 武士道烈伝では、読み込みの始まりが本物より約 6 秒遅れた。大きい時は全部を 1 回で続けて読む。
       32＝ほかの 72 本（いちばん多い物で 505 件）が使わない大きさ。256＝メイン RAM の 512KB まで。 */
    clr.l DIR_BUF
    move.l ROOT_LEN,%d0
    cmpi.l #32,%d0
    blo 2f
    cmpi.l #256,%d0
    bhi 2f
    move.l ROOT_LBA,CD_LBA
    move.w %d0,CD_LEFT
    clr.b UP_KIND                   /* 種類 0：メイン RAM へ */
    move.l #DIR_ALL,UP_DEST
    bsr cd_read
    move.l #DIR_ALL,DIR_BUF
2:  lea DIRTAB,%a4
    lea dir_add(%pc),%a5
/* ルートディレクトリの全部のファイルについて、NAME＝名前、A2＝ディレクトリの記録として (A5) を呼ぶ。
   A5 の処理は、続けるなら Z=0、もう探さなくてよければ Z=1 で戻る。D0〜D6・A0〜A2 を壊す。 */
dir_walk:
    move.l ROOT_LBA,%d5
    move.l ROOT_LEN,%d6
2:  move.l DIR_BUF,%d3
    beq 1f
    move.l %d5,%d0                  /* 全体が RAM にある：（D5−先頭）×2048 バイト目 */
    sub.l ROOT_LBA,%d0
    lsl.l #8,%d0
    lsl.l #3,%d0
    add.l %d0,%d3
    movea.l %d3,%a2
    bra 4f
1:  move.l %d5,%d1
    moveq #1,%d0
    bsr read_secbuf
    lea SECBUF,%a2
    move.l %a2,%d3
4:  addi.l #2048,%d3                /* D3＝このセクターの終わり */
    addq.l #1,%d5
    move.b #0,WD                    /* 件数が多いと、ウォッチドッグの時間を越える */
3:  moveq #0,%d4
    move.b (%a2),%d4                /* 1 件の長さ。0 なら、このセクターの終わり */
    beq 6f
    btst #1,25(%a2)                 /* ディレクトリは飛ばす */
    bne 5f
    moveq #0,%d0
    move.b 32(%a2),%d0              /* 名前の長さ */
    lea 33(%a2),%a0
    bsr name_copy
    jsr (%a5)
    beq 7f
5:  adda.l %d4,%a2
    cmpa.l %d3,%a2
    blo 3b
6:  subq.l #1,%d6
    bne 2b
7:  rts
/* dir_walk から呼ばれる。1 件を DIRTAB の (A4) に足す。いっぱいなら DIR_MORE を立てて終わる。 */
dir_add:
    cmpi.w #DIR_MAX,DIR_N
    bne 1f
    move.b #1,DIR_MORE
    cmp.w %d0,%d0
    rts
1:  bsr dir_store
    lea 32(%a4),%a4
    addq.w #1,DIR_N
    rts
/* NAME と A2 の記録から、DIRTAB の形の 1 件を (A4) に作る。A0・A1・D0 を壊す。 */
dir_store:
    movea.l %a4,%a1
    lea NAME,%a0
    moveq #3,%d0
1:  move.l (%a0)+,(%a1)+
    dbra %d0,1b
    move.l 6(%a2),(%a1)+            /* 位置 */
    move.l 14(%a2),(%a1)+           /* 大きさ */
    clr.l (%a1)+
    rts
/* FILETAB の全部のファイルを探し、F_DIR に入れる（見つからなければ 0）。 */
files_find:
    movem.l %d2-%d7/%a2-%a5,-(%sp)
    moveq #0,%d7                    /* DIRTAB に無い数 */
    lea FILETAB,%a3
1:  tst.b (%a3)
    beq 3f
    movea.l %a3,%a0
    bsr dir_find
    move.l %a1,F_DIR(%a3)
    bne 2f
    addq.w #1,%d7
2:  lea 32(%a3),%a3
    bra 1b
3:  tst.w %d7
    beq 4f
    tst.b DIR_MORE
    beq 4f
    lea DIRNEW,%a4
    lea dir_match(%pc),%a5
    bsr dir_walk
4:  movem.l (%sp)+,%d2-%d7/%a2-%a5
    rts
/* dir_walk から呼ばれる。FILETAB の中の、まだ見つかっていない同じ名前の物に F_DIR を入れる。D7＝残りの数。
   A4＝DIRNEW の次に使う場所（呼び出しの間で引き継ぐ）。場所が足りない分は、見つからない物として扱う。 */
dir_match:
    lea FILETAB,%a3
1:  tst.b (%a3)
    beq 4f
    move.l (%a3),%d0
    cmp.l NAME,%d0
    bne 3f
    move.l 4(%a3),%d0
    cmp.l NAME+4,%d0
    bne 3f
    move.l 8(%a3),%d0
    cmp.l NAME+8,%d0
    bne 3f
    tst.l F_DIR(%a3)
    bne 3f
    cmpa.l #DIRNEW+(DIRNEW_MAX-1)*32,%a4
    bhi 4f
    bsr dir_store
    move.l %a4,F_DIR(%a3)
    lea 32(%a4),%a4
    subq.w #1,%d7
    rts
3:  lea 32(%a3),%a3
    bra 1b
4:  moveq #1,%d0
    rts
/* A0 から最大 D0 文字を、大文字にして NAME へ写す。0・「;」・「,」で終わる。A0 は終わりの文字の次を指す。D0・D1・A1 を壊す。 */
name_copy:
    movem.l %d2,-(%sp)
    lea NAME,%a1
    clr.l (%a1)
    clr.l 4(%a1)
    clr.l 8(%a1)
    clr.l 12(%a1)
    moveq #14,%d2
1:  subq.w #1,%d0
    bmi 3f
    move.b (%a0)+,%d1
    beq 3f
    cmpi.b #0x3b,%d1
    beq 3f
    cmpi.b #0x2c,%d1
    beq 3f
    cmpi.b #0x61,%d1
    blo 2f
    cmpi.b #0x7a,%d1
    bhi 2f
    subi.b #0x20,%d1
2:  tst.w %d2
    beq 1b
    subq.w #1,%d2
    move.b %d1,(%a1)+
    bra 1b
3:  movem.l (%sp)+,%d2
    rts
/* A0 の名前（16 バイト）のファイルを DIRTAB から探し、A1 に返す。無ければ A1=0、Z=1。D0〜D2 を壊す。 */
dir_find:
    lea DIRTAB,%a1
    move.w DIR_N,%d2
    bra 3f
1:  move.l (%a0),%d0
    cmp.l (%a1),%d0
    bne 2f
    move.l 4(%a0),%d0
    cmp.l 4(%a1),%d0
    bne 2f
    move.l 8(%a0),%d0
    cmp.l 8(%a1),%d0
    beq 4f
2:  lea 32(%a1),%a1
3:  dbra %d2,1b
    suba.l %a1,%a1
4:  move.l %a1,%d0
    rts
/* NAME の拡張子から種類を決めて D0 に返す。A で始まる拡張子（RAM へ先に読んでおく物）は 8。
   拡張子が OBJ の物は、CDZ では同じ中身の SPR を読むので、名前も SPR に変える。D1・D2・A1・A2 を壊す。 */
name_kind:
    lea NAME,%a1
1:  move.b (%a1)+,%d0
    beq 5f
    cmpi.b #0x2e,%d0
    bne 1b
    cmpi.b #0x4f,(%a1)
    bne 2f
    move.b #0x53,(%a1)
    move.b #0x50,1(%a1)
    move.b #0x52,2(%a1)
2:  cmpi.b #0x41,(%a1)
    beq 4f
    lea ext_table(%pc),%a2
    moveq #0,%d0
3:  move.b (%a2),%d1
    beq 5f
    cmp.b (%a1),%d1
    bne 6f
    move.b 1(%a2),%d1
    cmp.b 1(%a1),%d1
    bne 6f
    rts
6:  addq.l #4,%a2
    addq.w #1,%d0
    bra 3b
4:  moveq #8,%d0
    rts
5:  moveq #15,%d0                   /* 知らない拡張子は読まない */
    rts
/* 並びは種類の番号の順。1 文字目は、A で始まる拡張子を元の名前に戻す時にも使う（AIX → FIX など）。 */
ext_table:
    .ascii "PRG\0FIX\0SPR\0Z80\0PCM\0PAT\0"
    .byte 0,0
/* IPL.TXT を読み、FILETAB を作る。1 行は「名前,バンク,転送先（16 進）」で、$1A で終わる。 */
ipl_parse:
    lea ipl_name(%pc),%a0
    lea FILETAB,%a1
    moveq #3,%d0
9:  move.l (%a0)+,(%a1)+
    dbra %d0,9b
    clr.b FILETAB+32
    bsr files_find
    move.l FILETAB+F_DIR,%d0
    movea.l %d0,%a1
    bne 1f
    move.b #3,ERR
    bra halt
1:  move.l D_LBA(%a1),%d1
    moveq #1,%d0
    bsr read_secbuf
    lea SECBUF,%a0
    lea FILETAB,%a3
2:  move.b (%a0),%d0
    cmpi.b #0x1a,%d0
    beq 8f
    tst.b %d0
    beq 8f
    cmpi.b #0x20,%d0                /* 改行と空白を飛ばす */
    bhi 3f
    addq.l #1,%a0
    bra 2b
3:  moveq #20,%d0
    bsr name_copy
    bsr hex_read
    move.w %d3,%d4                  /* バンク */
    bsr hex_read                  /* 転送先 */
    exg %d3,%d4
    bsr file_add
    cmpa.l #SECBUF+2048,%a0
    blo 2b
8:  clr.b (%a3)
    rts
ipl_name:
    .ascii "IPL.TXT\0\0\0\0\0\0\0\0\0"
/* A0 から 16 進の数を読み、D3 に返す。数字でない文字を 1 つ飛ばして終わる。D0 を壊す。 */
hex_read:
    moveq #0,%d3
1:  move.b (%a0)+,%d0
    subi.b #0x30,%d0
    blo 3f
    cmpi.b #9,%d0
    bls 2f
    andi.b #0xdf,%d0                /* 小文字も受け付ける */
    subq.b #7,%d0
    cmpi.b #10,%d0
    blo 3f
    cmpi.b #15,%d0
    bhi 3f
2:  lsl.l #4,%d3
    or.b %d0,%d3
    bra 1b
3:  rts
/* NAME・D3＝バンク・D4＝転送先を FILETAB の (A3) に足す。A0 は壊さない。 */
file_add:
    move.l %a0,-(%sp)
    bsr name_kind
    move.b %d0,F_KIND(%a3)
    move.b %d3,F_BANK(%a3)
    move.l %d4,F_DEST(%a3)
    lea NAME,%a0
    movea.l %a3,%a1
    moveq #3,%d0
1:  move.l (%a0)+,(%a1)+
    dbra %d0,1b
    lea 32(%a3),%a3
    clr.b (%a3)
    movea.l (%sp)+,%a0
    rts
/* ゲームが呼ぶ（LOADFILE・LOADFILEX）。A0＝{0 で終わる名前, バンク 1 バイト, 偶数にそろえて転送先のロング}の一覧。
   名前が空なら終わり。D0〜A6 と、割り込みの許可の状態を戻す。
   初めの名前が空の時（読む物が 1 つも無い時）は、本物と同じく何も変えずに戻る。先へ進むと、鳴っている曲を止めてしまう。
   Galaxy Fight が、対戦の曲を鳴らしながら、この形で呼ぶ。 */
loadfile:                           /* ローディング画面を出す */
    tst.b (%a0)
    beq loadfile_none
    move.b #1,LD_SHOW
    bra 1f
loadfilex:                          /* 出さない */
    tst.b (%a0)
    beq loadfile_none
    clr.b LD_SHOW
1:  movem.l %d0-%d7/%a0-%a6,-(%sp)
    move.w SYSMODE,-(%sp)
    move.w %sr,-(%sp)
    move.w #0x2700,%sr              /* ベクターと変数を切り替え終わるまで、割り込みを止める */
    clr.b AU_LOCK                   /* 理由は start_game と同じ。残ると、読み込みが始まらない */
    bsr vector_release              /* ゲームのベクターを戻す。BIOS のベクターに切り替えた後では、$68 を読んでもゲームの値が見えない */
    move.w 0x10fdc2,-(%sp)
    move.b #1,0x10fdc2              /* 読み込みの間は、表示命令を実行しない */
    bclr #7,SYSMODE
    move.b #1,CD_LOAD               /* 先に印を立てる：この後は cdda_tick が CD の割り込みを止めない */
    move.b #1,CD_IRQ                /* 読むファイルが 1 つも無くても、最後の一時停止の返事を待てるようにする */
    VEC_BIOS                        /* プログラムを上書きされても割り込みを受けられるように、BIOS のベクターにする */
    move.w #0x2000,%sr
    lea FILETAB,%a3
    clr.b (%a3)
    moveq #31,%d7
1:  tst.b (%a0)
    beq 2f
    moveq #20,%d0
    bsr name_copy
    moveq #0,%d3
    move.b (%a0)+,%d3
    move.l %a0,%d0
    addq.l #1,%d0
    bclr #0,%d0
    movea.l %d0,%a0
    move.l (%a0)+,%d4
    bsr file_add
    dbra %d7,1b
2:  bsr load_all
    move.w #0x2700,%sr              /* 元の状態に戻し終わるまで、割り込みを止める。途中でゲームの割り込みの処理が動かないようにする */
    clr.b CD_LOAD
    move.b #1,AU_READY
    move.w (%sp)+,0x10fdc2
    move.w (%sp)+,%d0
    move.w (%sp)+,SYSMODE
    VEC_GAME
    move.w %d0,%sr                  /* 呼ばれた時の割り込みの許可に戻す */
    movem.l (%sp)+,%d0-%d7/%a0-%a6
loadfile_none:
    rts
/* FILETAB のファイルを順に読み込む。 */
load_all:
    /* 曲の再生と読み込みは同時に出来ない */
    bsr vector_release              /* LOADFILE から来た時は、入口で済んでいるので何もしない */
    clr.b AU_STATE
    /* 全部のセクター数を数え、1 セクターごとの進み具合を決める */
    bsr files_find
    bsr dir_drop
    moveq #0,%d5
    lea FILETAB,%a3
1:  tst.b (%a3)
    beq 3f
    move.l F_DIR(%a3),%d0
    beq 2f
    movea.l %d0,%a1
    tst.l D_RAM(%a1)
    bne 2f
    bsr file_sectors
    add.l %d0,%d5
2:  lea 32(%a3),%a3
    bra 1b
3:  clr.l LOAD_POS
    move.l #0x800000,%d0
    tst.w %d5
    beq 4f
    move.l #0x8000,%d0
    divu %d5,%d0
    andi.l #0xffff,%d0
    lsl.l #8,%d0
    ori.b #0x80,%d0
4:  move.l %d0,LOAD_STEP
    tst.w %d5                       /* CD から読む物があり、LOADFILE で呼ばれた時だけ、画面を出す */
    beq 7f
    tst.b LD_SHOW
    beq 7f
    jsr loading_start
7:  lea FILETAB,%a3
5:  tst.b (%a3)
    beq 6f
    bsr load_file
    lea 32(%a3),%a3
    bra 5b
6:  moveq #0,%d1
    moveq #6,%d0                    /* 命令 6：一時停止 */
    bsr cd_send
    moveq #2,%d0
    bsr cd_wait_seq
    tst.b LD_ON
    beq 8f
    jmp loading_end
8:  rts
/* DIR_BUF に置いた物を消す。この後はゲームのファイルが入るので、前の内容を残さない。D0・A0 を壊す。 */
dir_drop:
    move.l DIR_BUF,%d0
    beq 2f
    movea.l %d0,%a0
    move.l ROOT_LEN,%d0
    lsl.l #8,%d0
    lsl.l #1,%d0                    /* セクター数×512 ロング */
1:  clr.l (%a0)+
    move.b #0,WD
    subq.l #1,%d0
    bne 1b
    clr.l DIR_BUF
2:  rts
/* A1 のファイルのセクター数を D0 に返す。 */
file_sectors:
    move.l D_SIZE(%a1),%d0
    addi.l #2047,%d0
    lsr.l #8,%d0
    lsr.l #3,%d0
    rts
/* A3 の 1 件を読み込む。無いファイルは飛ばす。 */
load_file:
    move.l F_DIR(%a3),%d0
    beq 9f
    movea.l %d0,%a1
    move.b F_KIND(%a3),UP_KIND
    move.b F_BANK(%a3),UP_BANK
    move.l F_DEST(%a3),UP_DEST
    cmpi.b #1,UP_KIND
    bne 1f
    tst.b LD_ON                     /* ローディング画面を出している間は、消さない。ゲームの字の絵は、控えの方へ書く */
    bne 1f
    move.b #1,FIX_OFF
1:  bsr load_bus
    bne 5f
    bsr bus_take
5:  bsr file_sectors
    beq 4f
    move.l D_RAM(%a1),%d1
    beq 2f
    move.l %d1,UP_SRC               /* 先に RAM へ読んである */
    lsl.l #8,%d0
    lsl.l #3,%d0
    move.l %d0,UP_SIZE
    move.l %a3,-(%sp)               /* 転送は A3 を壊す */
    jsr loading_put
    movea.l (%sp)+,%a3
    bra 4f
2:  move.w %d0,CD_LEFT
    clr.w PAT_REM
    move.l D_LBA(%a1),CD_LBA
    bsr cd_read
    cmpi.b #8,F_KIND(%a3)
    bne 4f
    /* RAM へ先に読んだファイル。次からは元の拡張子の名前で探されるので、一覧の名前を直して番地を覚える。 */
    move.l F_DEST(%a3),D_RAM(%a1)
    movea.l %a1,%a0
3:  cmpi.b #0x2e,(%a0)+
    bne 3b
    lea ext_table(%pc),%a2
5:  move.b (%a2),%d0
    beq 4f
    move.b 1(%a2),%d1
    cmp.b 1(%a0),%d1
    bne 6f
    move.b 2(%a2),%d1
    cmp.b 2(%a0),%d1
    bne 6f
    move.b %d0,(%a0)
    bra 4f
6:  addq.l #4,%a2
    bra 5b
4:  bsr load_bus
    bne 7f
    bsr bus_release
7:  move.b #0,FIX_OFF
    tst.b F_KIND(%a3)               /* 種類 0（プログラム）を 0 番地へ読んだ時は、控えを作り直す */
    bne 9f
    tst.l F_DEST(%a3)
    bne 9f
    suba.l %a0,%a0
    lea VEC_COPY,%a1
    move.w %sr,%d1
    move.w #0x2700,%sr
    VEC_GAME                        /* 読み込みの間は、先頭 $80 バイトに BIOS のベクターが見えている。RAM の方を写す */
    moveq #0x80/4-1,%d0
8:  move.l (%a0)+,(%a1)+
    dbra %d0,8b
    VEC_BIOS
    move.w %d1,%sr
    move.w #0x780/4-1,%d0
8:  move.l (%a0)+,(%a1)+
    dbra %d0,8b
9:  rts
/* ローディング画面を出している間の FIX のファイルなら Z=0。その時は loading_put がバスを受け持つ。 */
load_bus:
    cmpi.b #1,UP_KIND
    bne 1f
    tst.b LD_ON
    rts
1:  cmp.b %d0,%d0
    rts

    .include "card.s"
/* ---- CD-DA ---- */
/* ゲームが呼ぶ。D0 の上位バイト＝命令、下位バイト＝トラック（BCD）。
   命令：0＝くり返し再生、1＝1 回再生、2＝一時停止、3＝再開。4〜7 は同じ動きで、始まるまでゲームを待たせる版。レジスターは戻す。 */
cdda_command:
    move.b #1,AU_LOCK               /* 途中で垂直帰線が入ると、cdda_tick が前の曲の続きや Z80 からの命令を処理して、
                                       AU_STATE と AU_VEC の組み合わせが崩れる。預かったベクターを戻せなくなる事もある。
                                       ユーザーモードで呼ぶゲーム（Viewpoint）があるので、SR を書き換えて割り込みを止める事は出来ない（特権違反になる） */
    movem.l %d0-%d2/%a0,-(%sp)
    move.w %d0,%d1
    lsr.w #8,%d1
    bsr cdda_do
    movem.l (%sp)+,%d0-%d2/%a0
    clr.b AU_LOCK
    rts
/* D1＝命令、D0＝トラック。D0〜D2・A0 を壊す。 */
cdda_do:
    andi.b #0x7f,%d1
    cmpi.b #7,%d1
    bhi 9f
    btst #1,%d1
    bne 2f
    tst.b %d0
    beq 9f
    cmp.b TOC_LAST,%d0
    bhi 9f
    move.b %d1,AU_CMD
    move.b %d0,AU_TRACK
    bsr vector_hold
/* AU_TRACK の頭から再生を始める。 */
cdda_play:
    clr.b AU_KEEP
    bsr track_entry
    move.l (%a0),%d1
    lsr.l #8,%d1
    moveq #3,%d0                    /* 命令 3：この位置から再生 */
    bra 3f
2:  moveq #0,%d2
    lsr.b #1,%d1
    bcs 4f
    tst.b AU_STATE
    beq 9f
    bsr vector_release              /* 鳴り始める前に止めた時も、必ず戻す。D0 を壊す */
    cmpi.b #2,AU_STATE              /* 鳴っている途中で止めた時だけ、残り時間を覚えておく。鳴り始める前なら、まだ入っていない */
    bne 5f
    move.b #1,AU_KEEP
5:  clr.b AU_STATE
    moveq #6,%d0                    /* 命令 6：一時停止 */
    moveq #0,%d1
    bsr cd_send
    move.b #1,CD_IRQ
    move.b #1,AU_READY
9:  rts
4:  cmpi.b #2,AU_STATE              /* 鳴っている間に「再開」が来た時も、残り時間はそのまま */
    bne 6f
    move.b #1,AU_KEEP
6:  moveq #7,%d0                    /* 命令 7：再開 */
    moveq #0,%d1
3:  bsr cd_send
    move.b #1,AU_STATE
    clr.b AU_READY
    move.w CD_SEQ,AU_SEQ
    move.b #1,CD_IRQ
    rts
/* 「待つ」命令（D1 のビット 2 が 1）と、ゲームが始まって最初の命令の時に、曲が鳴り始めるまでゲームの垂直帰線の
   処理を止める。RAM のベクターを BIOS の処理に差し替え、元の値を AU_VEC に預かる。
   ゲームの見出しの $107 のビット 7 が 1 の時は、止めない約束。cdda_do から呼ばれる。レジスターは変えない。 */
vector_hold:
    btst #2,%d1
    bne 1f
    tst.b AU_FIRST
    bne 9f
1:  move.b #1,AU_FIRST
    tst.b 0x107
    bmi 9f
    tst.l AU_VEC
    bne 9f                          /* もう止めている */
    cmpi.l #0xc00438,0x68           /* BIOS のベクターになっている（ゲームへ渡す前の待ち時間など）なら、止める物が無い。 */
    beq 9f                          /* ここで預かると、後で戻す時に、ゲームのベクターを BIOS の番地で上書きしてしまう */
    move.l 0x68,AU_VEC
    move.l #0xc00438,0x68
9:  rts
/* 預かったベクターを戻す。待っている間にゲームが書き換えていたら、その値を残す。D0 を壊す。 */
vector_release:
    move.l AU_VEC,%d0
    beq 9f
    clr.l AU_VEC
    cmpi.l #0xc00438,0x68
    bne 9f
    move.l %d0,0x68
9:  rts
/* SETCDDMODE（公開資料の名前）。D0 の下位バイトが 0 以外なら $FF0017 のビット 0 を 1、0 なら 0 にする。レジスターは変えない。 */
cdd_mode:
    tst.b %d0
    beq 1f
    bset #0,0xff0017
    rts
1:  bclr #0,0xff0017
    rts
/* AU_TRACK の TOC の番地を A0 に返す。D0・D1 を壊す。 */
track_entry:
    moveq #0,%d0
    move.b AU_TRACK,%d0
    move.w %d0,%d1
    lsr.b #4,%d1
    mulu #6,%d1                     /* BCD を 2 進へ：値−6×上位の桁 */
    sub.w %d1,%d0
    add.w %d0,%d0
    add.w %d0,%d0
    lea TOC,%a0
    adda.w %d0,%a0
    rts
/* 垂直帰線ごとに呼ばれる。Z80 からの命令を受け取り、再生の始まりと曲の終わりを調べる。 */
cdda_tick:
    tst.b AU_LOCK
    bne 9f
    tst.b CD_LOAD
    bne 9f
    tst.b UP_BUSY
    bne 9f
    move.b #1,CD_IRQ
    tst.b CD_BUSY                   /* ゲームが自分で読み込んでいる間は、曲の処理をしない */
    bne 9f
    tst.b LOADING
    bne 9f
    move.b Q_OUT,%d0
    cmp.b Q_IN,%d0
    bne 9f
    move.l AU_MAIL,%d0
    beq 1f
    movea.l %d0,%a1
    move.b #0,0xff0127              /* Z80 を止めて、命令とトラックを読む */
    move.b #4,A_KIND
    moveq #0,%d0
    move.b 1(%a1),%d1
    move.b 3(%a1),%d0
    btst #1,%d1                     /* 再生の命令なのにトラックが 0 の間は、Z80 がまだ書いている途中 */
    bne 2f
    tst.b %d0
    beq 3f
2:  move.b #0,1(%a1)
    move.b #0,3(%a1)
    move.b #0,0xff0147
    bsr cdda_do
    bra 1f
3:  move.b #0,0xff0147
1:  move.b AU_STATE,%d0
    beq 8f
    subq.b #1,%d0
    bne 5f
    /* 始まるのを待っている間：命令を送った後の返事が「再生中」（1）になるまで待つ */
    tst.b CD_PEND
    bne 9f
    move.w CD_SEQ,%d0
    sub.w AU_SEQ,%d0
    cmpi.w #3,%d0
    blo 9f
    cmpi.b #1,CD_RX
    bne 9f
    move.b #2,AU_STATE
    move.b #1,AU_READY
    bsr vector_release
    tst.b AU_KEEP                   /* 再開の時は、止めた時の残りから数え続ける。入れ直すと、曲の終わりを過ぎて次の曲へ進む */
    bne 9f
    bsr track_length
    bra 9f
5:  tst.w AU_LEFT
    beq 6f
    subq.w #1,AU_LEFT
    bra 8f
6:  btst #0,AU_CMD
    beq 7f
    moveq #2,%d1
    bra cdda_do                   /* 1 回だけ：止める */
7:  bsr cdda_play                 /* くり返し：頭から始め直す。本物は、くり返しの間は AU_READY を 1 のままにする。 */
    move.b #1,AU_READY            /* 0 にすると、その 2〜3 フレームに押されたスタートを受け付けない */
    rts
8:  tst.b CD_PEND
    bne 9f
    tst.b CD_TAIL                   /* 送った直後に止めると、次に通信するまで命令が実行されない（曲の停止が約 6 秒遅れた） */
    bne 9f
    move.b #0,CD_IRQ                /* 通信する事が無い間は、割り込みでゲームを遅くしない */
9:  rts
/* 曲の頭へ戻るまでの時間を AU_LEFT に入れる：次のトラックとの差（分と秒）×60−570。
   570（9.5 秒）は、本物の BIOS がこの値だけ早く戻す事を調べて決めた。短い曲では負になり、大きな数として最後まで鳴る。 */
track_length:
    bsr track_entry
    move.b 4(%a0),%d0
    bsr from_bcd
    move.w %d0,%d2
    move.b (%a0),%d0
    bsr from_bcd
    sub.w %d0,%d2
    mulu #60,%d2
    move.b 5(%a0),%d0
    bsr from_bcd
    add.w %d0,%d2
    move.b 1(%a0),%d0
    bsr from_bcd
    sub.w %d0,%d2
    mulu #60,%d2
    subi.w #570,%d2
    move.w %d2,AU_LEFT
    rts
/* D0 の BCD 1 バイトを、2 進の語にする。D1 を壊す。 */
from_bcd:
    andi.w #0xff,%d0
    move.w %d0,%d1
    lsr.w #4,%d1
    mulu #6,%d1
    sub.w %d1,%d0
    rts

/* ---- 表示の初期化 ---- */
palette_clear:
    lea PALETTE,%a0
    move.w #2047,%d0
1:  clr.l (%a0)+
    dbra %d0,1b
    move.b #0,WD
    rts
/* FIX の表を、空白（$0FF）と端の目隠し（$020）にする。公開資料の FIX_CLEAR。 */
fix_clear:
    movem.l %d0-%d1/%a0,-(%sp)
    move.b #0,WD
    lea VDATA,%a0
    move.w #1,VSTEP
    move.w #0x7000,VADDR
    moveq #0x20,%d1
    moveq #31,%d0
1:  move.w %d1,(%a0)
    dbra %d0,1b
    move.w #0xff,%d1
    move.w #1215,%d0
2:  move.w %d1,(%a0)
    dbra %d0,2b
    moveq #0x20,%d1
    moveq #31,%d0
3:  move.w %d1,(%a0)
    dbra %d0,3b
    movem.l (%sp)+,%d0-%d1/%a0
    rts
/* スプライトを画面の外へ動かす。公開資料の LSP_1st。CD 版は 0 番から 511 番までの全部に書く。 */
sprites_clear:
    movem.l %d0-%d2/%a0-%a1,-(%sp)
    move.b #0,WD
    lea VDATA,%a0
    lea lsp_init(%pc),%a1
    move.w #1,VSTEP
    moveq #2,%d2
1:  move.w (%a1)+,VADDR
    move.w (%a1)+,%d1
    move.w #511,%d0
2:  move.w %d1,(%a0)
    nop
    dbra %d0,2b
    dbra %d2,1b
    movem.l (%sp)+,%d0-%d2/%a0-%a1
    rts
lsp_init:
    .word 0x8000,0x0fff             /* 縮小率：等倍 */
    .word 0x8200,0x0000             /* 縦の位置と高さ：0 は非表示 */
    .word 0x8400,0xb000             /* 横の位置：画面の外 */

    .include "screen_data.s"
    .include "splash.s"
    .include "loading.s"
    .include "player.s"

    /* 真説サムライスピリッツ 武士道烈伝 は、読み込みの間、ここから 16KB を FIX のタイル 0〜$1FF へ直接写し、画面の余白に使う。
       空白のタイルにしておく。 */
    .org 0x7c000,0xff
    .space 0x4000,0
    .org 0x80000,0xff
