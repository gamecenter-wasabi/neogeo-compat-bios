# このファイルは、生成したBIOS（MVSの本体と音のCPUの分、ネオジオCDの分、AESの2つ）と基板のROMが、記録した版と同じかを確かめる。
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path

# 2026-12-31 のバージョンの SHA-256。本体は68000の読み取り順（ビッグエンディアン）。BIOSを変えたら書き換える。
EXPECTED = {
    "mvs_cart_boot.bin": "510b9b08460d57974ded9f32dbdf29f490d6ca6b8c3f8ab59052136278e08acb",
    "mvs_sound_boot.bin": "0377e8325eb176dd243b6460cee85629928a89a23e5a66681d6fe56dac76088f",
    "neocd.bin": "4620a1eae738c2839572d41a581fbca16b30c44e37c54c0280e787bddef4c577",
    "neo-epo.bin": "b2df51ca89460d5f026131b134801fd9255390b2f786f8d7928b36e29f433a83",  # AES。エミュレーターが読む形（2 バイトごとに入れ替えた並び）
    "neo-po.bin": "3188136d42f9ad85cc27a3b5c3b816479956a2ccf9280ab933965c992e919b2b",
    "000-lo.lo": "2a76f023dc578804c6bcd58ed514ffc04fcb433b3bd75d4452575ffda57a0707",
    "sfix.sfix": "55261aed8e73740245743ef85b36deb8cc30736d2cd3f8038647e93209fcd2b0",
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
    japan = bytearray(cart)                      # 日本版は、国の 1 バイト（入れ替えた形では $400）だけが違う
    japan[0x400] = 0
    for name, image in (("sp-s2.sp1", bytes(cart)), ("vs-bios.rom", bytes(japan)), ("sm1.sm1", (folder / "mvs_sound_boot.bin").read_bytes())):
        if (folder / name).read_bytes() != image:
            bad.append(name)
    if bad:
        raise SystemExit("記録した版と一致しません：" + "、".join(bad))
    print("記録した版と一致。ゲームの動作は tools/regress_mvs.py・regress_aes.py・cd/all.py・regress_libretro.py で別に確認します。")


if __name__ == "__main__":
    main()
