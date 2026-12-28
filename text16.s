/* 縦 16 点の字を FIX の表へ書く処理。AES 版の管理画面（aes_memory.s）と、MVS 版の設定画面（settings.s）が .include で読み込む。
   字の絵は、上半分がタイル $100＋文字の番号、下半分が $200＋文字の番号。使う側が VSTEP・VADDR・VDATA を決めておく。 */
/* A0 の字（0 で終わる）を、FIX の表の D0 から横へ書く。D1＝色の組の語。D2 を壊す（CD 版の pl_text は A0 も壊すので、呼ぶ側は A0 も壊れる物として扱う）。 */
pl_text:
    movem.l %d0-%d1/%a0,-(%sp)
    move.w #32,VSTEP                /* 1 文字ごとに右の列へ */
    addi.w #0x100,%d1               /* 上半分 */
    bsr 1f
    movea.l 8(%sp),%a0              /* 同じ字を、1 行下に下半分で */
    addq.w #1,%d0
    addi.w #0x100,%d1
    bsr 1f
    move.w #1,VSTEP
    movem.l (%sp)+,%d0-%d1/%a0
    rts
1:  move.w %d0,VADDR
2:  moveq #0,%d2
    move.b (%a0)+,%d2
    beq 3f
    add.w %d1,%d2
    move.w %d2,VDATA
    bra 2b
3:  rts
