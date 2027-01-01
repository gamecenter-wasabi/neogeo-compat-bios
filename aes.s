/* ネオジオ AES 用の互換 BIOS。
   流れ：電源投入（reset）→ ゲームの初期化（USER の要求 0）→ 戻る（sys_return）→ 起動画面
   （見出しの $114 が 0 なら BIOS の物、1 ならゲームの物）→ ゲームのデモとタイトル（要求 2）。
   組み立てる時に AES_REGION を渡す：0＝日本、1＝アメリカ、2＝ヨーロッパ。 */

    .cpu 68000
    .text

    .ifndef AES_REGION
    .error "AES_REGION must be specified"
    .endif

    .if AES_REGION < 0
    .error "AES_REGION out of range"
    .endif

    .if AES_REGION > 2
    .error "AES_REGION out of range"
    .endif

    .equ STACK,0x10f300             /* ゲームに渡すスタックの上端。BIOS 用の RAM もここから始まる */
    .equ BSTACK,0x10fb00            /* BIOS の処理中に使うスタックの上端 */

    .equ WD,0x300001                /* 書くと、ウォッチドッグ（暴走した時に再起動する回路）の時計を戻す */
    .equ SOUND,0x320000             /* 音の CPU への命令 */
    .equ IRQACK,0x3c000c            /* 割り込みを受け付けた事を知らせる。ビット 2＝垂直帰線、1＝タイマー、0＝電源投入 */
    .equ LSPCMODE,0x3c0006          /* 画面の回路の設定。0x4000＝自動で動く絵の速さだけを決め、タイマーは止める */

    .equ VADDR,0x3c0000             /* ビデオ RAM の番地 */
    .equ VDATA,0x3c0002             /* ビデオ RAM のデータ */
    .equ VSTEP,0x3c0004             /* 1 回書くごとに進む番地の数 */
    .equ BG,0x401ffe                /* 背景の色 */

    .equ BIOS_VECTOR,0x3a0003       /* 書くと、例外ベクターを BIOS の物にする */
    .equ GAME_VECTOR,0x3a0013       /* 書くと、例外ベクターをゲームの物にする */
    .equ PAL0,0x3a000f              /* 色テーブル 0 番を選ぶ */
    .equ PAL1,0x3a001f              /* 色テーブル 1 番を選ぶ */

    .equ SYSMODE,0x10fd80           /* ビット 7＝ゲームが垂直帰線を受け持っている */
    .equ REQ_NEXT,0x10fd81          /* 次に USER へ渡す要求 */
    .equ MACHINE,0x10fd82           /* 0＝家庭用、$80＝業務用 */
    .equ COUNTRY,0x10fd83           /* 地域（AES_REGION と同じ） */
    .equ DIPS,0x10fd84              /* ゲームの設定。16 バイト */

    .equ STAT,0x10fdac              /* スタートとセレクトの状態。+1 は押した瞬間だけ */
    .equ REQ,0x10fdae               /* USER に渡している要求 */
    .equ MODE,0x10fdaf              /* 0＝準備中、1＝デモとタイトル、2＝ゲーム中 */
    .equ START_FLAG,0x10fdb4        /* スタートを押した人（ビット 0＝1P、1＝2P） */
    .equ PLAYERS,0x10fdb6           /* 4 人分の状態 */

    .equ MESS_POINT,0x10fdbe        /* 表示の命令を次に書く番地 */
    .equ MESS_BUSY,0x10fdc2         /* 0 でなければ、ゲームが表示の命令を書いている途中 */
    .equ MESS_BASE,0x10ff00         /* 表示の命令を置く所の先頭 */

    .equ FRAME,0x10fe88             /* 起動してからのフレーム数 */
    .equ VBL_WAIT,0x10fe8c          /* wait_vblank が 1 にし、割り込みが 0 に戻す */
    .equ START_DELAY,0x10fee1       /* スタートを受け付けるまでの残りのフレーム数。負なら受け付けない */
    .equ INT_SKIP,0x10fee3          /* 0 でなければ、割り込みの処理を省く */
    .equ INT_COUNT,0x10fee4         /* 割り込みの回数 */

    /* 標準の 2 KiB のメモリーカード。1 ワードに 1 バイト（下位）ずつ並ぶ。
       見出し $00、一覧 $40、つながりの表 $C0、その控え $100、データ $140〜（カードの中の位置）。 */
    .equ CARD,0x800000
    .equ CDIR,CARD+2*0x40
    .equ CFAT,CARD+2*0xc0
    .equ CFAT2,CARD+2*0x100
    .equ C_BYTES,2048               /* 1 区画 64 バイト × 32 */
    .equ C_LAST,31                  /* 最後の区画の番号（一覧の件数−1 と同じ） */
    .equ C_FIRST,5                  /* 0〜4 番は管理用 */
    .equ C_FATS,64                  /* 表は 64 個分あり、使うのは前半だけ */
    .equ C_KIND,0                   /* 見出しに書く種類・番地の範囲の上位・版の値 */
    .equ C_RANGE,0x10
    .equ C_VER,0
    .equ CARD_LOCK,1                /* 書き込みの前に許可が要り、ワードでしか読み書き出来ない */

    .equ C_CMD,0x10fdc4             /* カードの命令（0〜7） */
    .equ C_ANS,0x10fdc6             /* 結果。0＝成功、$80＝カードなし、$81＝未初期化、$82＝データなし、$83＝表が壊れている、$84＝容量不足、$85＝書き込めない */
    .equ C_PTR,0x10fdc8             /* データを読み書きするメインメモリーの番地 */
    .equ C_SIZE,0x10fdcc            /* 大きさ */
    .equ C_GAME,0x10fdce            /* ゲームの番号 */
    .equ C_SUB,0x10fdd0             /* 同じゲームの中の、保存の番号 */

    /* 68000 の例外ベクター。 */

    .long STACK,0xc00402

    .rept 23
    .long fault
    .endr

    .long bios_irq1,bios_irq2,bios_irq3

    .rept 36
    .long fault
    .endr

    /* ゲームから呼ばれる入口を 6 バイトにそろえる。 */

    .macro ABS_JMP target
    .word 0x4ef9
    .long \target
    .endm

    .org 0x400,0xff

    .byte 0
    .byte AES_REGION

    .rept 9
    ABS_JMP reset
    .endr

    .org 0x438,0xff

    ABS_JMP bios_irq1
    ABS_JMP bios_irq2
    ABS_JMP sys_return
    ABS_JMP sys_io
    ABS_JMP credit_check
    ABS_JMP credit_down
    ABS_JMP nothing
    ABS_JMP nothing
    ABS_JMP card
    ABS_JMP aes_card_error
    ABS_JMP nothing
    ABS_JMP nothing

    .rept 11
    ABS_JMP nothing
    .endr

    .org 0x4c2,0xff

    ABS_JMP fix_clear
    ABS_JMP sprites_clear
    ABS_JMP mess_out
    ABS_JMP controller_setup

    ABS_JMP nothing

    .org 0x500,0xff
    /* $C11000 まで空ける。.org で一度に 32 KiB より先へ進めると、GNU as が、後ろの分岐の表（.word 番地-番地）を
       遠すぎると誤って判断し、余計な命令を足す。大きさを固定の数で書くと起きない。 */
    .fill 0x11000-0x500,1,0xff


/* 処理は、全部ここから後ろに置く。$C00500〜$C01FFF と $C04300〜$C10FFF は、本物と同じ空き（$FF）のままにする。
   表の範囲を越えた所まで読むゲームがあり（ティンクルスタースプライツは $C04300、ワールドヒーローズは $C04200〜$C081FF）、
   そこにプログラムを置くと、動きの速さなどが本物と変わる。 */

/* 業務用だけの機能の入口。何もしないで戻る。 */
nothing:
credit_check:
credit_down:
    rts

/* 電源投入時の処理。
   RAM を消す間はサブルーチンを呼ばない。 */

reset:
    move.w #0x2700,%sr
    movea.l #STACK,%sp

    moveq #0,%d0

    move.b %d0,WD
    move.b %d0,BIOS_VECTOR
    move.b %d0,0x3a0001

    move.w #0x4000,LSPCMODE
    move.w #7,IRQACK

    /* カードは普段は書き込み禁止にしておく。 */

    move.b %d0,0x3a0015
    move.b %d0,0x3a0007

    /* 作業 RAM の 64 KiB を全部消す。 */

    lea 0x100000,%a0
    move.w #16383,%d1

reset_ram:
    move.l %d0,(%a0)+
    move.b %d0,WD
    dbra %d1,reset_ram

    movea.l #BSTACK,%sp

    /* 色テーブルを両方とも黒にする。 */

    move.b #0,PAL0
    bsr.w palette_clear

    move.b #0,PAL1
    bsr.w palette_clear

    bsr.w fix_clear
    bsr.w sprites_clear

    /* カートリッジの見出しと USER の入口を調べる。 */

    bsr.w check_cart

    move.b #0,MACHINE
    move.b #AES_REGION,COUNTRY

    move.l #MESS_BASE,MESS_POINT
    clr.b MESS_BUSY

    bsr.w controller_setup
    bsr.w read_pads

    /* 1P の A・B・C・D を全部押したまま起動した時は、メモリーカードの管理画面へ行く（本物と同じ操作）。
       ビット 4〜7 が A〜D で、押している間は 0。 */

    move.b 0x300000,%d0
    andi.b #0xf0,%d0
    bne.s 1f
    jmp aes_memory
1:
    bsr.w load_soft_dips

    /* 電源を入れるたびに、ゲームの初期化から始める。 */

    clr.b REQ_NEXT
    clr.b START_DELAY
    clr.b MODE

    bra.w enter_user

/* ゲームが処理を終えて BIOS へ戻った時。
   ゲームのスタックの内容は引き継がない。 */

sys_return:
    move.w #0x2700,%sr
    movea.l #BSTACK,%sp

    move.b #0,WD
    move.b #0,BIOS_VECTOR
    move.w #0x4000,LSPCMODE
    move.w #7,IRQACK

    bclr #7,SYSMODE

    move.b #0xff,START_DELAY
    clr.b INT_SKIP

    /* 前の画面の表示命令を捨てる。 */

    move.l #MESS_BASE,MESS_POINT
    clr.b MESS_BUSY

    bsr.w wait_vblank

    /* 次の処理へ渡す前に、表示を消す。 */

    bsr.w palette_clear
    bsr.w fix_clear
    bsr.w sprites_clear
    bsr.w controller_setup

    /* 初期化を終えた直後だけ、ゲームの
       起動画面の指定を調べる。 */

    tst.b REQ_NEXT
    bne.w next_demo

    /* 見出しの $114：0＝BIOS の起動画面、1＝ゲーム独自の起動画面、
       ほかの値＝起動画面なし。 */

    move.b 0x114,%d0
    beq.s bios_splash
    subq.b #1,%d0
    bne.s next_demo

    move.b #1,REQ_NEXT
    bra.w enter_user

bios_splash:
    move.b #1,REQ_NEXT
    move.b #1,SYSMODE
    bsr.w aes_splash

    /* 起動画面の表示を消してから、デモへ進む。 */

    bsr.w wait_vblank
    bsr.w palette_clear
    bsr.w fix_clear

next_demo:
    move.b #2,REQ_NEXT

/* USER に渡す要求を準備する。
   家庭用では要求 3 を使わない。 */

enter_user:
    move.w #0x2700,%sr
    movea.l #BSTACK,%sp
    move.b #0,BIOS_VECTOR

    bclr #7,SYSMODE

    clr.b INT_SKIP
    clr.b START_FLAG

    clr.l PLAYERS
    clr.l PLAYERS+4

    clr.b MODE

    tst.b REQ_NEXT
    beq.s user_ready

    move.b #10,START_DELAY

    cmpi.b #2,REQ_NEXT
    bne.s user_ready

    move.b #1,MODE

