# -*- coding: utf-8 -*-
"""
mdcX Max 激活码生成器（作者自用）

算法与 App 内 License.swift 完全一致：
    code = HMAC-SHA256(secret, deviceCode) 的十六进制前 8 位，格式 XXXX-XXXX
设备码形如 MX-1A2B-3C4D（App 到期锁页 / 设置-授权与联系 里可复制）。

用法：
    python gen_activation.py MX-1A2B-3C4D
"""
import hmac
import hashlib
import sys

SECRET = "MDCX-MAX-2.4.6-TRIAL-KEY-9F1C7D"   # 必须与 License.swift 中的 secret 一致


def activation_code(device_code: str) -> str:
    mac = hmac.new(SECRET.encode("utf-8"), device_code.strip().upper().encode("utf-8"),
                   hashlib.sha256).hexdigest().upper()
    return f"{mac[:4]}-{mac[4:8]}"


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("用法: python gen_activation.py MX-1A2B-3C4D")
        sys.exit(1)
    print(activation_code(sys.argv[1]))
