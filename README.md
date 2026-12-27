# ネオジオ CD・MVS・AES の互換 BIOS

[English](#english)

エミュレーターでネオジオ CD・MVS（業務用）・AES（家庭用のカートリッジ版）のゲームを動かすための、独自に実装した互換 BIOS（68000 と Z80 のアセンブリ）。
本物の BIOS を解析して動きを調べ、コードを新しく書きました。本物のコード・字・音・ロゴ・絵は写していません。NeopenBIOS・OpenNCD・Universe BIOS のコードも入れていません。
コード・絵・音・文書の作成には、生成 AI を使っています。
ゲームとの互換のために、呼び出し方・番地・表の値を本物に合わせてあるので、一部の値は本物と同じになります。どこが、なぜ同じかは `似ている処理.md` にあります。

## ダウンロード
| 機種 | ページ | ZIP |
|---|---|---|
| ネオジオ CD | [ネオジオ CD 版 v1.3](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/cd-v1.3) | `neocdz.zip` |
| MVS（業務用） | [MVS 版 v1.2](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/mvs-v1.2) | `neogeo.zip` |
| AES（家庭用） | [AES 版 v1.1](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/aes-v1.1) | `aes.zip` |

使う機種の物だけで動きます（`aes.zip` は MAME 用です。FBNeo など、下の表のコアで AES のゲームを動かす時は、`neogeo.zip` を使います）。同じページに並ぶ「Source code」は、自分で組み立てる人向けで、組み立て済みの BIOS は入っていません。

## 使い方（MAME）
確認したのは MAME 0.276 です（ネオジオ CD は、CDZ の `neocdz`）。0.289 でも、ネオジオ CD 1 本・MVS 10 本・AES 19 本が動く事を確認しました。

1. `roms` フォルダに `neocdz.zip`・`neogeo.zip`・`aes.zip`（または同じ名前のフォルダ）がすでにある時は、別の場所へ移しておく。
2. ダウンロードした ZIP を、展開せずに、そのまま MAME の `roms` フォルダに置く。MAME の `rompath` を変えている時は、その場所に置く。
3. 自分で用意したゲームを起動する。MVS と AES のゲームの ZIP は `roms` フォルダに置く。
   - ネオジオ CD：`mame neocdz -cdrom "ディスク.chd"`
   - MVS：`mame kof98`（`kof98` の所に、MAME でのゲームの名前を書く。`.zip` は付けない）。前にほかの BIOS を選んだ事がある時は、`-bios euro` を付ける
   - `minasan`・`bakatono`・`janshin` は、いつも `-bios euro` を付ける（MAME が、この 3 セットだけ別の BIOS を選ぶため）。`kizuna4p` の起動の仕方は `互換性.md` にある
   - AES：`mame aes kof98 -bios asia`（ゲームの名前と ROM は MVS と同じ）。`-bios japan` にすると、日本版として動く。保存に使うメモリーカードは、`-memc "カード.neo"` で差し込む（ファイルが無ければ、MAME が新しく作る）

## 使い方（RetroArch）
ZIP は展開せずに、コアごとに次の場所に置きます。`system` は RetroArch の BIOS のフォルダです。フォルダが無ければ作ります。

| コア | 機種 | 置く場所 | ゲームの形式 |
|---|---|---|---|
| NeoCD | ネオジオ CD | `system/neocd/neocdz.zip` | `.chd`・`.cue` |
| FBNeo | MVS・AES | `system/fbneo/patched/neogeo.zip` | MVS と同じ ZIP |
| FBNeo | ネオジオ CD | `system/fbneo/patched/neocdz.zip` | `.cue`（`.chd` は動かない）。ゲームを入れるフォルダの名前は `neocd` にする |
| FB Alpha・FB Alpha 2012 Neo Geo | MVS・AES | ゲームの ZIP と同じフォルダの `neogeo.zip` | MVS と同じ ZIP |
| FB Alpha 2012 | MVS | ゲームの ZIP と同じフォルダの `neogeo.zip` | MVS と同じ ZIP |
| MAME 2003-Plus | MVS・AES | ゲームの ZIP と同じフォルダの `neogeo.zip` | このコア用の ZIP |

- FBNeo は、ふつうの場所に置いた BIOS をチェックサムで調べるので、必ず `patched` フォルダに置く。コアの設定の「Allow patched romsets」は `enabled`（初めからこの値）にしておく。
- FBNeo で AES として動かす時は、コアの設定の「Neo-Geo mode」を `AES_EUR` か `AES_JAP` にする。それ以外の値では、どれを選んでも MVS として動く。
- AES として動かす時は、FB Alpha の「Force Neo Geo mode」、FB Alpha 2012 Neo Geo の「Neo Geo Mode」を `AES` にする。FB Alpha 2012 は MVS だけで使う（AES の設定が効かなかった）。
- MAME 2003-Plus は、「Specify Neo Geo BIOS」を `asia-aes` にすると AES として動く。ゲームの ZIP に本物の BIOS が入っていると、そちらが使われる。
- 新しく使い始めるなら、FBNeo がおすすめ。

## ZIP の中身
ZIP の中身は次のとおりです。どれも自作で、ほかに用意するのはゲームだけです。
| ファイル | 中身 | `neocdz.zip` | `neogeo.zip` | `aes.zip` |
|---|---|:-:|:-:|:-:|
| `neocd.bin` | ネオジオ CD の BIOS | ○ | | |
| `sp-s2.sp1`・`sm1.sm1` | MVS の BIOS（本体と、音の CPU） | | ○ | |
| `sp-s3.sp1`・`sp-u2.sp1`・`asia-s3.rom` | `sp-s2.sp1` と同じ中身。FBNeo や古いコアが探す名前 | | ○ | |
| `neo-epo.bin`・`neo-po.bin` | AES の BIOS（欧州・アジア版と、日本版） | | ○ | ○ |
| `000-lo.lo` | キャラクターを縦に縮小する時の表 | ○ | ○ | ○ |
| `sfix.sfix` | 本体側の文字の絵 | | ○ | |
| `sfix.sfx`・`mame.sm1`・`mamelo.lo` | `sfix.sfix`・`sm1.sm1`・`000-lo.lo` と同じ中身。MAME 2003-Plus が探す名前 | | ○ | |

MAME では、`neocd.bin`・`sp-s2.sp1`・`sm1.sm1`・`sfix.sfix`・`neo-epo.bin`・`neo-po.bin` に、チェックサムの警告が出ます。本物と中身が違うためで、そのまま動きます。ほかのファイルの警告や「NOT FOUND」は、ゲームの ROM の不足や違いです。

## 出来る事
**ネオジオ CD**
- ディスクからの読み込み、CD の音楽の再生、本体に内蔵のバックアップ RAM への保存と復帰。一度も使っていないバックアップ RAM は、確認の画面を出さずに初期化する（使っているデータは消さない）。
- 起動の画面（炎の尾を引いて飛ぶ CD）と音、読み込み中の画面（左右に走るロボット）は自作。ゲーム専用の読み込み中の画面がディスクにあれば、それを表示する。
- ディスクが無い時・読めない時は、画面に案内を出す。
- ゲーム中に A・B・C を押したままセレクトを押すと、タイトルへ戻る。スタートを押すと、CD プレーヤーの画面へ移る。
- エミュレーターでは市販の CD かどうかを見分けられないので、いつも市販の CD と判定する。
- CD プレーヤー：音楽 CD を入れるか、ゲーム中に A・B・C を押したままスタートを押すと出る。再生・停止・一時停止・前後の曲・早送り・早戻し・番号での選曲・登録した順の再生・繰り返しが使える。方向キーで指を動かし、A で押す。ゲームの CD では、START かスタートボタンで、ディスクを読み直してゲームを始める。
- セーブデータの管理画面：CD プレーヤーの MEMORY で開く。バックアップ RAM の初期化、一覧、1 件ずつの削除、使う人の名前の入力（英数字・ひらがな・カタカナ）が出来る。

**MVS**
- 起動、クレジット、フリープレイ、ソフトディップ、麻雀パネル、パドル、バックアップ RAM への保存と復帰。
- 無い物：起動の画面（すぐにゲームが始まる）、メモリーカード、時計、筐体の設定の画面、複数のカートリッジの切り替え。
- バックアップ RAM に残せるのは 8 作品分。9 作品目からは、最後の 1 作品分を入れ替えて使う。

**AES**
- 起動、メモリーカードへの保存と復帰。何も書かれていないカード（全部 0 か、全部 $FF）は、ゲームが BIOS にエラーの処理を頼んだ時に、確認の画面を出さずに初期化する。
- 起動の画面（炎の中へ降りてくるカートリッジ）は自作。音は、カートリッジに入っている起動画面用の曲を鳴らす。
- 無い物：日本版の BIOS が、起動画面の後に一部のゲームで約 5 秒間出す、英語の警告の画面。その分だけ早くゲームが始まる。メモリーカードの管理画面（本物は、A・B・C・D を押したまま起動すると出る）も無い。

## 注意
- エミュレーター用です。
- MAME 0.276 で、ネオジオ CD は 73 本、MVS は 278 セット、AES は 229 本の起動を確認しました（MVS の 1 セットを除き、自動の操作で確認）。NeoCD ではネオジオ CD の 73 本、FBNeo では MVS と AES の 267 本ずつも確認しました。確認したのは起動と序盤です。最後まで遊べる事を確認したのは、MVS と AES の `kof98` だけです。くわしくは `互換性.md` にあります。
- 大事な保存データは、先にコピーを取ってください。
- ゲームと本物の BIOS は入っていません。
- SNK の公式の製品ではありません。

## 作り方
Linux か WSL の Ubuntu で、Python 3 と、パッケージ `binutils-m68k-linux-gnu`・`z80asm` を使います。本物の BIOS とゲームは要りません。`build.sh` のあるフォルダで次を動かすと、`out` フォルダに出来ます。

```sh
sh build_cd.sh
sh build.sh
sh build_aes.sh
python3 tests/check_build.py out
```

最後の行は、出来た物が確認済みの版と同じかを調べます。MAME で使うのは、ネオジオ CD が `neocd.bin`・`000-lo.lo`、MVS が `sp-s2.sp1`・`sm1.sm1`・`000-lo.lo`・`sfix.sfix`、AES が `neo-epo.bin`・`neo-po.bin`・`000-lo.lo` です。

## テストの道具
手元のゲームをまとめて起動し、画面・操作・保存・CD の命令を記録して比べます。先に `tools/local_settings.py` の説明を見て、MAME とゲームの場所を設定してください。使い方は各ファイルの先頭にあります。
- ネオジオ CD：`tools/cd/all.py`
- MVS：`tools/regress_mvs.py`
- AES：`tools/regress_aes.py`
- NeoCD・FBNeo：`tools/regress_libretro.py`

## 参考にした資料
[NeoGeo Development Wiki](https://wiki.neogeodev.org/)

## ライセンス
このプロジェクトで作ったコード・絵・音・文書は、MIT ライセンスです（`LICENSE`）。本物の BIOS・ゲーム・各社の商標は、このライセンスの対象ではありません。

## 初版の後の変更
公開リリース（ネオジオ CD 版 v1.0、MVS 版 v1.0）を初版とし、それより後に変えた物だけをここに書きます。
- ネオジオ CD 版 v1.1：NeoCD と FBNeo で起動しない問題を直した（v1.0 は MAME でしか動かない）。ディスクを読み始める時と読み終わる時に、ゲームの割り込みの処理が途中で動く事がある問題も直した。
- MVS 版 v1.1：FBNeo・FB Alpha・FB Alpha 2012・FB Alpha 2012 Neo Geo・MAME 2003-Plus でも使えるように、ZIP にファイルを足した。FBNeo で再起動を繰り返す（kf2k3bla・kf2k3pl）、操作しないでいるとデモの前に再起動を繰り返す（kof2k4se）、前の場面の絵が残る（matrim・matrimbl）、スタートできない（zedblade）不具合を直した。
- AES 版 v1.0：追加した。
- ネオジオ CD 版 v1.2：しばらく遊ぶと「DISK I/O ERROR」やコピーの警告で止まる不具合（KOF '95・'97・'98、月華の剣士、餓狼伝説 3、RB2、ロボアーミーで確認）を直した。CD の音楽を一時停止して再開すると、曲の終わりを過ぎて次の曲まで鳴る事がある不具合と、戦国伝承のデモの順番も直した。A・B・C を押したままのスタートとセレクトを使えるようにした。
- ネオジオ CD 版 v1.3：CD プレーヤーと、セーブデータの管理画面を足した。ゲーム中の A・B・C を押したままのスタートは、ディスクの読み直しから、CD プレーヤーへの移動に変えた。
- MVS 版 v1.2：次の不具合を直した。2P のスタート・コイン 2・サービスコインが効かない。麻雀パネル（bakatono・janshin・minasan）とパドル（popbounc）が効かない。一部のゲームで、残機などの設定の初期値が全部 0 になる（lresort・samsho4k など 7 本）。コインを入れた時の音が鳴らない。フリープレイの設定が効かない。クレジットが 9 までしか増えない。ボタンを押し続けた時の自動連射が働かない。kf10thep の題名の絵が違う。
- AES 版 v1.1：一部のゲームで、設定の初期値が全部 0 になる不具合を直した。

## English
A compatible BIOS (68000 and Z80 assembly) for running Neo Geo CD, MVS (arcade) and AES (home cartridge) games in emulators.

The behavior of the original BIOS was analyzed and new code was written. No code, font, sound, logo or graphics data was copied from the original BIOS, and no code from NeopenBIOS, OpenNCD or Universe BIOS is included. For compatibility with games, the calling conventions, addresses and table values follow the original, so some values are identical. See `似ている処理.md` (in Japanese). Generative AI was used to create the code, graphics, sound and documents.

**How to use with MAME (tested with 0.276; 1 CD, 10 MVS and 19 AES games also tested with 0.289)**
1. Download the ZIP for your system: [Neo Geo CD v1.3](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/cd-v1.3), [MVS v1.2](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/mvs-v1.2) or [AES v1.1](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/aes-v1.1). ("Source code" does not contain the built BIOS.)
2. If your MAME `roms` folder already has `neocdz.zip`, `neogeo.zip` or `aes.zip` (or a folder with that name), move it somewhere else first. Then put the downloaded ZIP in `roms` without extracting it.
3. Neo Geo CD: run `mame neocdz -cdrom "disc.chd"`. (`neocdz` is the CDZ model.)
4. MVS: put your game ZIP files in `roms` and run, for example, `mame kof98`. If you have selected another BIOS before, add `-bios euro`. Always add it for `minasan`, `bakatono` and `janshin`. For `kizuna4p`, extract `sp-s2.sp1` from `neogeo.zip`, rename it to `japan-j3.bin`, put it in `roms/neogeo`, and run `mame kizuna4p -bios japan`.
5. AES: put your game ZIP files in `roms` (the same files as MVS) and run, for example, `mame aes kof98 -bios asia`. Use `-bios japan` for the Japanese version. To save, insert a memory card with `-memc "card.neo"` (MAME creates the file if it does not exist).

**How to use with RetroArch**

Put the ZIP, without extracting it, in the location listed for each core. `system` is RetroArch's BIOS folder. Create the folders if they do not exist.
- NeoCD core: `system/neocd/neocdz.zip`. Games: `.chd` or `.cue`.
- FBNeo core, MVS and AES: `system/fbneo/patched/neogeo.zip` (also for AES; `aes.zip` is for MAME). For AES, set the core option "Neo-Geo mode" to `AES_EUR` or `AES_JAP`. With any other value, games run as MVS.
- FBNeo core, Neo Geo CD: `system/fbneo/patched/neocdz.zip`. Games must be `.cue` (not `.chd`) in a folder named `neocd`.
- Keep the FBNeo option "Allow patched romsets" enabled (this is the default).
- FB Alpha, FB Alpha 2012, FB Alpha 2012 Neo Geo and MAME 2003-Plus cores: put `neogeo.zip` in the same folder as your game ZIP files. For AES, set "Force Neo Geo mode" (FB Alpha) or "Neo Geo Mode" (FB Alpha 2012 Neo Geo) to `AES`, or "Specify Neo Geo BIOS" to `asia-aes` (MAME 2003-Plus). Use FB Alpha 2012 for MVS only; its AES setting had no effect in our tests. MAME 2003-Plus needs game ZIP files made for that core; if they contain an original BIOS, that BIOS is used instead. FBNeo is recommended for new setups.

The ZIP files also contain our own versions of the other system ROMs (`000-lo.lo` in all of them, `sfix.sfix` in `neogeo.zip`), so you only need to provide the games. `neogeo.zip` also has copies of the same files under other names that FBNeo and older cores look for. MAME warns about wrong checksums for `neocd.bin` (Neo Geo CD) and for `sp-s2.sp1`, `sm1.sm1` and `sfix.sfix` (MVS), and for `neo-epo.bin` and `neo-po.bin` (AES), but the games still run. Warnings about other files mean that your game ROMs are missing or different.

**Notes**
- For emulators only.
- In MAME 0.276, startup was confirmed for 73 Neo Geo CD discs, 278 MVS sets and 229 AES games (all but one MVS set with scripted input). The 73 discs were also tested with NeoCD, and 267 games each for MVS and AES with FBNeo. Only startup and early gameplay were checked, so please back up your save data.
- Saving to the backup RAM works on the CD system and the MVS, and saving to a memory card works on the AES. On the CD system, backup RAM that has never been used is formatted without asking; existing data is not erased. During a game, holding A+B+C and pressing Select returns to the title, and holding A+B+C and pressing Start opens the CD player. Emulators cannot tell whether a disc is an original pressing, so this BIOS always treats it as one. On the AES, a memory card that contains only `$00` or only `$FF` bytes is formatted without asking when the game calls the BIOS card error routine. On the MVS, data for 8 games can be kept, and from the 9th game on, the last slot is replaced.
- CD player: it appears when you insert a music CD, or when you hold A+B+C and press Start during a game. Move the hand with the D-pad and press A. With a game disc, START (or the Start button) reloads the disc and starts the game. MEMORY opens the save data manager (format, list, delete, user name).
- Not included: startup logo screen, memory card, calendar, cabinet settings and multi-slot switching (MVS); the 5-second warning screen of the Japanese BIOS and the memory card utility opened by holding A+B+C+D at startup (AES).
- No games or original BIOS files are included.
- This is not an official SNK product.

**License**: The code, graphics, sound and documents created for this project are released under the MIT License (see `LICENSE`). The license does not cover the original BIOS, games or third-party trademarks.

To build it yourself, use the commands in the "作り方" section above. The other documents are in Japanese.
