# このファイルは、生成したBIOS（MVSの本体と音のCPUの分、ネオジオCDの分、AESの2つ）と基板のROMが、記録した版と同じかを確かめる。
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path

# 2026-12-27 の版の SHA-256。本体は68000の読み取り順（ビッグエンディアン）。BIOSを変えたら書き換える。
EXPECTED = {
    "mvs_cart_boot.bin": "2d3aa7951a6cc54fa0ca857423840d062cbea95076996b76e2a9531ec8e4ad16",
    "mvs_sound_boot.bin": "fb2670e9ea89e75cd739e1595891939266fe4a7d75dd28fb803cd8768b3a86f2",
    "neocd.bin": "abe3c63be1f80bb710ab87ac6b0348fa4cd1806198a4297ae90c868dda7a5fc3",  # 2026-12-27 の版（NeoCD・FBNeo でも動くようにした）
    "neo-epo.bin": "cb56c930b9f9d9d84998999e956933e60687889ba1e03f10786a81eea9c04330",  # AES。エミュレーターが読む形（2 バイトごとに入れ替えた並び）
    "neo-po.bin": "fcd260bbff9e11acef7de831d753c1ed47df4e375e6b8f3e8a7ad1063f6149ff",
    "000-lo.lo": "2a76f023dc578804c6bcd58ed514ffc04fcb433b3bd75d4452575ffda57a0707",
    "sfix.sfix": "cc7cf220ca261a5918e2473590d42a95676ef9e77a6a55c7c24b3241b84b7056",
}
SIZE = {"neocd.bin": 524288}  # 書いていない物は 131,072 バイト


def main():
    """ビルド結果のフォルダを1つ受け取り、大きさかハッシュが違う場合は失敗を返す。"""
    parser = ArgumentParser(description="自作BIOSの大きさとSHA-256を確認")
    parser.add_argument("folder", type=Path)
    folder = parser.parse_args().folder
    bad = []
    for name, expected in EXPECTED.items():
        image = (folder / name).read_bytes()
        digest = sha256(image).hexdigest()
        print(f"{name}：{len(image):,} バイト / SHA-256 {digest}")
        if len(image) != SIZE.get(name, 131072) or digest != expected:
            bad.append(name)
    # MAME が読む名前のファイルは、上の確認済みのファイルから作られた物かを調べる（本体は 2 バイトごとに入れ替えた形）
    cart = bytearray((folder / "mvs_cart_boot.bin").read_bytes())
    cart[0::2], cart[1::2] = cart[1::2], cart[0::2]
    for name, image in (("sp-s2.sp1", bytes(cart)), ("sm1.sm1", (folder / "mvs_sound_boot.bin").read_bytes())):
        if (folder / name).read_bytes() != image:
            bad.append(name)
    if bad:
        raise SystemExit("記録した版と一致しません：" + "、".join(bad))
    print("記録した版と一致。ゲームの動作は tools/regress_mvs.py・regress_aes.py・cd/all.py・regress_libretro.py で別に確認します。")


if __name__ == "__main__":
    main()
