# ネオジオ CD・ネオジオ MVS の互換 BIOS

[English](#english)

エミュレーターでネオジオ CD と MVS（業務用）のゲームを動かすための、独自に実装した互換 BIOS（68000 と Z80 のアセンブリ）。
本物の BIOS を解析して動きを調べ、コードを新しく書きました。本物のコード・字・音・ロゴ・絵は写していません。NeopenBIOS・OpenNCD・Universe BIOS のコードも入れていません。
コード・絵・音・文書の作成には、生成 AI を使っています。
ゲームとの互換のために、呼び出し方・番地・表の値を本物に合わせてあるので、一部の値は本物と同じになります。どこが、なぜ同じかは `似ている処理.md` にあります。

## ダウンロード
| 機種 | ページ | ZIP |
|---|---|---|
| ネオジオ CD | [ネオジオ CD 版 v1.0](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/cd-v1.0) | `neocdz.zip` |
| MVS（業務用） | [MVS 版 v1.0](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/mvs-v1.0) | `neogeo.zip` |

使う機種の方だけで動きます。同じページに並ぶ「Source code」は、自分で組み立てる人向けで、組み立て済みの BIOS は入っていません。

## 使い方（MAME）
確認したのは MAME 0.276 です（ネオジオ CD は、CDZ の `neocdz`）。ほかのエミュレーターでは確認していません。

1. `roms` フォルダに `neocdz.zip`・`neogeo.zip`（または同じ名前のフォルダ）がすでにある時は、別の場所へ移しておく。
2. ダウンロードした ZIP を、展開せずに、そのまま MAME の `roms` フォルダに置く。MAME の `rompath` を変えている時は、その場所に置く。
3. 自分で用意したゲームを起動する。MVS のゲームの ZIP は `roms` フォルダに置く。
   - ネオジオ CD：`mame neocdz -cdrom "ディスク.chd"`
   - MVS：`mame kof98`（`kof98` の所に、MAME でのゲームの名前を書く。`.zip` は付けない）。前にほかの BIOS を選んだ事がある時は、`-bios euro` を付ける
   - `minasan`・`bakatono`・`janshin` は、いつも `-bios euro` を付ける（MAME が、この 3 セットだけ別の BIOS を選ぶため）。`kizuna4p` の起動の仕方は `互換性.md` にある

ZIP の中身は次のとおりです。どれも自作で、ほかに用意するのはゲームだけです。
| ファイル | 中身 | `neocdz.zip` | `neogeo.zip` |
|---|---|:-:|:-:|
| `neocd.bin` | ネオジオ CD の BIOS | ○ | |
| `sp-s2.sp1`・`sm1.sm1` | MVS の BIOS（本体と、音の CPU） | | ○ |
| `000-lo.lo` | キャラクターを縦に縮小する時の表 | ○ | ○ |
| `sfix.sfix` | 本体側の文字の絵 | | ○ |

`000-lo.lo` のほかのファイルは、MAME が知っている物と中身が違うので、チェックサムの警告が出ますが、そのまま動きます。ほかのファイルの警告や「NOT FOUND」は、ゲームの ROM の不足や違いです。

## 出来る事
**ネオジオ CD**
- ディスクからの読み込み、CD の音楽の再生、本体に内蔵のバックアップ RAM への保存と復帰。一度も使っていないバックアップ RAM は、確認の画面を出さずに初期化する（使っているデータは消さない）。
- 起動の画面（炎の尾を引いて飛ぶ CD）と音、読み込み中の画面（左右に走るロボット）は自作。ゲーム専用の読み込み中の画面がディスクにあれば、それを表示する。
- ディスクが無い時・読めない時は、画面に案内を出す。
- 無い物：音楽 CD の再生画面、保存データの管理画面。

**MVS**
- 起動、クレジット、ソフトディップ、バックアップ RAM への保存と復帰。
- 無い物：メモリーカード、時計、筐体の設定の画面、複数のカートリッジの切り替え。
- バックアップ RAM に残せるのは 8 作品分。9 作品目からは、最後の 1 作品分を入れ替えて使う。

家庭用のカートリッジ版（AES）には対応していません。

## 注意
- エミュレーター用です。
- ネオジオ CD は 73 本、MVS は 278 セットの起動を確認しました（MVS の 1 セットを除き、自動の操作で確認）。確認したのは起動と序盤で、最後まで遊べるかは確認していません。くわしくは `互換性.md` にあります。
- 大事な保存データは、先にコピーを取ってください。
- ゲームと本物の BIOS は入っていません。
- SNK の公式の製品ではありません。

## 作り方
Linux か WSL の Ubuntu で、Python 3 と、パッケージ `binutils-m68k-linux-gnu`・`z80asm` を使います。本物の BIOS とゲームは要りません。`build.sh` のあるフォルダで次を動かすと、`out` フォルダに出来ます。

```sh
sh build_cd.sh
sh build.sh
python3 tests/check_build.py out
```

最後の行は、出来た物が確認済みの版と同じかを調べます。MAME で使うのは、ネオジオ CD が `neocd.bin`・`000-lo.lo`、MVS が `sp-s2.sp1`・`sm1.sm1`・`000-lo.lo`・`sfix.sfix` です。

## テストの道具
手元のゲームをまとめて起動し、画面・操作・保存・CD の命令を記録して比べます。先に `tools/local_settings.py` の説明を見て、MAME とゲームの場所を設定してください。使い方は各ファイルの先頭にあります。
- ネオジオ CD：`tools/cd/all.py`
- MVS：`tools/regress_mvs.py`

## 参考にした資料
[NeoGeo Development Wiki](https://wiki.neogeodev.org/)

## ライセンス
このプロジェクトで作ったコード・絵・音・文書は、MIT ライセンスです（`LICENSE`）。本物の BIOS・ゲーム・各社の商標は、このライセンスの対象ではありません。

## 初版の後の変更
公開リリース（ネオジオ CD 版 v1.0、MVS 版 v1.0）を初版とし、それより後に足した物だけをここに書きます。
- まだありません。

## English
A compatible BIOS (68000 and Z80 assembly) for running Neo Geo CD and MVS (arcade) games in emulators.

The behavior of the original BIOS was analyzed and new code was written. No code, font, sound, logo or graphics data was copied from the original BIOS, and no code from NeopenBIOS, OpenNCD or Universe BIOS is included. For compatibility with games, the calling conventions, addresses and table values follow the original, so some values are identical. See `似ている処理.md` (in Japanese). Generative AI was used to create the code, graphics, sound and documents.

**How to use (tested with MAME 0.276 only)**
1. Download the ZIP for your system: [Neo Geo CD v1.0](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/cd-v1.0) or [MVS v1.0](https://github.com/gamecenter-wasabi/neogeo-compat-bios/releases/tag/mvs-v1.0). ("Source code" does not contain the built BIOS.)
2. If your MAME `roms` folder already has `neocdz.zip` or `neogeo.zip` (or a folder with that name), move it somewhere else first. Then put the downloaded ZIP in `roms` without extracting it.
3. Neo Geo CD: run `mame neocdz -cdrom "disc.chd"`. (`neocdz` is the CDZ model.)
4. MVS: put your game ZIP files in `roms` and run, for example, `mame kof98`. If you have selected another BIOS before, add `-bios euro`. Always add it for `minasan`, `bakatono` and `janshin`. For `kizuna4p`, extract `sp-s2.sp1` from `neogeo.zip`, rename it to `japan-j3.bin`, put it in `roms/neogeo`, and run `mame kizuna4p -bios japan`.

The ZIP files also contain our own versions of the other system ROMs (`000-lo.lo` in both, `sfix.sfix` in `neogeo.zip`), so you only need to provide the games. MAME warns about wrong checksums for `neocd.bin` (Neo Geo CD) and for `sp-s2.sp1`, `sm1.sm1` and `sfix.sfix` (MVS), but the games still run. Warnings about other files mean that your game ROMs are missing or different.

**Notes**
- For emulators only. The AES (home cartridge) system is not supported.
- Startup was confirmed for 73 Neo Geo CD discs and 278 MVS sets (all but one MVS set with scripted input). Only startup and early gameplay were checked, so please back up your save data.
- Saving to the backup RAM works on both systems. On the CD system, backup RAM that has never been used is formatted without asking; existing data is not erased. On the MVS, data for 8 games can be kept, and from the 9th game on, the last slot is replaced.
- Not included: the music CD player and save data manager (CD); memory card, calendar, cabinet settings and multi-slot switching (MVS).
- No games or original BIOS files are included.
- This is not an official SNK product.

**License**: The code, graphics, sound and documents created for this project are released under the MIT License (see `LICENSE`). The license does not cover the original BIOS, games or third-party trademarks.

To build it yourself, use the commands in the "作り方" section above. The other documents are in Japanese.
