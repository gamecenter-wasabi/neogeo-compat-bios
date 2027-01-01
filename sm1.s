; ネオジオ MVS の音の CPU（Z80）の BIOS。公開の開発資料にある、68000 との命令の手順だけを受け持つ。
;   命令 1：カートリッジの音源へ切り替える準備。RAM の中で待つ状態になってから 1 を返す。
;   命令 3：初めからやり直す。
;   命令 $10〜$13：設定画面のハードウェアテスト（hwtest.s）用。$10＝鳴っている音を全部止める、$11・$12・$13＝左・右・中央から 440Hz の音を出す。
;   命令 $14：コインの音を 1 回鳴らす（遊び方の説明の画面 howto.s 用。ほかの時は、ゲームが自分の音を鳴らす）。
;   $10〜$14 は、終わったら $A5 を返す（カートリッジ側のプログラムではなく、この BIOS が動いている事を、設定画面が見分けるため）。
; ゲームの起動の時は音を出さない。命令 1 の返事を出した後は RAM で待つので、ROM がどの瞬間に切り替わっても、命令を読み違えない。
SOUND:  equ 0           ; 読む＝68000 からの命令
NMI_ON: equ 8           ; 書く＝命令が届いた時の割り込みを許可する
REPLY:  equ 0x0c        ; 書く＝68000 への返事
YM_A:   equ 4           ; YM2610 のレジスター番号を書く所（前半の組）。値は次の番地に書く
YM_B:   equ 6           ; 後半の組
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
        cp 0x10
        jr c,done       ; ほかの番号は無視する
        cp 0x15
        jr nc,done
        push bc
        push de
        push hl
        cp 0x14
        jr z,coin
        and 3
        ld e,a          ; E＝0 なら止めるだけ、1＝左、2＝右、3＝中央
        ld c,YM_B
        ld hl,fade
        call send
        ld hl,quietb
        call send
        ld c,YM_A
        ld hl,fade
        call send
        ld hl,quieta
        call send
        ld a,e
        or a
        jr z,silent
        ld hl,tone
        call send
        ld hl,pan-1     ; 左右の値。1 から数える
        ld d,0
        add hl,de
        ld a,0xb5       ; 左右のどちらへ出すか
        ld b,(hl)
        call ym
        ld a,0x28       ; チャンネル 1 の 4 つの音源を全部鳴らし始める
        ld b,0xf1
        call ym
        jr silent
coin:   ld c,YM_A
        ld hl,chime
        call send
silent: ld a,0xa5
        out (REPLY),a
        pop hl
        pop de
        pop bc
done:   pop af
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
; HL の表（レジスター番号と値の組。0xff で終わり）を、音源の C の組（YM_A か YM_B）へ順に書く。A・B・HL を壊す。
send:   ld a,(hl)
        inc hl
        cp 0xff
        ret z
        ld b,(hl)
        inc hl
        call ym
        jr send
; 音源の C の組の、レジスター A に値 B を書く。レジスターは変えない。
ym:     out (c),a
        call gap
        inc c
        out (c),b
        dec c
; 音源が受け取るのを待つ（値を書いた後は 83 クロック以上。ここは 98 クロック）。レジスターは変えない。
gap:    push bc
        ld b,5
gap1:   djnz gap1
        pop bc
        ret

pan:    db 0x80,0x40,0xc0               ; 左・右・両方
; ゲームが鳴らしていた音を止める表。どの値も、音源の電源を入れた時の値か、ゲームが音を鳴らすたびに書く所なので、この後のゲームの音に影響しない。
; fade は両方の組へ書く：FM の音がすぐ消えるように、余韻をいちばん短くし、音量の変え方の特別な形（SSG-EG）をやめる
fade:   db 0x81,0x0f,0x85,0x0f,0x89,0x0f,0x8d,0x0f,0x82,0x0f,0x86,0x0f,0x8a,0x0f,0x8e,0x0f
        db 0x91,0,0x95,0,0x99,0,0x9d,0,0x92,0,0x96,0,0x9a,0,0x9e,0
        db 0xff
quietb: db 0x00,0xbf                    ; 後半の組：ADPCM-A（効果音）の 6 チャンネルを止める
        db 0xff
quieta: db 0x27,0x30                    ; 前半の組：タイマーと、タイマーで FM を鳴らし直す働きを止める
        db 0x28,0x01,0x28,0x02,0x28,0x05,0x28,0x06      ; FM の 4 チャンネルを止める
        db 0xb5,0xc0                    ; テストで変えた左右を、両方に戻す
        db 0x08,0,0x09,0,0x0a,0         ; SSG の 3 チャンネルの音量を 0 に
        db 0x10,0x01,0x10,0x00          ; ADPCM-B を止める
        db 0xff
; FM のチャンネル 1。4 つの音源を並列に出す形（$B1＝7）にして、4 番目だけを鳴らすので、倍音の無い音（正弦波）になる
tone:   db 0x31,1,0x35,1,0x39,1,0x3d,1                  ; 周波数の倍率
        db 0x41,0x7f,0x45,0x7f,0x49,0x7f,0x4d,0x0c      ; 音量（0 が最大、$7F が無音）
        db 0x51,0x1f,0x55,0x1f,0x59,0x1f,0x5d,0x1f      ; 立ち上がりは最速
        db 0x61,0,0x65,0,0x69,0,0x6d,0                  ; 鳴っている間は小さくならない
        db 0x71,0,0x75,0,0x79,0,0x7d,0
        db 0x81,0x0f,0x85,0x0f,0x89,0x0f,0x8d,0x0f      ; 止めたらすぐ消える
        db 0xb1,7
        db 0xa5,0x24,0xa1,0x0e          ; 440Hz：1038（$40E）、4 オクターブ目。144×440×2^20÷8,000,000÷2^3 の計算
        db 0xff

; コインの音（自作）。FM のチャンネル 1 で、1,568Hz の音に 4 倍の高さの小さい音を重ねて鳴らす。鳴らし始めてから自然に小さくなって消えるので、止める命令は要らない。
chime:  db 0x28,0x01                                    ; 前の音を止めてからでないと、次の音が鳴り始めない
        db 0x91,0,0x95,0,0x99,0,0x9d,0                  ; ゲームが使った、音量の変え方の特別な形（SSG-EG）が残っていたらやめる
        db 0x31,1,0x35,1,0x39,4,0x3d,1                  ; 周波数の倍率
        db 0x41,0x7f,0x45,0x7f,0x49,0x14,0x4d,0x02      ; 音量（0 が最大、$7F が無音）
        db 0x51,0x1f,0x55,0x1f,0x59,0x1f,0x5d,0x1f      ; 立ち上がりは最速
        db 0x61,0,0x65,0,0x69,0x0d,0x6d,0x0b            ; 小さくなる速さ。約 0.9 秒で聞こえなくなる
        db 0x71,0,0x75,0,0x79,0x0d,0x7d,0x0b
        db 0x81,0xff,0x85,0xff,0x89,0xff,0x8d,0xff      ; 無音になるまで小さくなり続ける
        db 0xb1,7,0xb5,0xc0                             ; 4 つの音源を並列に出す。左右の両方から出す
        db 0xa5,0x33,0xa1,0x9d                          ; 1,568Hz：925（$39D）、6 オクターブ目。計算は tone と同じ
        db 0x28,0xf1
        db 0xff

; RAM へ写して動かす部分。返事を出すのも RAM の中で行う。
code:   out (REPLY),a
        db 0x18,0xfe    ; その場で待ち続ける（自分自身へ飛ぶ）
code_end:

