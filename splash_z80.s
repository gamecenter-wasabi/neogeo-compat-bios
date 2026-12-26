; CD 版の起動画面の音を鳴らす、音の CPU（Z80）のプログラム。splash.s が Z80 の RAM の先頭へ置いて動かす。
; 動き始めたら、PCM の RAM にある左の音と右の音を、ADPCM-A の 2 つのチャンネルで同時に 1 回だけ鳴らして止まる。
; 68000 とは何もやり取りしない（ゲームに渡す時に、命令や割り込みが残らないようにするため）。
YM_A:   equ 4           ; YM2610 のレジスター番号を書く所（前半の組）
YM_B:   equ 6           ; YM2610 のレジスター番号を書く所（後半の組。ADPCM-A はこちら）。値は次の番地に書く
BLOCKS: equ 539         ; 片方の音の長さ（256 バイト単位）。splash.s が、音のデータの大きさと合うかを確かめる

        org 0
        di
        ld (oldsp),sp   ; Z80 のレジスターはリセットしても残る。ゲームのプログラムが、この起動画面の無い時と
        ld sp,stack     ; 同じ状態から始まるように、使うレジスターを退避し、止まる前に戻す
        push af
        push bc
        push hl
        ld hl,table
next:   ld a,(hl)       ; レジスター番号。0xff で終わり
        inc hl
        cp 0xff
        jr z,stop
        out (YM_B),a
        ld b,4          ; 音源が番号を受け取るのを待つ（17 クロック以上）
w1:     djnz w1
        ld a,(hl)
        inc hl
        out (YM_B+1),a
        ld b,16         ; 音源が値を受け取るのを待つ（83 クロック以上）
w2:     djnz w2
        jr next
stop:   xor a
        out (YM_A),a    ; 選んだままのレジスター番号も 0 に戻す
        pop hl
        pop bc
        pop af
        ld sp,(oldsp)
wait:   halt            ; 割り込みを止めてあるので、リセットされるまでここで止まる
        jr wait

table:  db 0x00,0xbf                    ; 6 チャンネル全部を止める
        db 0x01,0x3f                    ; 全体の音量：最大
        db 0x08,0x80+31,0x09,0x40+31    ; チャンネル 0 は左だけ、1 は右だけ。音量は最大
        db 0x10,0,0x18,0                ; 左の音の始まり
        db 0x20,(BLOCKS-1)&255,0x28,(BLOCKS-1)/256              ; 左の音の終わり
        db 0x11,BLOCKS&255,0x19,BLOCKS/256                      ; 右の音の始まり
        db 0x21,(BLOCKS*2-1)&255,0x29,(BLOCKS*2-1)/256          ; 右の音の終わり
        db 0x00,0x03                    ; 2 つを同時に鳴らし始める
        db 0xff
        ds 126-$,0                      ; 転送と片付けのため、128 バイトにそろえる。空いた所の終わりがスタック（6 バイト使う）
stack:
oldsp:  dw 0                            ; 元の SP
