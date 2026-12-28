# このファイルは、生成したBIOS（MVSの本体と音のCPUの分、ネオジオCDの分、AESの2つ）と基板のROMが、記録した版と同じかを確かめる。
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path

# 2026-12-28 の版の SHA-256。本体は68000の読み取り順（ビッグエンディアン）。BIOSを変えたら書き換える。
EXPECTED = {
    "mvs_cart_boot.bin": "65f05e0fe85931dce43964d090a62ce5c8a4297241693126bfdc448206275341",
    "mvs_sound_boot.bin": "77fa195ebab4f37569eb5e5f62168174aae67c28a29cd733febc488cc117fbcd",
    "neocd.bin": "2d008fc57d9f9105dddd27177ffb2203baee4f57b3e1b6a49f442ec352f8a646",
    "neo-epo.bin": "6c51b2c92e76152c5f87fbe91f7410cd8c6cc5e635b85bb58fce20dd07d3a076",  # AES。エミュレーターが読む形（2 バイトごとに入れ替えた並び）
    "neo-po.bin": "d061f39784cb084a0dced1d9f99f13fa4e895aabe086c115b79c90a2cec272b0",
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
