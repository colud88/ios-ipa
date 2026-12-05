"""批量把邮箱加进 App Store Connect（App Manager / Admin key 才能跑）

用法：
  python tools/asc_invite.py emails.txt

emails.txt 一行一个邮箱，例如：
  a@example.com
  b@example.com

跑完 Apple 会给每个邮箱发邀请邮件，邮件里有 TestFlight 的 code。
之后还要在 TestFlight -> Internal Testing -> 组里把他们加进去（脚本末尾会给命令）。
"""

import json
import os
import subprocess
import sys
import time

# ---- 填这里 ----
KEY_ID = "ZVCMFJPXM8"
ISSUER_ID = "9dd0d329-2a2d-4d1b-a8dc-074106016c7e"
KEY_PATH = os.path.expanduser("~/Downloads/AuthKey_ZVCMFJPXM8.p8")
# ----------------

import jwt  # pip install pyjwt[crypto]

TOKEN_CACHE = {"token": None, "exp": 0}


def make_token() -> str:
    now = int(time.time())
    if TOKEN_CACHE["token"] and now < TOKEN_CACHE["exp"] - 60:
        return TOKEN_CACHE["token"]
    payload = {
        "iss": ISSUER_ID,
        "iat": now,
        "exp": now + 20 * 60,
        "aud": "appstoreconnect-v1",
    }
    headers = {"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}
    key = open(KEY_PATH, encoding="utf-8").read()
    token = jwt.encode(payload, key, algorithm="ES256", headers=headers)
    TOKEN_CACHE["token"] = token
    TOKEN_CACHE["exp"] = now + 20 * 60
    return token


def api(method: str, path: str, body=None):
    args = [
        "curl.exe", "-sS", "-m", "60", "-X", method,
        "-H", "Authorization: Bearer " + make_token(),
        "-H", "Content-Type: application/json",
    ]
    if body is not None:
        pf = os.path.join(os.environ["TEMP"], "asc_body.json")
        json.dump(body, open(pf, "w", encoding="utf-8"))
        args += ["--data-binary", "@" + pf]
    args.append("https://api.appstoreconnect.apple.com" + path)
    r = subprocess.run(args, capture_output=True)
    out = r.stdout.decode("utf-8", "replace").strip()
    try:
        return json.loads(out)
    except Exception:
        return {"_raw": out}


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)

    src = sys.argv[1]
    if not os.path.isfile(src):
        print("找不到 %s" % src)
        sys.exit(1)

    emails = [l.strip() for l in open(src, encoding="utf-8") if l.strip() and not l.startswith("#")]
    print("=== 待邀请 %d 个邮箱 ===" % len(emails))
    for e in emails[:10]:
        print("  " + e)
    if len(emails) > 10:
        print("  ... 还有 %d 个" % (len(emails) - 10))

    print()
    print("=== 开始邀请（角色 DEVELOPER，只给 TestFlight 权限）===")
    ok, fail = [], []
    for i, email in enumerate(emails, 1):
        body = {
            "data": {
                "type": "users",
                "attributes": {
                    "firstName": "Tester",
                    "lastName": str(i),
                    "email": email,
                    "roles": ["DEVELOPER"],
                    "allAppsVisible": False,
                    "provisioningAllowed": False,
                },
                "relationships": {
                    "visibleApps": {
                        "data": [
                            {"type": "apps", "id": "6837931814"},
                        ]
                    }
                },
            }
        }
        r = api("POST", "/v1/users", body)
        if "data" in r:
            print("  OK   %-32s id=%s" % (email, r["data"]["id"]))
            ok.append((email, r["data"]["id"]))
        else:
            errs = r.get("errors", [{}])
            msg = errs[0].get("detail") or errs[0].get("title") or str(r)[:100]
            print("  FAIL %-32s %s" % (email, msg))
            fail.append((email, msg))
        time.sleep(1)

    print()
    print("=== 结果 ===")
    print("  成功 %d / 失败 %d" % (len(ok), len(fail)))
    if fail:
        print()
        print("  失败的：")
        for e, m in fail:
            print("    %-32s %s" % (e, m))

    print()
    print("=== 下一步 ===")
    print("  ① 这些邮箱会收到 Apple 的邀请邮件，点 Accept 接受")
    print("  ② 接受之后，到 TestFlight -> Internal Testing -> 你的组 -> + 把他们加进去")
    print("     批量加组没有 API，只能在网页上一个一个勾")
    print("  ③ 他们的邮箱会收到第二封 TestFlight 邀请，里面有 code")


if __name__ == "__main__":
    main()
