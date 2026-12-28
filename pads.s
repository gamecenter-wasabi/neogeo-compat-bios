/* コントローラーを読む処理。CD 版（cd.s）と AES 版（aes.s）が .include で読み込む。使う側が STAT の番地を決めておく。 */
    .equ PAD_OUT,0x380001           /* コントローラー端子の出力。下位 3 ビットが 1P、次の 3 ビットが 2P */
/* 2 人分の入力と、開始・セレクトを読む。cd.s と aes.s の、垂直帰線ごとの処理から呼ばれる。D0・D1・A0 を壊す。
   読む前に、端子の出力を $1B（どちらの端子も 3＝ふつうの十字キーとボタン）にし、読み終わったら 0 へ戻す。本物も毎フレームこうしている。
   「幕末浪漫 月華の剣士」の 2 本は、端子につないだ機器を調べた後、出力を元に戻さない。その値が残っていると、
   出力で読む物が切り替わるエミュレーター（FBNeo など）では、十字キーとボタンが読めなくなる。 */
read_pads:
    move.b #0x1b,PAD_OUT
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
    move.b #0,PAD_OUT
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
    .include "capture_pad.s"
/* コントローラーの種別を、標準の 1 にする。 */
controller_setup:
    move.b #1,0x10fd94
    move.b #1,0x10fd9a
    rts
