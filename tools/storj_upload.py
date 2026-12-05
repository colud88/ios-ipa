"""
Storj 覆盖上传：URL 不变

用法：
  python tools/storj_upload.py <本地文件>

前提：在同目录放 storj_s3.json
{
  "endpoint": "https://gateway.storjshare.io",
  "access_key": "jw3k...",
  "secret_key": "jz3k...",
  "bucket": "kinbaseus",
  "object": "config.example.json.enc"
}

装依赖：
  pip install boto3
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CFG = os.path.join(HERE, "storj_s3.json")

if not os.path.isfile(CFG):
    print("缺少 %s" % CFG)
    print()
    print("内容格式：")
    print(json.dumps({
        "endpoint": "https://gateway.storjshare.io",
        "access_key": "你的 Access Key",
        "secret_key": "你的 Secret Key",
        "bucket": "kinbaseus",
        "object": "config.example.json.enc",
    }, indent=2, ensure_ascii=False))
    sys.exit(1)

cfg = json.load(open(CFG, encoding="utf-8"))

if len(sys.argv) < 2:
    print("用法: python tools/storj_upload.py <本地文件>")
    sys.exit(1)

src = sys.argv[1]
if not os.path.isfile(src):
    print("找不到 %s" % src)
    sys.exit(1)

try:
    import boto3
    from botocore.config import Config
except ImportError:
    print("需要 boto3：pip install boto3")
    sys.exit(1)

bucket = cfg["bucket"]
key = cfg.get("object") or os.path.basename(src)
size = os.path.getsize(src)

print("=== 上传 ===")
print("  本地    %s  (%d 字节)" % (src, size))
print("  bucket  %s" % bucket)
print("  object  %s" % key)
print("  endpoint %s" % cfg["endpoint"])
print()

s3 = boto3.client(
    "s3",
    endpoint_url=cfg["endpoint"],
    aws_access_key_id=cfg["access_key"],
    aws_secret_access_key=cfg["secret_key"],
    config=Config(
        signature_version="s3v4",
        s3={"addressing_style": "path"},
        # boto3 >= 1.36 默认给每个请求算 CRC32 checksum，
        # Storj 的 S3 gateway 不认，会报 MissingContentLength。
        request_checksum_calculation="when_required",
        response_checksum_validation="when_required",
    ),
)

import io

# 关键两点：
#   ① Body 用 BytesIO，boto3 才会正确带 Content-Length
#   ② 直接传 bytes 在 Storj 上会报 MissingContentLength
#   ③ CacheControl=no-store，客户端每次拿最新的
s3.put_object(
    Bucket=bucket,
    Key=key,
    Body=io.BytesIO(open(src, "rb").read()),
    ContentType="application/octet-stream",
    CacheControl="no-store",
)

head = s3.head_object(Bucket=bucket, Key=key)
print("  上传成功")
print("  服务器上的大小  %d 字节" % head["ContentLength"])
print("  ETag           %s" % head["ETag"].strip('"')[:32])
print()
print("=== 现在用你原来那个链接拉一下 ===")
print("  https://link.storjshare.io/raw/<accessKey>/%s/%s" % (bucket, key))
print()
print("  如果内容和本地一致 → URL 可以永久复用，以后换配置只跑这个脚本")
print("  如果 404 / 内容没变 → 那个 accessKey 只绑了旧 object，")
print("                        要回 Storj 控制台重新点一次 Share 生成 bucket 范围的链接")
