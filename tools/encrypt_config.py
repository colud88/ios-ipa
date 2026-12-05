"""把明文配置加密成 obsideo 能存的一行 base64

用法：
  python tools/encrypt_config.py <明文文件> [key_hex]

  不给 key_hex 就随机生成一个，并打印出要放进 URL 的 #k= 片段
  给了 key_hex 就用它（32 字节 = 64 个 hex 字符）

格式：
  [nonce 12B][ciphertext][tag 16B]  →  URL-safe base64（去掉 = 填充）
"""

import base64
import os
import secrets
import sys

from cryptography.hazmat.primitives.ciphers.aead import AESGCM


def encrypt(plaintext: bytes, key: bytes):
    nonce = secrets.token_bytes(12)
    ct_and_tag = AESGCM(key).encrypt(nonce, plaintext, None)
    blob = nonce + ct_and_tag
    return blob, base64.urlsafe_b64encode(blob).decode().rstrip("=")


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)

    src = sys.argv[1]
    if not os.path.isfile(src):
        print("找不到文件: %s" % src)
        sys.exit(1)

    plaintext = open(src, "rb").read()

    if len(sys.argv) >= 3:
        key_hex = sys.argv[2].strip().lower()
        if len(key_hex) != 64:
            print("key 必须 32 字节（64 个 hex 字符），你给的是 %d 个" % len(key_hex))
            sys.exit(1)
        key = bytes.fromhex(key_hex)
        print("使用提供的 key")
    else:
        key = secrets.token_bytes(32)
        key_hex = key.hex()
        print("随机生成新 key")

    blob, b64 = encrypt(plaintext, key)

    print()
    print("=" * 68)
    print("明文  %d 字节" % len(plaintext))
    print("密文  %d 字节（nonce 12 + ct %d + tag 16）" % (len(blob), len(plaintext)))
    print("base64 %d 字符" % len(b64))
    print()
    print("--- key（放进 URL 的 #k= 后面）---")
    print(key_hex)
    print()
    print("--- 上传到 obsideo 的内容（整行复制）---")
    print(b64)
    print()
    print("--- 完整 URL ---")
    print("https://obsideo.io/s/<ID>#k=%s&n=%s"
          % (key_hex, os.path.splitext(os.path.basename(src))[0]))
    print("=" * 68)

    # 回解自检
    back = base64.urlsafe_b64decode(b64 + "=" * (-len(b64) % 4))
    nonce, ct = back[:12], back[12:]
    plain2 = AESGCM(key).decrypt(nonce, ct, None)
    print()
    print("自检：回解 %s" % ("成功，内容一致" if plain2 == plaintext else "失败！"))
    if plain2 != plaintext:
        sys.exit(1)

    # 顺便写出密文文件，方便直接上传
    out = src + ".enc"
    with open(out, "wb") as f:
        f.write(b64.encode())
    print("已写出: %s（base64 文本，可直接上传）" % out)


if __name__ == "__main__":
    main()
