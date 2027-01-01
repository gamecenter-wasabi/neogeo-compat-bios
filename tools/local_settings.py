"""パソコンごとに違う場所（MAME・ゲームのフォルダなど）を読む共通の部品。regress_mvs.py・regress_aes.py・cd/common.py が使う。

書き方：このフォルダに local_settings.json を作り、下の項目を絶対パスで書く。Git に入れない（.gitignore に書いてある）。
同じ事を環境変数でも指定できる（かっこの中の名前。環境変数の方を優先する）。
    cd_tmp            CD 版のテストの BIOS と結果を置くフォルダ（NEOGEO_CD_TMP）
    mvs_tmp           MVS 版のテストの BIOS と結果を置くフォルダ（NEOGEO_TMP）
    aes_tmp           AES 版のテストの BIOS と結果を置くフォルダ（NEOGEO_AES_TMP）
    emu_tmp           MAME 以外のエミュレーターのテストの、コア・BIOS・結果を置くフォルダ。regress_libretro.py が使う（NEOGEO_EMU_TMP）
    mame              MAME の実行ファイル（NEOGEO_MAME）
    chdman            MAME に付いている chdman の実行ファイル。cd/discinfo.py だけが使う（NEOGEO_CHDMAN）
    cd_discs          ネオジオ CD のディスク（*.chd）のフォルダ。読むだけ。FBNeo で使う時は、名前を neocd にする（NEOGEO_CD_DISCS）
    mame_hash         MAME に付いているソフトの一覧（neogeo.xml）のフォルダ。regress_aes.py だけが使う（NEOGEO_HASH）
    mvs_roms          MVS のゲームの ROM のフォルダ。AES 版のテストも同じ物を使う。読むだけ（NEOGEO_ROMS）
    neo_roms          Geolith 用に変えたゲーム（*.neo）のフォルダ。make_neo.py が書き、regress_libretro.py が読む（NEOGEO_NEO_ROMS）
    forbidden_drives  結果を書かないと決めたドライブの配列（例：["D:"]）。無くてもよい
"""
import json, os, re, sys
from pathlib import Path

ENV = {"cd_tmp": "NEOGEO_CD_TMP", "mvs_tmp": "NEOGEO_TMP", "aes_tmp": "NEOGEO_AES_TMP", "emu_tmp": "NEOGEO_EMU_TMP", "mame": "NEOGEO_MAME",
       "chdman": "NEOGEO_CHDMAN", "cd_discs": "NEOGEO_CD_DISCS", "mvs_roms": "NEOGEO_ROMS", "mame_hash": "NEOGEO_HASH",
       "neo_roms": "NEOGEO_NEO_ROMS"}
FILE = Path(__file__).resolve().parent / "local_settings.json"
SETTINGS = json.loads(FILE.read_text(encoding="utf-8")) if FILE.exists() else {}


def place(name):
    """項目の場所を文字で返す。書いていない時と、書いてはいけないドライブの時は、理由を出して止める。"""
    value = os.environ.get(ENV[name]) or SETTINGS.get(name)
    if not value:
        sys.exit(f"{name} の場所が決まっていません。tools/local_settings.py の説明を見て、local_settings.json か環境変数 {ENV[name]} に書いてください")
    if name.endswith(("_tmp", "neo_roms")) and value[:2].upper() in [d.upper() for d in SETTINGS.get("forbidden_drives", [])]:
        sys.exit(f"{value} は、書かないと決めたドライブです（local_settings.json の forbidden_drives）")
    return value


def folder_name(name):
    """結果を入れるフォルダの名前を調べて返す。道具はこの名前のフォルダの中を消して作り直すので、
    「..」や「/」の入った名前で、結果のフォルダの外を消さないようにする。"""
    if not re.fullmatch(r"\w[\w.-]*", name):
        sys.exit(f"{name!r} は名前に使えません。文字・数字・「_」「-」「.」だけにしてください")
    return name
