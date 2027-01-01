# ネオジオ CD・MVS・AES の互換 BIOS

[English](#english)

エミュレーターでネオジオ CD・MVS（業務用）・AES（家庭用のカートリッジ版）のゲームを動かすための、独自に実装した互換 BIOS（68000 と Z80 のアセンブリ）。
本物の BIOS を解析して動きを調べ、コードを新しく書きました。本物のコード・字・音・ロゴ・絵は写していません。NeopenBIOS・OpenNCD・Universe BIOS のコードも入れていません。
コード・絵・音・文書の作成には、生成 AI を使っています。
ゲームと本物の BIOS は入っていません。入手先の案内もしていません。ゲームは、自分で持っている物を使ってください。
ゲームとの互換のために、呼び出し方・番地・表の値を本物に合わせてあるので、一部の値は本物と同じになります。どこが、なぜ同じかは `似ている処理.md` にあります。

## ダウンロード
| 機種 | ページ | ZIP |
|---|---|---|
| ネオジオ CD | [ネオジオ CD 版 v1.6](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/cd-v1.6) | `neocdz.zip` |
| MVS（業務用） | [MVS 版 v1.5](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/mvs-v1.5) | `neogeo.zip` |
| AES（家庭用） | [AES 版 v1.4](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/aes-v1.4) | `aes.zip` |

使う機種の物だけで動きます（`aes.zip` は MAME と、RetroArch の Geolith 用です。FBNeo など、ほかのコアで AES のゲームを動かす時は、`neogeo.zip` を使います）。同じページに並ぶ「Source code」は、自分で組み立てる人向けで、組み立て済みの BIOS は入っていません。

## 使い方（MAME）
確認したのは MAME 0.289 と 0.276 です（ネオジオ CD は、CDZ の `neocdz`）。

1. `roms` フォルダに、ダウンロードした ZIP と同じ名前の ZIP（またはフォルダ）がすでにある時は、別の場所へ移しておく。使わない機種の ZIP は、そのままでよい。
2. ダウンロードした ZIP を、展開せずに、そのまま MAME の `roms` フォルダに置く。MAME の `rompath` を変えている時は、その場所に置く。
3. 自分で用意したゲームを起動する。MVS と AES のゲームの ZIP は `roms` フォルダに置く。
   - ネオジオ CD：`mame neocdz -cdrom "ディスク.chd"`
   - MVS：`mame kof98`（`kof98` の所に、MAME でのゲームの名前を書く。`.zip` は付けない）。前にほかの BIOS を選んだ事がある時は、`-bios euro` を付ける。`-bios japan` にすると、日本版として動く（v1.5 から）
   - `minasan`・`bakatono`・`janshin` は、`-bios` を付けなければ日本版で動く（MAME が、この 3 セットだけ日本版を選ぶため）。`kizuna4p` は `-bios` を付けずに起動する
   - AES：`mame aes kof98 -bios asia`（ゲームの名前と ROM は MVS と同じ）。`-bios japan` にすると、日本版として動く
   - メモリーカード（MVS・AES）：`-memc "カード.neo"` を付けると差し込まれる（ファイルが無ければ、MAME が新しく作る）。`irrmaze`・`kizuna4p`・`popbounc` は、カードを差すと起動しない（本物の BIOS でも同じ）

## 使い方（RetroArch）
ZIP は展開せずに、コアごとに次の場所に置きます。同じ名前の ZIP がすでにある時は、先に別の場所へ移しておきます。`system` は RetroArch の BIOS のフォルダです。フォルダが無ければ作ります。

| コア | 機種 | 置く場所 | ゲームの形式 |
|---|---|---|---|
| NeoCD | ネオジオ CD | `system/neocd/neocdz.zip` | `.chd`・`.cue` |
| FBNeo | MVS・AES | `system/fbneo/patched/neogeo.zip` | MVS と同じ ZIP |
| FBNeo | ネオジオ CD | `system/fbneo/patched/neocdz.zip` | `.chd`・`.cue`。ゲームを入れるフォルダの名前は `neocd` にする |
| Geolith | ネオジオ CD | `system/neocdz.zip` | `.chd`。v1.4 以降を使う（v1.3 までは、読み込み中の画面が崩れる） |
| Geolith | MVS・AES | MVS は `system/neogeo.zip`、AES は `system/aes.zip` | `.neo` |
| FB Alpha・FB Alpha 2012 Neo Geo | MVS・AES | ゲームの ZIP と同じフォルダの `neogeo.zip` | MVS と同じ ZIP |
| FB Alpha 2012 | MVS | ゲームの ZIP と同じフォルダの `neogeo.zip` | MVS と同じ ZIP |
| MAME 2003-Plus | MVS・AES | ゲームの ZIP と同じフォルダの `neogeo.zip` | このコア用の ZIP |

- FBNeo は、ふつうの場所に置いた BIOS をチェックサムで調べるので、必ず `patched` フォルダに置く。コアの設定の「Allow patched romsets」は `enabled`（初めからこの値）にしておく。
- FBNeo で AES として動かす時は、コアの設定の「Neo-Geo mode」を `AES_EUR`（AES Europe/Asia）か `AES_JAP`（AES Japan）にする。それ以外の値では、どれを選んでも MVS として動く。
- FBNeo で MVS の日本版として動かす時は、「Neo-Geo mode」を `DIPSWITCH`（Use bios set in BIOS dipswitch）にして、ゲームごとの設定の「BIOS」を「MVS Japan ver. 6 (? slot)」にする。「Neo-Geo mode」の `MVS_JAP` では、日本版にならない。
- Geolith のカートリッジのゲームは、初めの設定では AES として動くので、`aes.zip` が要る（`neogeo.zip` だけでは起動しない）。MVS として動かす時は、コアの設定の「System Type」を「Neo Geo MVS (Arcade)」（設定ファイルでは `mvs`）にして、ゲームを開き直す。MVS では、地域を日本にすると日本版、それ以外では米国版として動く。
- AES として動かす時は、FB Alpha の「Force Neo Geo mode」、FB Alpha 2012 Neo Geo の「Neo Geo Mode」を `AES` にする。FB Alpha 2012 は MVS だけで使う（AES の設定が効かなかった）。
- MAME 2003-Plus は、「Specify Neo Geo BIOS」を `asia-aes` にすると AES として動く。ゲームの ZIP に本物の BIOS が入っていると、そちらが使われる。
- FBNeo でメモリーカードを使う時は、コアの設定の「Memory card mode」を `per-game`（ゲームごとに 1 枚）か `shared`（全部のゲームで 1 枚）にする。初めの値は `disabled` で、カードは差さっていない。
- 新しく使い始めるなら、FBNeo がおすすめ。

## ZIP の中身
ZIP の中身は次のとおりです。どれも自作で、ほかに用意するのはゲームだけです。
| ファイル | 中身 | `neocdz.zip` | `neogeo.zip` | `aes.zip` |
|---|---|:-:|:-:|:-:|
| `neocd.bin` | ネオジオ CD の BIOS | ○ | | |
| `sp-s2.sp1`・`sm1.sm1` | MVS の BIOS（本体と、音の CPU） | | ○ | |
| `vs-bios.rom`・`japan-j3.bin` | MVS の BIOS の日本版（2 つとも同じ中身。`sp-s2.sp1` とは、地域を表す 1 バイトだけが違う） | | ○ | |
| `sp-s3.sp1`・`sp-u2.sp1`・`asia-s3.rom`・`sp-45.sp1` | `sp-s2.sp1` と同じ中身。FBNeo・Geolith や古いコアが探す名前（`sp-45.sp1` だけは、同じ中身を 4 回並べた 512 KB） | | ○ | |
| `neo-epo.bin`・`neo-po.bin` | AES の BIOS（欧州・アジア版と、日本版） | | ○ | ○ |
| `000-lo.lo` | キャラクターを縦に縮小する時の表 | ○ | ○ | ○ |
| `sfix.sfix` | 本体側の文字の絵 | | ○ | |
| `sfix.sfx`・`mame.sm1`・`mamelo.lo` | `sfix.sfix`・`sm1.sm1`・`000-lo.lo` と同じ中身。MAME 2003-Plus が探す名前 | | ○ | |

MAME では、`neocd.bin`・`sp-s2.sp1`・`vs-bios.rom`・`sm1.sm1`・`sfix.sfix`・`neo-epo.bin`・`neo-po.bin` に、チェックサムの警告が出ます（`kizuna4p` では `sp-45.sp1`・`japan-j3.bin` にも出ます）。本物と中身が違うためで、そのまま動きます。ほかのファイルの警告や「NOT FOUND」が出る時は、ゲームの ROM の不足や違いか、BIOS の置き場所を確かめてください。

## 出来る事
**ネオジオ CD**
- ディスクからの読み込み、CD の音楽の再生、本体に内蔵のバックアップ RAM への保存と復帰。一度も使っていないバックアップ RAM は、起動した時に、確認の画面を出さずに初期化する（使っているデータは消さない）。
- ゲーム中に保存や読み込みが失敗すると、画面に案内を出す。容量が足りない時は、消すデータを一覧から選べる。初期化されていない時や、管理用の部分が壊れている時は、保存の時に、初期化するかを聞く（初期化すると、残っていたデータは消える）。ディスクの読み込みの途中では、案内を出さずに失敗を返す（この場面で案内を呼ぶゲームは見つかっていない）。
- 起動の画面（炎の尾を引いて飛ぶ CD）と音、読み込み中の画面（左右に走るロボット）は自作。ゲーム専用の読み込み中の画面がディスクにあれば、それを表示する。
- ディスクが無い時・読めない時は、画面に案内を出す。
- ゲーム中に A・B・C を押したままセレクトを押すと、タイトルへ戻る。A・B・C を押したままスタートを押すと、CD プレーヤーの画面へ移る。
- エミュレーターでは市販の CD かどうかを見分けられないので、いつも市販の CD と判定する。
- CD プレーヤー：音楽 CD を入れるか、ゲーム中に A・B・C を押したままスタートを押すと出る。再生・停止・一時停止・前後の曲・早送り・早戻し・番号での選曲・登録した順の再生・繰り返しが使える。方向キーで指を動かし、A で押す。ゲームの CD では、START かスタートボタンで、ディスクを読み直してゲームを始める。
- セーブデータの管理画面：CD プレーヤーの MEMORY で開く。バックアップ RAM の初期化、一覧、1 件ずつの削除、使う人の名前の入力（英数字・ひらがな・カタカナ）が出来る。

**MVS**
- 起動、クレジット、フリープレイ、ソフトディップ、麻雀パネル、パドル、バックアップ RAM とメモリーカードへの保存と復帰。時計は、パソコンの日時をゲームに渡す。
- 遊び方の説明の画面：対応しているゲーム（`nam1975`・`bstars`・`mahretsu` など）で、スタートの後に出る。レバーとボタンの絵が、説明に合わせて光る。A〜D のどれかを押すと飛ばせる。
- 設定画面：ゲーム中にテストボタンを押すと出る。遊んでいるゲームは、そこで終わる。
  - 出し方：MAME は「Service Mode」のキー（初めの設定では F2）。FBNeo は、スタートを約 2 秒押し続ける（コアの設定の「Diagnostic Input」が `Hold Start` の時。初めからこの値）。MAME では、ディップスイッチの「Setting Mode」を On にして起動しても出る。
  - 出来る事：画面・色・入力・音・メモリーカードのテスト、バックアップ RAM の消去、コインの枚数などの筐体の設定、ゲームごとの設定、コインとプレイの集計、時計合わせ、4 桁の番号の登録。
  - 操作：上下で選び、A で決める。C で前の画面へ戻る。ハードウェアテストは、スタートで次の画面へ進む（入力のテストだけは長押し）。EXIT で、ゲームを初めから起動する。
  - ハードウェアテストの最後の方の「BACKUP MEMORY」の画面で、A・B・C を同時に約 1 秒押すと、設定・集計・全部のゲームのバックアップ RAM の保存データが消える。
  - FBNeo の初めの設定では、音のテストは「NO SOUND ROM ON THIS BOARD」と出て使えない。コアの設定の「BIOS」を「MVS Asia/Europe ver. 5 (1 slot)」にすると使える。
- ゲーム中にカードへの保存や読み込みが失敗すると、画面に案内を出す。容量が足りない時は、消すデータを一覧から選べる。画面は約 15 秒で自動的に終わる。
- 未使用のカードと、管理用の部分が壊れたカードは、保存の時に、確認の画面を出さずに初期化する（本物の MVS と同じ。壊れたカードに残っていたデータは消える）。
- 無い物：起動の画面（すぐにゲームが始まる）、複数のカートリッジの切り替え、クレジットの数を看板の LED に出す機能、集計を専用のカードへ書き出す機能（4 桁の番号は、登録だけが出来る）。
- 地域は「米国」と「日本」。何も選ばなければ米国版で、ゲームは米国版の題名と英語の文章になる（例：『餓狼伝説 2』は「FATAL FURY 2」）。欧州・アジアの BIOS を選んでも、米国版として動く。日本版の選び方は「使い方」にある。
- 日本版では、本物の日本版と同じく、クレジットを 1P と 2P で共通に使う。ディップスイッチ 2 を入れた時の数え方は、ゲームによって変わる。設定画面の言葉は、日本版でも英語。
- 日本版に無い物：本物の日本版が、一部のゲームで起動の後に出す英語の警告の画面。
- バックアップ RAM に残せるのは 8 作品分。9 作品目からは、最後の 1 作品分を入れ替えて使う。

**AES**
- 起動、メモリーカードへの保存と復帰。
- 起動の画面（炎の中へ降りてくるカートリッジ）は自作。音は、カートリッジに入っている起動画面用の曲を鳴らす。
- メモリーカードの管理画面：1P の A・B・C・D を押したまま起動すると出る。初期化、データの一覧、1 件かカード全体のコピー、削除、使う人の名前の入力が出来る。表示は英語。
  - カード全体のコピーは、コピー先のカードの中身を全部置き換える。コピーは、途中でカードを差し替えて行う（MAME では Tab キーのメニューの「File Manager」で差し替える）。FBNeo ではカードを差し替えられないので、コピーは使えない。
- ゲーム中にカードへの保存や読み込みが失敗すると、画面に案内を出す。未使用や壊れたカードに保存する時は、初期化するかを聞く。容量が足りない時は、消すデータを一覧から選べる。
- 無い物：日本版の BIOS が、起動画面の後に一部のゲームで約 5 秒間出す、英語の警告の画面。その分だけ早くゲームが始まる。

## 注意
- エミュレーター用です。
- MAME 0.289 で、ネオジオ CD 73 本・MVS 278 セット（米国版と日本版）・AES 271 本（欧州・アジア版と日本版）を自動の操作で動かし、この BIOS だけで動かないゲームはありませんでした（AES の 20 本は、本物の BIOS でも動きません）。
- MAME 0.276 で、ネオジオ CD は 73 本、AES は 229 本の起動を確認しました。MVS は 281 セットを調べ、266 セットが、コインとスタートの後の自動の操作で次の画面へ進みました。NeoCD・FBNeo・Geolith ではネオジオ CD の 73 本、FBNeo では MVS と AES の 267 本ずつも動かしました（`kf2k3bla`・`kf2k3pl` の 2 本は、AES の設定では、本物の BIOS でも画面が黒いまま）。確認したのは起動と序盤です。最後まで遊べる事を確認したのは、MVS と AES の `kof98` だけです。くわしくは `互換性.md` にあります。
- 大事な保存データは、先にコピーを取ってください。消したデータや、初期化したカードとバックアップ RAM は、元に戻せません。
- 保存データのコピーは、エミュレーターを終了してから、次の物を別の場所へ写します。
  - MAME：`nvram` フォルダと、`-memc` に書いたカードのファイル。
  - RetroArch：セーブのフォルダ（ふつうは `saves`）を丸ごと。FBNeo のデータは、その中の `fbneo` フォルダにある（メモリーカードは `.memcard`、バックアップ RAM は `.fs`）。
- 前のバージョンで作ったステートセーブ（エミュレーターの途中保存）は、BIOS を入れ替えたら使わないでください。バージョンによって BIOS の中の番地が変わるので、読み込むと正しく動かないおそれがあります。ゲームの中でのセーブは、そのまま使えます。
- 壊れているかもしれない保存データは、コピーで試してください。別のデータが一緒に消えるおそれがあります。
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
- NeoCD・FBNeo・Geolith：`tools/regress_libretro.py`。`vary` を付けると、ボタン操作を毎回変えて長く動かし、途中で画面が止まるゲームを探します。CD のゲームは、起動し直しを繰り返していないかも調べます。Geolith のカートリッジは、先に `tools/make_neo.py` で `.neo` に変えます。

BIOS の機能を 1 つずつ調べるテストもあります。自作の小さなプログラムを MAME で動かすので、ゲームは要りません（MAME の場所の設定と、組み立ての道具、先に作った BIOS は要ります）。
- `python tests/run_tests.py`：MVS（米国版と日本版）・AES・CD を合わせて 545 項目。1 分ほどで終わります。
- `python tests/mutate.py`：BIOS をわざと 1 か所だけ壊した版を約 360 種類作り、上のテストが気付くかを調べます。BIOS かテストを変えた時に使います。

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
- MVS 版 v1.3：設定画面、メモリーカード、時計を足した。ゲーム中にカードの保存や読み込みが失敗した時の案内と、消すデータを選ぶ画面も足した。
- AES 版 v1.2：メモリーカードの管理画面と、ゲーム中にカードの保存や読み込みが失敗した時の画面を足した。未使用のカードへの最初の保存が残らない事がある不具合（`gpilots`・`maglord` で確認）を直した。未使用のカードは、確認の画面を出してから初期化するように変えた。
- ネオジオ CD 版 v1.4：一部のエミュレーターで、A・B・C を押したままスタートを押した後などに、読み込み中の画面の絵が崩れる不具合を直した。FBNeo で、月華の剣士の 2 本のボタンが効かず、キャラクターを選ぶ画面から進めない不具合も直した。
- ネオジオ CD 版 v1.5・MVS 版 v1.4・AES 版 v1.3：天外魔境 真伝が、対戦の途中で動かなくなる事がある不具合を直した。ゲームが使う BIOS の乱数の表を替えたので、対戦相手の選ばれ方などが前の版と変わるゲームがある。餓狼伝説が、始まる時に作業用メモリーの一部を書き換える問題も直した。
- ネオジオ CD 版 v1.5：MAME で、1 回だけ再生する曲が約 6 秒長く鳴る事がある不具合を直した。
- MVS 版 v1.4・AES 版 v1.3：BIOS の空きの場所を本物と同じにした（ワールドヒーローズなど、空きの場所まで読むゲームのため）。
- MVS 版 v1.4：Geolith で地域を日本・アジアにすると、どのゲームも起動しない問題を直した。MAME の `kizuna4p` も、ZIP を置くだけで起動するようにした。
- ネオジオ CD 版 v1.6：ギャラクシーファイトで、対戦中の曲が途中で止まる事がある不具合を直した。NeoCD で、Fighter's History Dynamite（海外名 Karnov's Revenge）が、ゲームオーバーの後に真っ黒のまま戻らない事がある不具合も直した。FBNeo で、読み込みが 2 秒ほど余分にかかる事がある問題を直した（League Bowling で確認）。ゲーム中に保存や読み込みが失敗した時の、案内と、消すデータを選ぶ画面を足した。CD プレーヤーに出るディスク全体の時間が 2 秒短かった点を直し、CD プレーヤーから同じディスクのゲームへ戻る時の待ち時間を短くした。
- MVS 版 v1.5：遊び方の説明の画面を足した。この画面が無かったために本物と違っていた、2P が途中参加できる時期（`nam1975`）と、2P だけで始めた時の動き（`bstars`・`bstarsh`）も、本物と同じ結果になった。
- MVS 版 v1.5：日本版を足した。MAME・FBNeo・Geolith で日本の BIOS を選ぶと、日本版の題名と文章になり、クレジットを 1P と 2P で共通に使う。
- ネオジオ CD 版 v1.6・MVS 版 v1.5・AES 版 v1.4：スタートボタンを押した時に、BIOS がゲームへ渡す値を本物と同じにした（これで直ったゲームは見つかっていない）。

## English
A compatible BIOS (68000 and Z80 assembly) for running Neo Geo CD, MVS (arcade) and AES (home cartridge) games in emulators.

The behavior of the original BIOS was analyzed and new code was written. No code, font, sound, logo or graphics data was copied from the original BIOS, and no code from NeopenBIOS, OpenNCD or Universe BIOS is included. For compatibility with games, the calling conventions, addresses and table values follow the original, so some values are identical. See `似ている処理.md` (in Japanese). Generative AI was used to create the code, graphics, sound and documents.

**How to use with MAME (tested with 0.289 and 0.276)**
1. Download the ZIP for your system: [Neo Geo CD v1.6](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/cd-v1.6), [MVS v1.5](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/mvs-v1.5) or [AES v1.4](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/aes-v1.4). ("Source code" does not contain the built BIOS.)
2. If your MAME `roms` folder already has a ZIP or folder with the same name as the one you downloaded, move it somewhere else first. Leave the ZIP files for other systems in place. Then put the downloaded ZIP in `roms` without extracting it.
3. Neo Geo CD: run `mame neocdz -cdrom "disc.chd"`. (`neocdz` is the CDZ model.)
4. MVS: put your game ZIP files in `roms` and run, for example, `mame kof98`. If you have selected another BIOS before, add `-bios euro`. Use `-bios japan` for the Japanese version (v1.5 or later). `minasan`, `bakatono` and `janshin` use the Japanese version by default. Run `kizuna4p` without `-bios`.
5. AES: put your game ZIP files in `roms` (the same files as MVS) and run, for example, `mame aes kof98 -bios asia`. Use `-bios japan` for the Japanese version.
6. Memory card (MVS and AES): add `-memc "card.neo"` to insert a card (MAME creates the file if it does not exist). `irrmaze`, `kizuna4p` and `popbounc` do not start with a card inserted; the same happens with the original BIOS.

**How to use with RetroArch**

Put the ZIP, without extracting it, in the location listed for each core. `system` is RetroArch's BIOS folder. Create the folders if they do not exist, and move any existing BIOS ZIP with the same name somewhere else first.
- NeoCD core: `system/neocd/neocdz.zip`. Games: `.chd` or `.cue`.
- FBNeo core, MVS and AES: `system/fbneo/patched/neogeo.zip` (also for AES; FBNeo does not use `aes.zip`). For AES, set the core option "Neo-Geo mode" to `AES_EUR` (AES Europe/Asia) or `AES_JAP` (AES Japan). With any other value, games run as MVS. For the Japanese MVS version, set "Neo-Geo mode" to `DIPSWITCH` and the per-game "BIOS" option to "MVS Japan ver. 6 (? slot)" (`MVS_JAP` does not select it).
- FBNeo core, Neo Geo CD: `system/fbneo/patched/neocdz.zip`. Games: `.chd` or `.cue`, in a folder named `neocd`.
- Geolith core, Neo Geo CD: `system/neocdz.zip` (use v1.4 or later; the loading screen is garbled with v1.3 and earlier). Tested with `.chd` games.
- Geolith core, cartridge games (`.neo`): put `aes.zip` (AES) or `neogeo.zip` (MVS) in `system`. Games run as AES by default, which needs `aes.zip`. For MVS, set the core option "System Type" to "Neo Geo MVS (Arcade)" (`mvs` in the settings file) and restart the game. In MVS mode, the Japan region setting uses the Japanese BIOS; all other regions use the US BIOS.
- Keep the FBNeo option "Allow patched romsets" enabled (this is the default).
- To use memory cards in FBNeo, set the core option "Memory card mode" to `per-game` (one card for each game) or `shared` (one card for all games). The default is `disabled` (no card).
- FB Alpha, FB Alpha 2012, FB Alpha 2012 Neo Geo and MAME 2003-Plus cores: put `neogeo.zip` in the same folder as your game ZIP files. For AES, set "Force Neo Geo mode" (FB Alpha) or "Neo Geo Mode" (FB Alpha 2012 Neo Geo) to `AES`, or "Specify Neo Geo BIOS" to `asia-aes` (MAME 2003-Plus). Use FB Alpha 2012 for MVS only; its AES setting had no effect in our tests. MAME 2003-Plus needs game ZIP files made for that core; if they contain an original BIOS, that BIOS is used instead. FBNeo is recommended for new setups.

The ZIP files also contain our own versions of the other system ROMs (`000-lo.lo` in all of them, `sfix.sfix` in `neogeo.zip`), so you only need to provide the games. `neogeo.zip` also has copies of the same files under other names that FBNeo, Geolith and older cores look for (only `sp-45.sp1` is larger: the same data repeated four times, 512 KB). MAME warns about wrong checksums for `neocd.bin` (Neo Geo CD) and for `sp-s2.sp1`, `vs-bios.rom`, `sm1.sm1` and `sfix.sfix` (MVS), and for `neo-epo.bin` and `neo-po.bin` (AES), and for `sp-45.sp1` or `japan-j3.bin` with `kizuna4p`, but the games still run. If you see warnings about other files, check your game ROMs and the location of the BIOS ZIP.

**Notes**
- For emulators only.
- In MAME 0.289, 73 Neo Geo CD discs, 278 MVS sets (US and Japanese versions) and 271 AES games (both versions) were run with scripted input, and no game failed only with this BIOS (20 of the AES games do not run with the original BIOS either).
- In MAME 0.276, startup was confirmed for 73 Neo Geo CD discs and 229 AES games, and 281 MVS sets were tested (266 of them went on to the next screen after a coin and Start with scripted input). The 73 discs were also tested with NeoCD, FBNeo and Geolith, and 267 games each for MVS and AES were run in FBNeo (in AES mode, `kf2k3bla` and `kf2k3pl` stay black with the original BIOS too). Only startup and early gameplay were checked; `kof98` (MVS and AES) is the only game confirmed to the ending. Please back up your save data.
- To back up your saves, close the emulator first, then copy the `nvram` folder and your card files (MAME), or RetroArch's save folder (in FBNeo, saves are in the `fbneo` folder inside it; `.memcard` files are memory cards and `.fs` files are backup RAM). If a save file may be damaged, try it on a copy, because other data could be erased as well. Do not load save states made with another version of this BIOS: addresses inside the BIOS differ between versions, so they may not work correctly. Normal in-game saves can still be used.
- Saving to the backup RAM works on the CD system and the MVS, and saving to a memory card works on the MVS and the AES. On the CD system, backup RAM that has never been used is formatted at startup without asking; existing data is not erased. During a game, holding A+B+C and pressing Select returns to the title, and holding A+B+C and pressing Start opens the CD player. Emulators cannot tell whether a disc is an original pressing, so this BIOS always treats it as one. On the MVS, backup RAM data for 8 games can be kept, and from the 9th game on, the last slot is replaced.
- CD player: it appears when you insert a music CD, or when you hold A+B+C and press Start during a game. Move the hand with the D-pad and press A. With a game disc, START (or the Start button) reloads the disc and starts the game. MEMORY opens the save data manager (format, list, delete, user name).
- MVS region: US and Japan. Games run as the US version unless you select the Japanese BIOS (see above); the Europe and Asia settings also run as US. In the Japanese version, players 1 and 2 share the same credits, as with the original Japanese BIOS. The settings screens are in English in both versions.
- MVS how-to-play screen: some games (such as `nam1975`, `bstars` and `mahretsu`) show it after you press Start. The joystick and buttons on the screen light up along with the instructions. Press any of A to D to skip it.
- MVS service menu: press the test button during a game. In MAME, this is the "Service Mode" key (F2 by default); you can also start with the DIP switch "Setting Mode" on. In FBNeo, hold Start for about 2 seconds (with the core option "Diagnostic Input" set to `Hold Start`, the default). It has hardware tests, cabinet and game settings, coin and play statistics, the clock and a 4-digit code number (it can only be registered). Use up/down and A to select, and C to go back. In the hardware test, press Start to go to the next screen (hold it in the input test). Opening the menu ends the current game, and EXIT restarts it. In the "BACKUP MEMORY" screen of the hardware test, holding A+B+C for about 1 second erases the settings, the statistics and the backup RAM saves of all games. In FBNeo, the sound test shows "NO SOUND ROM ON THIS BOARD" with the default settings; set the core option "BIOS" to "MVS Asia/Europe ver. 5 (1 slot)" to use it.
- AES memory card manager: hold A+B+C+D on controller 1 while starting. You can format a card, list, copy and delete data, and enter a user name. Copying a whole card replaces everything on the destination card. To copy, you swap cards when asked (in MAME, use "File Manager" in the Tab menu). FBNeo cannot swap cards, so copying is not available there.
- When saving to or loading from a memory card (MVS and AES) or the backup RAM (CD system) fails during a game, a message is shown. If it is full, you can choose data to delete. If it is unused or its management data is damaged, the AES and the CD system ask before formatting it, but the MVS formats it without asking when the game saves, just like the original. **Formatting erases any data left on a damaged card or in damaged backup RAM.** On the MVS, these screens close by themselves after about 15 seconds. On the CD system, no message is shown while the disc is being read (no game is known to do this). Deleted data and formatted cards or backup RAM cannot be restored.
- Not included: the startup logo screen, multi-slot switching, showing credits on the marquee LEDs and exporting statistics to a special card (MVS); the 5-second warning screen of the Japanese BIOS (AES).
- No games or original BIOS files are included. This project does not tell you where to get them. Please use games you own.
- This is not an official SNK product.

**License**: The code, graphics, sound and documents created for this project are released under the MIT License (see `LICENSE`). The license does not cover the original BIOS, games or third-party trademarks.

To build it yourself, use the commands in the "作り方" section above. The other documents are in Japanese.
