/* ネオジオの表示命令 MESS_OUT。MVS 版（boot.s）・CD 版（cd.s）・AES 版（aes.s）が .include で読み込む。使う側が WD・VDATA などの番地を決めておく。 */
/* 公開仕様のMESS_OUT。割り込みとゲームから呼ばれる。$10FF00から$10FDBEの指す所までに並んだ表示命令を
   実行してVRAMへ書き、待ち行列を空にする。BUSY（$10FDC2）が立っている間は、ゲームが行列を書いている途中なので何もしない。
   汎用レジスターは全部戻す。
   行列の1項目は、命令の列の番地（4バイト）。0の時は、命令の列がその直後に続く。
   中で使うレジスター：
     A0＝行列の次の項目  A1＝次の命令  A2＝書き出すデータ  A5＝サブリストの戻り先の置き場所  A6＝VRAMのデータの番地
     D1＝命令の上位バイト  D3＝書き始めのVRAMの番地  D4＝データの形式  D5＝形式の2語目  D7＝0なら命令は行列の中 */
    .equ MESS_LEVELS,8              /* サブリストの深さの上限。公開資料では5段程度 */
mess_out:
    tst.b 0x10fdc2
    beq.s 1f
    rts
1:  movem.l %d0-%d7/%a0-%a6,-(%sp)
    lea -4*MESS_LEVELS(%sp),%sp
    move.b #1,0x10fdc2
    lea 0x10ff00,%a0
    lea VDATA,%a6
mess_item:
    cmpa.l 0x10fdbe,%a0
    bhs.w mess_finish
    movea.l %sp,%a5
    move.l (%a0)+,%d7
    movea.l %d7,%a1
    bne.s mess_command              /* MOVEAは条件を変えないので、直前のD7が0かを見ている */
    movea.l %a0,%a1
mess_command:
    move.w (%a1)+,%d1
    moveq #0,%d0
    move.b %d1,%d0                  /* 下位バイト＝命令の番号 */
    lsr.w #8,%d1                    /* 上位バイト＝命令ごとの値 */
    cmpi.w #13,%d0
    bhi.w mess_finish               /* 仕様に無い命令：行列が壊れているので、残りを捨てる */
    add.w %d0,%d0
    move.w mess_table(%pc,%d0.w),%d0
    jmp mess_table(%pc,%d0.w)
mess_table:
    .word mess_end-mess_table,mess_format-mess_table,mess_step-mess_table,mess_address-mess_table
    .word mess_data-mess_table,mess_move-mess_table,mess_resume-mess_table,mess_inline-mess_table
    .word mess_tall-mess_table,mess_kana-mess_table,mess_call-mess_table,mess_return-mess_table
    .word mess_repeat-mess_table,mess_count-mess_table
/* 命令0：命令の列の終わり。行列の中に書かれた列なら、その次から行列を読む。 */
mess_end:
    tst.l %d7
    bne.s mess_item
    movea.l %a1,%a0
    bra.s mess_item
/* 命令1：データの形式。上位バイトのビット1＝ワード、ビット0＝個数で終わる。2語目は終わりの印か個数。 */
mess_format:
    move.w %d1,%d4
    move.w (%a1)+,%d5
    bra.s mess_command
/* 命令2：1語書くたびにVRAMの番地へ足す値。 */
mess_step:
    ext.w %d1
    move.w %d1,VSTEP
    bra.s mess_command
/* 命令3：書き始めのVRAMの番地。文字面だけでなく、スプライトの領域も指定される。 */
mess_address:
    move.w (%a1)+,%d3
    move.w %d3,VADDR
    bra.s mess_command
/* 命令4：別の場所にあるデータを書く。 */
mess_data:
    movea.l (%a1)+,%a2
/* 命令6：前に書いたデータの続きを書く。 */
mess_resume:
    bsr.w mess_write
    bra.s mess_command
/* 命令5：書き始めの番地に値を足す（次の行へ進む時に使う）。 */
mess_move:
    add.w (%a1)+,%d3
    move.w %d3,VADDR
    bra.s mess_command
/* 命令7：命令のすぐ後ろにあるデータを書く。次の命令は、偶数の番地から続く。 */
mess_inline:
    movea.l %a1,%a2
    bsr.w mess_write
    bra.w mess_align
/* 命令12：次の1語を、上位バイトの回数だけ書く。 */
mess_repeat:
    move.w (%a1)+,%d2
1:  move.w %d2,(%a6)
    subq.b #1,%d1
    bne.s 1b
    bra.s mess_command
/* 命令13：命令12と同じだが、1回ごとに下位バイトを1増やす。上位バイトへは繰り上がらない。 */
mess_count:
    move.w (%a1)+,%d2
