/* MVS 版の、ゲーム中のメモリーカードの案内の画面。boot.s が .include で読み込む（card.s の後）。
   画面と処理は AES 版と共有の card_ask.s。ここでは、MVS 版に無い部品と文だけを用意する。
   字は、カートリッジの FIX の絵に入っている縦 16 点の字を使う。基板の字へ切り替えると、音の CPU の ROM も替わって音が止まるため。 */
    .equ CE_ARCADE,1
    .equ SYSMODE,0x10fd80           /* ビット 7＝ゲームが垂直帰線を受け持っている */
    .equ VBL_WAIT,0x10fe8c          /* 1 を書くと、bios_irq1 が垂直帰線の処理の最後に 0 へ戻す */
    .equ MESS_POINT,0x10fdbe        /* 表示の命令を次に書く番地 */
    .equ MESS_BUSY,0x10fdc2         /* 0 でなければ、ゲームが表示の命令を書いている途中 */
    .equ MESS_BASE,0x10ff00         /* 表示の命令を置く所の先頭 */
    .equ MM_ROWS,8                  /* 一覧の 1 画面の件数（2 のべき乗） */
    .equ MM_BLANK,0x120             /* 印を消す時の空白（上半分のタイル） */
    .macro MM_PUT                   /* タイル D0 の上半分と下半分を、VADDR に入れた場所へ書く。D0 を壊す */
    move.w %d0,VDATA
    addi.w #0x100,%d0
    move.w %d0,VDATA
    .endm

/* ゲームが呼ぶ（CARD_ERROR）。成功（0）とカードなし（$80）では、何もせずにすぐ戻る。
   この 2 つの時の処理の長さは変えない。カードが無くても毎回呼び、待ち時間のループの回数で乱数を進めるゲームがあるため（fightfev）。 */
mvs_card_error:
    cmpi.b #0x81,C_ANS
    blo.s 1f                        /* 分岐する方を「何もしない」側にして、前の版と同じサイクル数にする */
    bra.s ce_card_error
1:  rts

    .include "card_ask.s"
    .include "memory_char.s"
mm_t_broken:
    .asciz "THE SAVE DATA IS DAMAGED"
mm_t_protected:
    .asciz "THE CARD IS WRITE PROTECTED"
mm_t_full:
    .asciz "NOT ENOUGH FREE SPACE"
mm_t_changed:
    .asciz "THE CARD WAS CHANGED"
mm_t_sure:
    .asciz "DELETE THIS DATA?  A:YES  B:NO"
mm_t_any:
    .asciz "ANY BUTTON: OK"
    .even
