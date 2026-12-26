/* ネオジオMVS（業務用）の互換BIOSの本体（68000）。公開されているBIOSの呼び出しを、独自のコードで実装した物。 */
    .cpu 68000
    .text
    /* 番地はSNKの開発資料とNeoGeo Development Wikiのメモリーマップに従う。 */
    .equ STACK,0x10f300             /* ゲームへ渡す時のスタック */
    .equ BSTACK,0x10fb00            /* BIOSが保存データを読み書きする間のスタック。ゲームの保存領域は$10F2FFまで使えるため分ける */
    .equ LSPCMODE,0x3c0006          /* タイマー割り込みの許可と、自動アニメーションの速さ */
    .equ WD,0x300001
    .equ IRQACK,0x3c000c
    .equ VADDR,0x3c0000
    .equ VDATA,0x3c0002
    .equ VSTEP,0x3c0004
    .equ BG,0x401ffe
    /* このBIOSだけが使う変数は$10FB00から、スタック（BSTACK）はその手前に置く。
       MAMEで277セットを動かして記録した時、$10F628〜$10FBFFにはどのゲームも書き込まなかった。
       ほかの場所は、pnyaaなどが初期化で消したり、rbff2などのロゴの処理が作業用に使ったりするので、
       クレジットなどが書き換わる。 */
    .equ STATE,0x10fb00
    .equ REQ,0x10fdae
    .equ MODE,0x10fdaf
    .equ STAT,0x10fdac
    .equ FRAME,0x10fe88
    .equ V_CREDIT,0x10fb01
    .equ COIN_LAST,0x10fb02
    .equ OLD_CREDIT,0x10fb03
    .equ FLAGS,0x10fdb4
    .equ BK_BLOCK,0x10fb06          /* 今のゲームが使うバックアップRAMのブロック番号（0〜7） */
    .equ DEMO_END,0x10fb04          /* 1＝デモ終了をゲームへ知らせるのを待っている */
    .equ START_SKIP,0x10fb05        /* 開始を認められた後、問い合わせを休む残りフレーム数 */
    .equ DEC1,0x10fdb0
    .long STACK, 0xc00402
    .rept 23
    .long fault
    .endr
    .long bios_irq1,bios_irq2,bios_irq3
    .rept 36
    .long fault
    .endr

    .macro ABS_JMP target
      .word 0x4ef9
      .long \target
    .endm
    /* ゲームが決められた番地から呼ぶための入口表。本体の処理は0xC00800から。 */
    .org 0x400,0xff
    .byte 0x80                      /* 基板の種類：業務用（MVS） */
    .byte 1                         /* 国：米国。作業RAMの$10FD83に入れる値と同じ */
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
    ABS_JMP calendar
    ABS_JMP nothing
    ABS_JMP no_card
    ABS_JMP nothing
    ABS_JMP nothing
    ABS_JMP reset
    .rept 11
    ABS_JMP nothing
    .endr
    .org 0x4c2,0xff
    ABS_JMP fix_clear
    ABS_JMP sprites_clear
    ABS_JMP mess_out
    ABS_JMP controller_setup
    ABS_JMP nothing

    .org 0x800,0xff
/* 電源投入時に呼ばれる。入力はなし。基板・作業RAM・入力を整え、使えるカートリッジの処理へ渡す。戻らない。 */
reset:
    move.w #0x2700,%sr
    movea.l #STACK,%sp
    move.b #0,WD
    move.b #0,0x3a0003    /* 基板側の例外ベクター */
    move.b #0,0x3a000b    /* 基板側の文字面 */
    move.b #0,0x3a0001    /* 影を消す */
    move.b #0,0x3a000d    /* バックアップRAMを普段は書き込み禁止にする */
    move.b #0,0x3a000f    /* 色テーブルのバンク0を選ぶ */
    move.b #0,0x380065  /* コイン投入口1を有効にする */
    move.b #0,0x380067  /* コイン投入口2を有効にする */
    move.w #0x4000,LSPCMODE
    move.w #7,IRQACK
    bsr.w fix_clear
    bsr.w sprites_clear
    lea 0x10f300,%a0
    move.w #831,%d0
1:  clr.l (%a0)+
    move.b #0,WD
    dbra %d0,1b
    /* 色テーブルを2つとも0（黒）にする。背景色を自分で書かないゲームは、ここで決めた色のまま表示される。 */
    move.b #0,0x3a001f      /* バンク1 */
    bsr.w palette_clear
    move.b #0,0x3a000f      /* バンク0。ゲームへはこちらを選んだまま渡す */
    bsr.w palette_clear
    /* 公開仕様のカートリッジ識別欄と、ゲーム側のUSER入口を確認する。 */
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

    move.b #0x80,0x10fd82
    move.b #1,0x10fd83
    move.b #1,STATE
    move.l #0x10ff00,0x10fdbe /* 表示命令の未登録位置 */
    bsr.w controller_setup
    bsr.w calendar
    bsr.w load_soft_dips
    move.b 0x320001,%d0
    andi.b #1,%d0
    move.b %d0,COIN_LAST
    bsr.w mirror_credit
    bsr.w sound_prepare
    move.b #0,0x3a001b    /* ゲーム側の文字と音源へ切り替える */
    bsr.w sound_init
    move.b #0,0x3a0013    /* ゲーム側の例外ベクターを選ぶ */
    movea.l #BSTACK,%sp
    bsr.w backup_check
    tst.b %d0
    bne.w return_registered
    move.b #0,REQ
    move.b #0,MODE
    move.b #0x80,0x10fd80
    bra.w enter_user
return_registered:
    bsr.w backup_load
    bra.w return_go

/* ゲームが処理を返す時に呼ばれる。入力はRAM上のクレジット。デモか開始画面を指定してゲームへ戻す。 */
sys_return:
    move.w #0x2700,%sr
    movea.l #BSTACK,%sp
    bsr.w backup_save
    /* MESS_OUTの途中か、ゲームが行列を書いている途中で割り込みから来た時は、BUSYを消す人がいなくなるので、ここで空にする。 */
    tst.b 0x10fdc2
    beq.s return_go
    move.l #0x10ff00,0x10fdbe
    clr.b 0x10fdc2
return_go:
    move.b #0,WD
    move.b #2,STATE
    move.b #2,REQ
    tst.b V_CREDIT
    beq.s 1f
    move.b #3,REQ
    move.w #0x303b,0x10fdda /* 開始画面の残り時間：30秒（BCD）と、1秒の中のフレーム数59 */
1:  clr.b DEMO_END
    move.b #1,MODE
    move.b #0x80,0x10fd80
    bra.w enter_user        /* 割り込みは止めたまま渡す。許可する時機はゲームが決める */

/* ゲームのUSER入口へ進む。D0はREQの値、ほかのデータレジスターは0にする。
   ゲームの中のスロットを数える処理は、D6の下位8ビットだけに数を入れて16ビットで数えるので、
   上位に前の値が残っていると、無いスロットまで選び続ける。A5はBIOSの作業RAMの先頭（$10F300）。 */
enter_user:
    move.w #0x4000,LSPCMODE /* 前の処理が使ったタイマー割り込みを止める */
    move.w #7,IRQACK
    bsr.s clear_data_regs
    movea.l #STACK,%sp      /* 保存領域を壊さないように、最後のサブルーチン呼び出しの後で切り替える */
    move.b REQ,%d0
    lea 0x10f300,%a5
    jmp 0x122
/* ゲームの処理を呼ぶ直前に呼ばれる。D0〜D7を0にする。下位8ビットだけに値を入れて16ビットで使うゲームがあるため。 */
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

/* 起動時に呼ばれる。今のゲーム（見出しの$108の番号）を、バックアップRAMの登録表から探す。
   登録表は$D00124から8組の{ゲームの番号, ブロックの番号}で、空きはブロックの番号が$FFFF。
   登録済みならD0=1、新しく登録したならD0=0を返し、使うブロックの番号をBK_BLOCKに入れる。 */
backup_check:
    move.b #0,0x3a001d
    lea bk_sign(%pc),%a0
    lea 0xd00010,%a1
    moveq #3,%d1
1:  cmpm.l (%a0)+,(%a1)+
    dbne %d1,1b
    beq.s 2f
    bsr.w bk_format                 /* 印が無い：初めて使うか、中身が壊れている */
2:  move.w 0x108,%d0
    lea 0xd00124,%a0
    moveq #7,%d1
3:  move.w (%a0)+,%d3
    move.w (%a0)+,%d2
    cmp.w %d0,%d3
    bne.s 4f
    cmpi.w #8,%d2
    blo.s bk_found
4:  dbra %d1,3b
    /* 登録が無い。使われているブロックをD4のビットに、最初の空きの組の番地をA1に集める。 */
    moveq #0,%d4
    suba.l %a1,%a1
    lea 0xd00124,%a0
    moveq #7,%d1
5:  move.w 2(%a0),%d2
    cmpi.w #8,%d2
    bhs.s 6f
    bset %d2,%d4
    bra.s 7f
6:  move.l %a1,%d3
    bne.s 7f
    movea.l %a0,%a1
7:  addq.l #4,%a0
    dbra %d1,5b
    move.l %a1,%d3
    bne.s 8f
    lea 0xd00140,%a1                /* 8組とも埋まっている：最後の組を今のゲームに使う */
    move.w 2(%a1),%d2
    bclr %d2,%d4
8:  moveq #0,%d2                    /* 使われていないブロックの中で、いちばん小さい番号を選ぶ */
9:  btst %d2,%d4
    beq.s 1f
    addq.w #1,%d2
    bra.s 9b
1:  move.w %d0,(%a1)+
    move.w %d2,(%a1)
    move.w %d2,BK_BLOCK
    bsr.s bk_data                   /* 前のゲームのデータが残っている事があるので、ブロックを消す */
    move.w #0x3ff,%d1
2:  clr.l (%a1)+
    move.b #0,WD
    dbra %d1,2b
    bsr.s bk_dips
    lea 0x10fd84,%a0
    moveq #3,%d1
3:  move.l (%a0)+,(%a1)+
    dbra %d1,3b
    moveq #0,%d0
    bra.s bk_end
bk_found:
    move.w %d2,BK_BLOCK
    moveq #1,%d0
bk_end:
    move.b #0,0x3a000d
    rts
/* A1に、今のゲームのデータの番地（$D00320から$1000ごと）を返す。D2を壊す。 */
bk_data:
    move.w BK_BLOCK,%d2
    andi.w #7,%d2
    lsl.w #8,%d2
    lsl.w #4,%d2
    lea 0xd00320,%a1
    adda.w %d2,%a1
    rts
/* A1に、今のゲームのソフトディップの番地（$D00220から16バイトごと）を返す。D2を壊す。 */
bk_dips:
    move.w BK_BLOCK,%d2
    andi.w #7,%d2
    lsl.w #4,%d2
    lea 0xd00220,%a1
    adda.w %d2,%a1
    rts
/* バックアップRAMを全部消し、印・空の登録表・筐体の設定の初期値を書く。書き込みは呼び出し元が許可しておく。 */
bk_format:
    lea 0xd00000,%a1
    move.w #0x3fff,%d1
2:  clr.l (%a1)+
    move.b #0,WD
    dbra %d1,2b
    lea bk_sign(%pc),%a0
    lea 0xd00010,%a1
    moveq #3,%d1
3:  move.l (%a0)+,(%a1)+
    dbra %d1,3b
    lea 0xd00124,%a1
    moveq #7,%d1
4:  move.l #0x0000ffff,(%a1)+
    dbra %d1,4b
    /* 筐体の設定の初期値（公開資料の$D0003A〜$D00047）。コイン1枚で1クレジット、強制スタート30秒、1スロットの基板（値は2） */
    lea bk_cabinet(%pc),%a0
    lea 0xd0003a,%a1
    moveq #6,%d1
6:  move.w (%a0)+,(%a1)+
    dbra %d1,6b
    rts
bk_cabinet:
    .byte 0x01,0x01,0x01,0x02   /* P1・P2のコイン数と加算するクレジット */
    .byte 0x01,0x01,0x01,0x03   /* $D0003E〜$D00041：公開資料に記載がない。本物の値を記録した物 */
    .byte 0x00,0x00,0x30,0x3b   /* ゲーム選択・強制スタート有効・30秒・フレーム */
    .byte 0x00,0x02             /* デモの音あり・スロットの数 */
bk_sign:
    .ascii "BACKUP RAM OK !"
    .byte 0x80
/* ゲームの保存領域（見出しの$10Eが番地、$112が大きさ）の範囲を調べる。A0=番地、D1=大きさ。使えない時はD1=0。 */
backup_area:
    moveq #0,%d1
    move.l 0x10e,%d0
    cmpi.l #0x100000,%d0
    blo.s 1f
    cmpi.l #0x10f300,%d0
    bhs.s 1f
    movea.l %d0,%a0
    move.w 0x112,%d1
    cmpi.l #0x1000,%d1
    bhi.s 2f
    add.l %d1,%d0
    cmpi.l #0x10f300,%d0
    bls.s 1f
2:  moveq #0,%d1
1:  rts
/* バックアップRAMから、ゲームの設定と保存領域を戻す。 */
backup_load:
    bsr.w bk_dips
    lea 0x10fd84,%a0
    moveq #3,%d1
1:  move.l (%a1)+,(%a0)+
    dbra %d1,1b
    bsr.s backup_area
    bsr.w bk_data
    bra.s 3f
2:  move.b (%a1)+,(%a0)+
    subq.l #1,%d1
3:  tst.l %d1
    bne.s 2b
    rts
/* ゲームの保存領域をバックアップRAMへ書く。 */
backup_save:
    move.b #0,0x3a001d
    bsr.s backup_area
    bsr.w bk_data
    bra.s 3f
2:  move.b (%a0)+,(%a1)+
    move.b #0,WD
    subq.l #1,%d1
3:  tst.l %d1
    bne.s 2b
    move.b #0,0x3a000d
    rts

/* 有効なカートリッジがない時と異常時に入る。何も返さず、監視タイマーだけを更新して待つ。 */
idle:
    move.w #0x50bc,BG       /* 水色：カートリッジを認識できなかった印 */
idle_loop:
    move.b #0,WD
    bra.s idle_loop
/* 未処理の例外から呼ばれる。割り込みを止め、背景色を変えて待機に入る。 */
fault:
    move.w #0x2700,%sr
    move.b #0,0x3a0003
    move.b #0,0x3a000f
    move.w #0x4f00,BG       /* 赤：例外が起きた印 */
    bra.s idle_loop

/* 垂直帰線割り込みから呼ばれる。表示命令と入力を処理し、割り込んだ場所へ戻る。 */
bios_irq1:
    move.w #4,IRQACK
    tst.b 0x10fee3
    bne.s 9f
    bsr.w mess_out
9:  bsr.w sys_io
    clr.b 0x10fe8c          /* ゲームは、ここに1を書いて0に戻るのを待つ事で、次の垂直帰線を待つ */
    rte
/* 第2割り込み（タイマー）の入口。タイマー割り込みを止めてから要求を消し、割り込んだ場所へ戻る。 */
bios_irq2:
    move.w #0x4000,LSPCMODE
    move.w #2,IRQACK
    rte
/* 第3割り込みの入口。対応する要求を消し、割り込んだ場所へ戻る。 */
bios_irq3:
    move.w #1,IRQACK
    rte
/* 割り込みやゲームから呼ばれる。コントローラーと開始ボタンを読み、押した瞬間と保持状態を作業RAMへ記録する。レジスターは戻す。 */
sys_io:
    movem.l %d0-%d7/%a0-%a6,-(%sp)
    lea 0x10fd94,%a0
    move.b 0x300000,%d0
    bsr.w capture_pad
    lea 0x10fd9a,%a0
    move.b 0x340000,%d0
    bsr.w capture_pad
    move.b 0x380000,%d0
    not.b %d0
    andi.b #5,%d0
    move.b STAT,%d1
    move.b %d0,STAT
    not.b %d1
    and.b %d0,%d1
    move.b %d1,STAT+1
    addq.l #1,FRAME
    move.b #0,WD
    /* 毎フレーム、バックアップRAMを書き込み禁止へ戻す。kof95などは、この禁止で$D00100への書き込みが
       無効になる事を利用して、正規の基板かを調べている。 */
    move.b #0,0x3a000d
    bsr.w coin_and_start
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts

/* 入力を読んだ後に呼ばれる。コインの変化とP1開始を見て、必要ならクレジットを更新し、ゲームに開始を問い合わせる。 */
coin_and_start:
    move.b 0x320001,%d0
    andi.b #1,%d0
    move.b COIN_LAST,%d2
    move.b %d0,COIN_LAST
    tst.b %d0
    bne.s start_check
    tst.b %d2
    beq.s start_check
    cmpi.b #9,V_CREDIT
    bhs.s start_check
    addq.b #1,V_CREDIT
    bsr.w mirror_credit
    cmpi.b #2,REQ
    bne.s start_check
    cmpi.b #2,MODE          /* プレイ中のコインはデモ終了の扱いにしない */
    beq.s start_check
    move.b #1,DEMO_END
start_check:
    /* $10FD80のビット7が0の間は、ゲームが初期化などのために割り込みをBIOSに任せている。
       この間にゲームの処理を呼ぶと、準備の出来ていない変数を使ってしまうので、待つ。 */
    btst #7,0x10fd80
    beq.w end_keys
    tst.b DEMO_END
    beq.s 1f
    clr.b DEMO_END
    cmpi.b #2,MODE          /* 待っている間にプレイが始まった時は知らせない */
    beq.s 1f
    bsr.w clear_data_regs
    jsr 0x12e               /* ゲームへデモ終了を知らせる */
    bra.w sys_return        /* デモを抜けてMVSの開始画面へ進む */
1:  tst.b START_SKIP
    beq.s 2f
    subq.b #1,START_SKIP
    bra.w end_keys
2:
    /* 開始画面にいる間、残り時間を減らす。0になったら、ゲームが認めるまで毎フレーム、
       スタートを押した時と同じ問い合わせをする（公開資料の強制スタート）。 */
    cmpi.b #3,REQ
    bne.s start_button
    cmpi.b #1,MODE
    bne.s start_button
    tst.b 0x10fdda
    beq.s force_start
    subq.b #1,0x10fddb
    bcc.s start_button
    move.b #0x3b,0x10fddb
    move.b 0x10fdda,%d0
    moveq #1,%d1
    andi.b #0xef,%ccr       /* SBCDは桁借りの印も引くので、先に消す */
    sbcd %d1,%d0
    move.b %d0,0x10fdda
    bne.s start_button
force_start:
    tst.b V_CREDIT
    beq.w end_keys
    tst.b 0x10fdb6
    bne.w end_keys
    bra.s request_start
start_button:
    btst #0,STAT+1
    beq.w end_keys
    tst.b V_CREDIT
    beq.w end_keys
    cmpi.b #2,MODE
    bne.s start_from_title
    cmpi.b #2,0x10fdb6     /* 公開仕様のPLAYER_MODE=2はコンティニュー中 */
    bne.w end_keys
    bra.s request_start
start_from_title:
    cmpi.b #3,REQ
    bne.w end_keys
    tst.b 0x10fdb6
    bne.w end_keys
request_start:
    move.b V_CREDIT,OLD_CREDIT
    move.b #1,DEC1
    move.b #1,FLAGS
    bsr.w clear_data_regs   /* flipshotは、D0の上位が0でないと開始を受け付けない */
    jsr 0x128               /* コンティニューの承認をゲームに問い合わせる */
    btst #0,FLAGS
    beq.s end_keys
    move.b #1,START_SKIP
    clr.w 0x10fdda          /* 開始を認めたら残り時間を0にする。sdodgebなどは、0になるのを待って始める */
    move.b OLD_CREDIT,%d0
    cmp.b V_CREDIT,%d0
    bne.s end_keys          /* ゲームが先に消費した場合は二重に引かない */
    bsr.w credit_down
end_keys:
    rts

/* クレジット変更時に呼ばれる。バックアップRAMの1バイトだけを更新し、書き込み禁止へ戻す。 */
mirror_credit:
    /* バックアップRAMの0xD00034（P1のクレジット）へ、コインの残りを写す。 */
    move.b #0,0x3a001d
    move.b V_CREDIT,0xd00034
    move.b #0,0x3a000d
    rts
/* 入力処理から呼ばれる。D0の入力値とA0の記録先を受け取り、前回値・現在値と新規押下を記録する。 */
capture_pad:
    not.b %d0
    move.b 2(%a0),%d1
    move.b %d1,1(%a0)
    move.b %d0,2(%a0)
    not.b %d1
    and.b %d0,%d1
    move.b %d1,3(%a0)
    move.b %d1,4(%a0)
    rts
/* 起動時とゲームから呼ばれる。P1/P2のコントローラー種別を標準の1にする。 */
controller_setup:
    move.b #1,0x10fd94
    move.b #1,0x10fd9a
    rts
/* ゲームが消費できるクレジットを確認する時に呼ばれる。不足なら要求を0にする。P2の消費は未対応。 */
credit_check:
    move.l %d0,-(%sp)
    move.b V_CREDIT,%d0
    cmp.b DEC1,%d0
    bhs.s 1f
    clr.b DEC1
1:  clr.b DEC1+1           /* 1人用の試験範囲 */
    move.l (%sp)+,%d0
    rts
/* 開始が承認された時などに呼ばれる。足りる時にP1分だけ引き、消費要求を消す。 */
credit_down:
    move.l %d0,-(%sp)
    move.b DEC1,%d0
    cmp.b V_CREDIT,%d0
    bhi.s 1f
    sub.b %d0,V_CREDIT
    bsr.w mirror_credit
1:  clr.b DEC1
    clr.b DEC1+1
    move.l (%sp)+,%d0
/* 未実装または処理不要の入口。状態を変えずに戻る。 */
nothing:
    rts
/* メモリーカード用の入口。カードの読み書きは未対応なので、いつも「カードが入っていない」（$80）を返す。
   $81は「フォーマットされていない」で、pbobblenなどはカードがあると見て保存するかを聞いてくる。 */
no_card:
    move.b #0x80,0x10fdc6
    rts
/* 起動時に、音源のROMを切り替える前に呼ばれる。命令1を送り、音のCPUがRAMで待つ状態になって1を返すまで待つ。
   待たずに切り替えると、音のCPUが命令の途中で別のROMを読み、止まる事がある。待つ時間には上限がある。 */
sound_prepare:
    move.b #1,0x320000
    move.w #8191,%d1
1:  move.b #0,WD
    cmpi.b #1,0x320000
    dbeq %d1,1b
    rts
/* 起動時に呼ばれる。カートリッジ音源へ公開仕様の初期化命令3を送り、時間に上限を設けて応答を待つ。 */
sound_init:
    /* 公開の開発資料にあるとおり、ゲーム側へ渡す前にカートリッジ音源を初期化する。 */
    move.b #3,0x320000
    move.w #8191,%d1
1:  move.b #0,WD
    cmpi.b #3,0x320000
    dbeq %d1,1b
    rts
/* 起動時に呼ばれる。公開されたカートリッジ情報から使用可能な16項目の設定を選び、作業RAMへ入れる。 */
load_soft_dips:
    /* カートリッジの公開ヘッダーで米国向けを優先し、使えなければほかの地域の設定を試す。 */
    move.l 0x11a,%d0
    bsr.s validate_dip_ptr
    bcc.s dip_copy
    move.l 0x116,%d0
    bsr.s validate_dip_ptr
    bcc.s dip_copy
    move.l 0x11e,%d0
    bsr.s validate_dip_ptr
    bcs.s dip_done
