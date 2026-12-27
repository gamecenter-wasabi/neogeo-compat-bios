/* コントローラーを読む処理。CD 版（cd.s）と AES 版（aes.s）が .include で読み込む。使う側が STAT の番地を決めておく。 */
/* 2 人分の入力と、開始・セレクトを読む。 */
read_pads:
    lea 0x10fd94,%a0
    move.b 0x300000,%d0
    bsr capture_pad
    lea 0x10fd9a,%a0
    move.b 0x340000,%d0
    bsr capture_pad
    move.l 0x10fd94,0x10fee8        /* 同じ内容の写し（公開資料の新しい形式の入力） */
    move.w 0x10fd98,0x10feec
    move.l 0x10fd9a,0x10feee
    move.w 0x10fd9e,0x10fef2
    move.b 0x380000,%d0
    not.b %d0
    andi.b #15,%d0                  /* ビット 0・1＝1P の開始・セレクト、2・3＝2P */
    move.b STAT,%d1
    not.b %d1
    and.b %d0,%d1
    move.b %d0,STAT
    move.b %d1,STAT+1
    move.b %d0,0x10fedc
    move.b %d1,0x10fedd
    rts
/* D0＝反転前の入力、A0＝記録先。+1 前回、+2 今回、+3 押した瞬間、+4 押した瞬間と自動連射、+5 連射の残り時間。
   入力の全体が変わらないまま押し続けると、押した瞬間の 17 回後の垂直帰線から 9 回ごとに +4 が立つ（本物と同じ）。 */
capture_pad:
    not.b %d0
    move.b 2(%a0),%d1
    move.b %d1,1(%a0)
    move.b %d0,2(%a0)
    cmp.b %d0,%d1
    bne 1f
    subq.b #1,5(%a0)
    bpl 2f
    move.b #8,5(%a0)
    move.b %d0,4(%a0)
    bra 3f
1:  move.b #16,5(%a0)
    move.b %d0,4(%a0)
    bra 3f
2:  clr.b 4(%a0)
3:  not.b %d1
    and.b %d0,%d1
    move.b %d1,3(%a0)
    rts
/* コントローラーの種別を、標準の 1 にする。 */
controller_setup:
    move.b #1,0x10fd94
    move.b #1,0x10fd9a
    rts
