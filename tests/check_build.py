# このファイルは、生成したBIOS（MVSの本体と音のCPUの分、ネオジオCDの分、AESの2つ）と基板のROMが、記録した版と同じかを確かめる。
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path

# 2026-12-27 の版の SHA-256。本体は68000の読み取り順（ビッグエンディアン）。BIOSを変えたら書き換える。
EXPECTED = {
    "mvs_cart_boot.bin": "e72a5db15d78f3e45bf197659bfe92d7795931c173c9d5697325bac757c11e0f",
    "mvs_sound_boot.bin": "fb2670e9ea89e75cd739e1595891939266fe4a7d75dd28fb803cd8768b3a86f2",
    "neocd.bin": "530e5d7a78fd87f76c97de63380546c0b08dedc53179d546fc56d1c20770d44f",
    "neo-epo.bin": "292b8c658537770161ad8744c334630120274195251847f6085b2b9f7303216f",  # AES。エミュレーターが読む形（2 バイトごとに入れ替えた並び）
    "neo-po.bin": "0de61e264b160e6c6b68a4531a0abb60595f266d5b98450b908f267135c6ef77",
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
