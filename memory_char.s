/* セーブデータの画面で使う、字の変換。memory.s（CD 版・AES 版の管理画面）と card_ask_mvs.s（MVS 版）が .include で読み込む。 */
/* D0 の下位 4 ビットを 16 進の字にして (A1)+ へ。D0 は変えない。D1 を壊す。 */
mm_hex:
    moveq #15,%d1
    and.w %d0,%d1
    move.b mm_digits(%pc,%d1.w),(%a1)+
    rts
mm_digits:
    .ascii "0123456789ABCDEF"
/* 字 D0 を (A1)+ へ。0 は空白、字の絵が無い番号は「?」にする。D0 を壊す。
   番号は本物の BIOS と同じ：$20〜$7E＝英数字、$80〜$BB＝ひらがな、$C0〜$FB＝カタカナ。仮名の題名を付けるゲームがある（真説サムライスピリッツ 武士道烈伝）。 */
mm_char:
    tst.b %d0
    bne 1f
    moveq #' ',%d0
1:  cmpi.b #0x20,%d0
    blo 2f
    cmpi.b #0x7e,%d0
    bls 3f
    cmpi.b #0x80,%d0
    blo 2f
    cmpi.b #0xfb,%d0
    bhi 2f
    cmpi.b #0xbb,%d0
    bls 3f
    cmpi.b #0xc0,%d0
    bhs 3f
2:  moveq #'?',%d0
3:  move.b %d0,(%a1)+
    rts