user_ready:
    /* ゲーム側の音のプログラムを初期化する。
       本体側の音の ROM は使わない。 */

    move.b #3,SOUND
    bsr.w wait_vblank

    move.w #0x2700,%sr
    move.w #0x4000,LSPCMODE
    move.w #7,IRQACK

    move.b REQ_NEXT,REQ

    moveq #0,%d0
    move.b REQ,%d0
    ori.b #0x80,%d0
    move.b %d0,SYSMODE

    clr.b 0x10febf                  /* 本物も、ゲームへ渡す前に 0 にしている */

    /* ゲームへ渡す直前にレジスターを整える。 */

    bsr.w clear_data_regs

    movea.l #STACK,%sp
    lea STACK,%a5
    /* 餓狼伝説は、A4 を決めないうちに clr.b $1F(a4) を行う。前の処理の値が残っていると、ゲームの作業 RAM が変わるので、
       A4 には BIOS の ROM の中の番地を入れておく。(a4) からの差で届く範囲（前後 32 KiB）も、全部 ROM の中。
       本物も、デモへ渡す時の A4 は、作業 RAM の外を指す（MVS・AES・CD で測った）。 */
    lea 0xc10000,%a4

    move.b REQ,%d0
    move.b %d0,WD
    move.b %d0,GAME_VECTOR

    jmp 0x122

/* 垂直帰線が来るまで待つ。
   割り込みが届かない場合は待ち続けない。 */

wait_vblank:
    move.w #0x2700,%sr

    move.b #1,VBL_WAIT
    move.w #7,IRQACK

    move.w #0x2000,%sr

    move.w #0xffff,%d6

wait_vblank_loop:
    tst.b VBL_WAIT
    beq.s wait_vblank_done

    move.b %d0,WD
    dbra %d6,wait_vblank_loop

    bra.w fault

wait_vblank_done:
    move.w #0x2700,%sr
    rts

/* 垂直帰線の割り込み。表示の命令と入力を処理する。
   mess_out と sys_io は、使うレジスターを自分で保存して戻す。 */

bios_irq1:
    move.w #4,IRQACK

    tst.b INT_SKIP
    bne.s 1f

    bsr.w mess_out
    bsr.w sys_io

    clr.b VBL_WAIT                  /* 入力まで済んでから、待っている処理へ知らせる */

1:  move.b %d0,WD                   /* 処理を省く時も、リセットされないようにする */
    addq.b #1,INT_COUNT
    rte

/* タイマーの割り込み。 */

bios_irq2:
    move.w #0x4000,LSPCMODE
    move.w #2,IRQACK
    rte

/* 電源投入時などに来る第 3 割り込み。 */

bios_irq3:
    move.w #1,IRQACK
    rte

/* ゲームが垂直帰線ごとに呼ぶ入力処理。 */

sys_io:
    movem.l %d0-%d7/%a0-%a6,-(%sp)

    bsr.w io_body

    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts

io_body:
    move.b %d0,WD
    addq.l #1,FRAME

    bsr.w read_pads

    /* 処理を切り替えている間は開始を受け付けない。 */

    tst.b START_DELAY
    bmi.s io_done
    beq.s io_start

    subq.b #1,START_DELAY
    bra.s io_done

io_start:
    btst #7,SYSMODE
    beq.s io_done

    tst.b MODE
    beq.s io_done

    bsr.w player_start

io_done:
    rts

/* 開始を押した人をゲームへ知らせる。
   クレジットの確認と減算はゲームに任せる。 */

player_start:
    moveq #0,%d0
    move.b STAT+1,%d0

    move.w %d0,%d1
    andi.w #1,%d1

    andi.w #4,%d0
    lsr.w #1,%d0

    or.w %d0,%d1
    beq.s player_start_done

    move.b %d1,START_FLAG

    bsr.w clear_data_regs
    move.b START_FLAG,%d0           /* 本物と同じく、D0 に始めたい人（上位は 0）、A5 に $10F300 を入れて呼ぶ */
    lea STACK,%a5

    jsr 0x128

