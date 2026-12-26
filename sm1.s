; ネオジオ MVS の音の CPU（Z80）の BIOS。公開の開発資料にある、68000 との命令の手順だけを受け持つ。
;   命令 1：カートリッジの音源へ切り替える準備。RAM の中で待つ状態になってから 1 を返す。
;   命令 3：初めからやり直す。
; 音は出さない。RAM で待つので、ROM がどの瞬間に切り替わっても、命令を読み違えない。
SOUND:  equ 0           ; 読む＝68000 からの命令
NMI_ON: equ 8           ; 書く＝命令が届いた時の割り込みを許可する
REPLY:  equ 0x0c        ; 書く＝68000 への返事
WAIT:   equ 0xfff0      ; RAM（$F800〜$FFFF）の中の、待つ処理を置く場所

        org 0
        di
        ld sp,WAIT
        xor a
        out (REPLY),a
        out (NMI_ON),a
idle:   jr idle         ; 命令が届く（NMI が起きる）まで待つ

        ds 0x66-$,0
; 68000 が命令を書くたびに、ここへ来る。
        push af
        in a,(SOUND)
        cp 1
        jr z,prepare
        cp 3
        jr z,restart
        pop af
        retn
restart:
        jp 0
prepare:
        ld sp,WAIT
        ld hl,code
        ld de,WAIT
        ld bc,code_end-code
        ldir
        ld a,1
        jp WAIT
; RAM へ写して動かす部分。返事を出すのも RAM の中で行う。
code:   out (REPLY),a
        db 0x18,0xfe    ; その場で待ち続ける（自分自身へ飛ぶ）
code_end:

