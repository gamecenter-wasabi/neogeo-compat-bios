/* 基板の時計の IC（uPD4990A）の読み書き。MVS 版（boot.s）が .include で読み込む。
   RTC（$380051）への書き込み：ビット 0＝データ、1＝クロック（0→1 で 1 ビット送る）、2＝ストローブ（0→1 で命令を実行）。
   読み出しは $320001 のビット 7。時刻は 48 ビットで、秒・分・時・日（BCD）、曜日と月（4 ビットずつ、月は 1〜12 の 2 進数）、
   年（BCD）の順に、下の桁から出入りする。 */
    .equ RTC,0x380051
    .equ RTC_IN,0x320001
    .equ RTC_BUF,0x10fb18           /* 上の順に並べた 6 バイト。呼び出しの間だけ使う */
    .equ CAL,0x10fdd2               /* ゲームへ渡す日時（公開資料）：年・月・日・曜日（0＝日曜）・時・分・秒。どれも BCD */

/* 起動時とゲームから呼ばれる（公開資料の CALENDAR）。今の日付と時刻を CAL に入れる。レジスターは全部戻す。
   時計が無い・値がおかしい時は、決め打ちの日付（2026 年 1 月 1 日 木曜 0 時）を入れる。 */
calendar:
    movem.l %d0-%d3/%a0-%a1,-(%sp)
    moveq #3,%d0                    /* 命令 3：今の時刻を、出し入れ用のレジスターへ写す */
    bsr rtc_command
    moveq #1,%d0                    /* 命令 1：1 ビットずつ取り出す */
    bsr rtc_command
    lea RTC_BUF,%a0
    moveq #5,%d3
1:  moveq #7,%d2
2:  move.b RTC_IN,%d1
    lsl.b #1,%d1                    /* ビット 7 を X へ取り出し、D0 の上から入れる */
    roxr.b #1,%d0
    move.b #2,RTC
    nop
    move.b #0,RTC
    dbra %d2,2b
    move.b %d0,(%a0)+
    dbra %d3,1b
    moveq #0,%d0                    /* 命令 0：出し入れを終える */
    bsr rtc_command
    /* 範囲を確かめながら、ゲーム用の並びに直す */
    lea RTC_BUF,%a0
    lea CAL,%a1
    moveq #0x59,%d1
    move.b (%a0),%d0                /* 秒 */
    bsr rtc_check
    bcs 9f
    move.b %d0,6(%a1)
    move.b 1(%a0),%d0               /* 分 */
    bsr rtc_check
    bcs 9f
    move.b %d0,5(%a1)
    moveq #0x23,%d1
    move.b 2(%a0),%d0               /* 時 */
    bsr rtc_check
    bcs 9f
    move.b %d0,4(%a1)
    moveq #0x31,%d1
    move.b 3(%a0),%d0               /* 日 */
    beq 9f
    bsr rtc_check
    bcs 9f
    move.b %d0,2(%a1)
    move.w #0x99,%d1
    move.b 5(%a0),%d0               /* 年 */
    bsr rtc_check
    bcs 9f
    move.b %d0,(%a1)
    move.b 4(%a0),%d0               /* 上位＝月、下位＝曜日 */
    moveq #15,%d2
    and.b %d0,%d2
    cmpi.b #6,%d2
    bhi 9f
    move.b %d2,3(%a1)
    lsr.b #4,%d0
    beq 9f
    cmpi.b #12,%d0
    bhi 9f
    cmpi.b #9,%d0
    bls 3f
    addq.b #6,%d0                   /* 10〜12 を BCD に */
3:  move.b %d0,1(%a1)
    clr.b 7(%a1)
    bra 10f
9:  move.l #0x26010104,CAL
    clr.l CAL+4
10: movem.l (%sp)+,%d0-%d3/%a0-%a1
    rts
/* D0 が、正しい BCD で D1 以下なら C=0、そうでなければ C=1。D2 を壊す。 */
rtc_check:
    moveq #15,%d2
    and.b %d0,%d2
    cmpi.b #9,%d2
    bhi 1f
    cmp.b %d0,%d1                   /* D1＜D0 なら C=1 */
    rts
1:  ori #1,%ccr
    rts
/* 命令 D0（0〜7）を送って実行する。D0〜D2 を壊す。 */
rtc_command:
    moveq #3,%d2                    /* 命令は 4 ビット */
    bsr rtc_send
    move.b #4,RTC
    nop
    nop
    move.b #0,RTC
    rts
/* D0 の下の桁から、D2＋1 ビットを送る。D0〜D2 を壊す。 */
rtc_send:
    moveq #1,%d1
    and.b %d0,%d1
    move.b %d1,RTC
    addq.b #2,%d1
    nop
    move.b %d1,RTC
    lsr.b #1,%d0
    dbra %d2,rtc_send
    move.b #0,RTC
    rts
/* RTC_BUF の 6 バイトを時計へ書く。設定画面から呼ぶ。D0〜D3・A0 を壊す。 */
rtc_write:
    moveq #1,%d0                    /* 命令 1：1 ビットずつ入れる */
    bsr rtc_command
    lea RTC_BUF,%a0
    moveq #5,%d3
1:  move.b (%a0)+,%d0
    moveq #7,%d2
    bsr rtc_send
    dbra %d3,1b
    moveq #2,%d0                    /* 命令 2：入れた値を時刻にする。IC は、次の命令が来るまで時計を止める */
    bsr rtc_command
    moveq #0,%d0                    /* 命令 0：時計を動かし始める */
    bra rtc_command