1:  move.w %d2,(%a6)
    addq.b #1,%d2
    subq.b #1,%d1
    bne.s 1b
    bra.w mess_command
/* 命令10：サブリストを呼ぶ。深すぎる時は、行列が壊れていると見て残りを捨てる。 */
mess_call:
    movea.l (%a1)+,%a4              /* A2は、命令6で続きを書くために残す */
    lea 4*MESS_LEVELS(%sp),%a3
    cmpa.l %a3,%a5
    bhs.w mess_finish
    move.l %a1,(%a5)+
    movea.l %a4,%a1
    bra.w mess_command
/* 命令11：サブリストから戻る。 */
mess_return:
    cmpa.l %sp,%a5
    bls.w mess_finish               /* 呼ばれていないのに戻ろうとした */
    movea.l -(%a5),%a1
    bra.w mess_command
/* 命令8：縦16ドットの文字列を横に書く。上段の次の行に、番号が$100大きい下段を書く。$FFで終わる。 */
mess_tall:
    moveq #0,%d6
    bra.s mess_two_rows
/* 命令9：命令8の日本語版。$00〜$1Fと$60〜$7Fは、ページ0にあるかな。 */
mess_kana:
    moveq #1,%d6
mess_two_rows:
    move.w #0x20,VSTEP
    lsl.w #8,%d1
    move.w %d1,%d2                  /* D2の上位＝パレットと文字のページ */
    bsr.s mess_row
    addq.w #1,%d3
    move.w %d3,VADDR
    addi.w #0x100,%d1               /* 下段のページ */
    move.w %d1,%d2
    bset #8,%d6                     /* 下段の印 */
    bsr.s mess_row
mess_align:
    move.l %a2,%d0                  /* 奇数で終わった時は、詰め物の1バイトを飛ばす */
    addq.l #1,%d0
    bclr #0,%d0
    movea.l %d0,%a1
    bra.w mess_command
/* 縦16ドットの文字の1段を書く。A1＝文字列、D2の上位＝固定の値、D6のビット0＝日本語、ビット8＝下段。A2に文字列の次の番地を返す。 */
mess_row:
    movea.l %a1,%a2
1:  move.b (%a2)+,%d2
    cmpi.b #0xff,%d2
    beq.s 4f
    btst #0,%d6
    beq.s 3f
    move.b %d2,%d0
    bmi.s 3f                        /* $80以上は普通の文字と同じ */
    cmpi.b #0x20,%d0
    blo.s 2f
    subi.b #0x40,%d0                /* $60〜$7Fを$20〜$3Fにそろえる */
    cmpi.b #0x20,%d0
    blo.s 3f                        /* $20〜$5Fは普通の文字と同じ */
    cmpi.b #0x40,%d0
    bhs.s 3f
2:  addi.b #0x80,%d0                /* かなの上段は$080〜$0BF、下段はその$40後ろ */
    btst #8,%d6
    beq.s 5f
    addi.b #0x40,%d0
5:  move.w %d2,-(%sp)
    andi.w #0xf000,%d2              /* パレットだけを残し、ページ0にする */
    move.b %d0,%d2
    move.w %d2,(%a6)
    move.w (%sp)+,%d2
    bra.s 1b
3:  move.w %d2,(%a6)
    bra.s 1b
4:  rts
/* A2のデータを、命令1の形式でVRAMへ書く。終わったらA2は次のデータを指す（命令6で続きを書ける）。 */
mess_write:
    move.w %d5,%d2
    move.w %d5,%d6
    btst #1,%d4
    bne.s 3f
    btst #0,%d4
    bne.s 2f
1:  move.b (%a2)+,%d2               /* バイト、終わりの印まで。上位バイトは固定 */
    cmp.b %d2,%d6
    beq.s 6f
    move.w %d2,(%a6)
    bra.s 1b
2:  move.b (%a2)+,%d2               /* バイト、個数の分だけ */
    move.w %d2,(%a6)
    subq.b #1,%d6
    bne.s 2b
    rts
3:  btst #0,%d4
    bne.s 5f
4:  move.w (%a2)+,%d2               /* ワード、終わりの印まで */
    cmp.w %d2,%d6
    beq.s 6f
    move.w %d2,(%a6)
    bra.s 4b
5:  move.w (%a2)+,(%a6)             /* ワード、個数の分だけ */
    subq.w #1,%d6
    bne.s 5b
6:  rts
/* 行列を空にして、呼び出し元へ戻る。 */
mess_finish:
    move.l #0x10ff00,0x10fdbe
    clr.b 0x10fdc2
    lea 4*MESS_LEVELS(%sp),%sp
    movem.l (%sp)+,%d0-%d7/%a0-%a6
    rts