player_start_done:
    rts

/* 地域に対応するゲームの設定を読み出す。
   見出しの先頭 16 バイトはゲーム名なので飛ばす。 */

load_soft_dips:
    moveq #0,%d0
    move.b COUNTRY,%d0

    lsl.w #2,%d0
    lea 0x116,%a0
    move.l (%a0,%d0.w),%d0

    /* 設定の読み出しがプログラム領域に収まるか調べる。
       下限の $122 は、設定の番地が 3 つ並ぶ欄（$116〜$121）のすぐ後ろ。
       日本の設定を $200 より前に置いているゲームは多い（samsho2・fatfury2 など）。 */

    cmpi.l #0x122,%d0
    blo.s dip_end

    cmpi.l #0xfffe0,%d0
    bls.s dip_read

    cmpi.l #0x200000,%d0
    blo.s dip_end

    cmpi.l #0x2fefe0,%d0
    bhi.s dip_end

dip_read:
    movea.l %d0,%a0
    lea 16(%a0),%a0
    lea DIPS,%a1

    moveq #5,%d1

dip_values:
    move.b (%a0)+,(%a1)+
    dbra %d1,dip_values

    moveq #9,%d1

dip_options:
    move.b (%a0)+,%d0
    lsr.b #4,%d0
    move.b %d0,(%a1)+
    dbra %d1,dip_options

dip_end:
    rts


/* カートリッジの見出しと、USER の入口を調べる。
   使えない物なら戻らずに idle へ進む。 */

check_cart:
    cmpi.l #0x4e454f2d,0x100
    bne.w idle
    /* 識別欄はNEO-GEOの7バイトまで。次の1バイトは判定に入れない。 */
    cmpi.w #0x4745,0x104
    bne.w idle
    cmpi.b #0x4f,0x106
    bne.w idle
    /* 68000で使われる3種類のJMPから行き先を求める。番地を確かめた後、公開のUSER入口0x122へ進む。 */
    move.w 0x122,%d0
    cmpi.w #0x4ef9,%d0
    beq.s user_long
    cmpi.w #0x4ef8,%d0
    beq.s user_short
    cmpi.w #0x4efa,%d0
    bne.w idle
    move.w 0x124,%d0
    ext.l %d0
    addi.l #0x124,%d0
    bra.s user_validate
user_short:
    move.w 0x124,%d0
    ext.l %d0
    bra.s user_validate
user_long:
    move.l 0x124,%d0
user_validate:
    btst #0,%d0
    bne.w idle
    /* 入口は、例外ベクター（0x7Fまで）の後ろなら受け付ける。cthd2003は0xA0に置いている。拡張領域も受け付ける。 */
    cmpi.l #0x80,%d0
    blo.w idle
    cmpi.l #0xfffff,%d0
    bls.s user_valid
    cmpi.l #0x200000,%d0
    blo.w idle
    cmpi.l #0x2fefff,%d0
    bhi.w idle
user_valid:
    rts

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

/* カートリッジを認識できなかった時と、
   続けられない例外が起きた時は黒い画面で待つ。 */

idle:
fault:
    move.w #0x2700,%sr
    movea.l #BSTACK,%sp

    move.b #0,BIOS_VECTOR

    move.b #0,0x3a0015
    move.b #0,0x3a0007

    move.b #0,PAL0
    bsr.w palette_clear

    move.b #0,PAL1
    bsr.w palette_clear

idle_loop:
    move.b #0,WD
    bra.s idle_loop

    /* CD 版・MVS 版と同じ処理。 */

    .include "clear.s"
    .include "pads.s"

    .include "mess_out.s"

    .include "card.s"

    .include "aes_splash.s"
    .include "aes_memory.s"
    .include "card_ask.s"

    /* $2000〜$42FF は、組み立てた後に、tables.py がゲームの使う表を書き込む（角度・距離・正弦と、$4200 から乱数の表）。 */

    .org 0x20000,0xff
