# このファイルは、生成したBIOS（MVSの本体と音のCPUの分、ネオジオCDの分、AESの2つ）と基板のROMが、記録した版と同じかを確かめる。
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path

# 2026-12-28 の版の SHA-256。本体は68000の読み取り順（ビッグエンディアン）。BIOSを変えたら書き換える。
EXPECTED = {
    "mvs_cart_boot.bin": "7f7cec6e22933c5acf7088246a11e376a4dfafee66bca9badd0de73963c84bd3",
    "mvs_sound_boot.bin": "77fa195ebab4f37569eb5e5f62168174aae67c28a29cd733febc488cc117fbcd",
    "neocd.bin": "bde56f63f14bfff47085d1755053b0b82808a19eda4d410b92d99115f89c7550",
    "neo-epo.bin": "e3173fe207196397d66c12726883bf5bd4240c6863bd890d265fbb41da40aa1e",  # AES。エミュレーターが読む形（2 バイトごとに入れ替えた並び）
    "neo-po.bin": "aed7904b7ec59a1932bf3871a8c3d360beb3cd13122e2f9e93043de5bf36ed6a",
    "000-lo.lo": "2a76f023dc578804c6bcd58ed514ffc04fcb433b3bd75d4452575ffda57a0707",
    "sfix.sfix": "ba7556f28df4d0f35bbfbe68850686d88c972c91f70418c17d131f30c1868fe2",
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
