/* 1 人分の入力から、押した瞬間と自動連射を作る処理。MVS 版（boot.s）と、CD 版・AES 版（pads.s から）が .include で読み込む。 */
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