dip_copy:
    movea.l %d0,%a0
    lea 16(%a0),%a0
    lea 0x10fd84,%a1
    moveq #5,%d0
1:  move.b (%a0)+,(%a1)+
    dbra %d0,1b
    moveq #9,%d0
2:  moveq #0,%d1
    move.b (%a0)+,%d1
    move.b %d1,%d2
    andi.b #15,%d2
    lsr.b #4,%d1
    cmp.b %d2,%d1
    blo.s 3f
    moveq #0,%d1
3:  move.b %d1,(%a1)+
    dbra %d0,2b
dip_done:
    rts
/* 設定読み込みから呼ばれる。D0の先頭番地から32バイトが許可範囲ならC=0、範囲外ならC=1を返す。 */
validate_dip_ptr:
    cmpi.l #0x200,%d0
    blo.s 4f
    cmpi.l #0xfffe0,%d0
    bls.s 5f
    /* 公開の設定欄32バイトが、すでに見えているプログラム領域内に収まるか確認する。領域の切り替えは行わない。 */
    cmpi.l #0x200000,%d0
    blo.s 4f
    cmpi.l #0x2fefe0,%d0
    bhi.s 4f
5:  andi #0xfe,%ccr
    rts
4:  ori #1,%ccr
    rts
/* 起動時と日付要求から呼ばれる。決め打ちの日付を返す試験用処理で、実時刻や保存は扱わない。 */
calendar:
    /* テスト用固定日付のBCD。時計の読み取り・保存は行わない。 */
    move.l #0x26010104,0x10fdd2
    clr.l 0x10fdd6
    rts
/* 起動時に呼ばれる。選ばれている色テーブル（$400000から8192バイト）を0にする。D0・A0を壊す。 */
palette_clear:
    lea 0x400000,%a0
    move.w #2047,%d0
1:  clr.l (%a0)+
    dbra %d0,1b
    move.b #0,WD
    rts
/* 起動時とゲームから呼ばれる。文字面の中央を空け、端をふさぐなど公開仕様の初期状態にする。 */
fix_clear:
    /* 公開資料のFIX_CLEARに従い、中央を空白にして両端をふさぐ。
       次の垂直帰線までに準備を終える必要があるゲーム（b2bなど）があるので、1語18サイクルで書く。 */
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
/* 起動時とゲームから呼ばれる。スプライト1～380の属性を初期化する。絵柄のデータには触らない。 */
sprites_clear:
    /* 公開仕様のLSP_1st。スプライト1～380の配置・表示の初期値を書き、絵柄は変更しない。 */
    movem.l %d0-%d1/%a0,-(%sp)
    move.b #0,WD
    lea VDATA,%a0
    move.w #1,VSTEP
    move.w #0x8001,VADDR
    move.w #0x0fff,%d1      /* 縮小率：等倍 */
    move.w #379,%d0
1:  move.w %d1,(%a0)
    dbra %d0,1b
    move.w #0x8201,VADDR
    moveq #0,%d1            /* 縦の位置と高さ：0は非表示 */
    move.w #379,%d0
2:  move.w %d1,(%a0)
    dbra %d0,2b
    move.w #0x8401,VADDR
    move.w #0xbe00,%d1      /* 横の位置：画面の外 */
    move.w #379,%d0
3:  move.w %d1,(%a0)
    dbra %d0,3b
    movem.l (%sp)+,%d0-%d1/%a0
    rts
    /* 73と41を使った独自の繰り返し式で256個の値を作る。純正データは使わない。 */
    .org 0x4200,0xff
    .set i,0
    .rept 256
    .byte ((73*i+41)&255)
    .set i,i+1
    .endr
    .org 0x4300,0xff
    .include "mess_out.s"           /* MESS_OUT（CD 版と共有） */

    .org 0x20000,0xff
