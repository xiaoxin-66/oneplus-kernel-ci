#!/usr/bin/env python3
"""从 issue 正文里抓出勾选的编译选项，直接输出 build.yml 的 -f 参数（每行 KEY=VALUE）。

用法：python3 scripts/issues-options.py < body.md

约定（写死在 issue 模板每个选项 label 末尾的括号里）：
  - [x] 风驰驱动 HMBIRD 1.0（SCHED_HMBIRD）        → 布尔键：勾上 true，没勾 false
  - [x] KPM 修补（kptools -p -s 123，推荐）（KPM=KPM）  → 三选一：勾上取等号右边
  - [x] SukiSU Nova（SU_MANAGER=SukiSU Nova）      → 五选一：值里可以带空格
同一组勾了多个只认模板里排在最上面的那个（保持确定性，不猜）。

固定映射：
  ZRAM_ON   → ZRAM=1/lz4kd/8589934592 | 0/lz4kd/8589934592
  CACHE     → BUILD_NOCACHE=false（勾了才复用缓存）| true（默认不启用缓存）
未出现在正文里的键按「不勾」处理，也就是最精简的一套。
"""
import re
import sys

# 布尔开关：勾上就对 build.yml 传 true
BOOL_KEYS = [
    "SCHED_HMBIRD",
    "LZ4_UPDATE",
    "LSM_BBG",
    "NETFILTER",
    "CCM",
    "NOMOUNT",
    "UNICODE_BYPASS",
    "DROID_SPACES",
    "RE_KERNEL",
    "SUSFS_DEV",
    "FAST_BUILD",
]

# 三选一：没勾就是 N/A
CHOICE_KEYS = {
    "KPM": "N/A",
    "SUSFS_CI": "N/A",
    "SU_MANAGER": "SukiSU Nova",
}

ZRAM_ON = "1/lz4kd/8589934592"
ZRAM_OFF = "0/lz4kd/8589934592"

LINE = re.compile(r"^\s*[-*]\s*\[([ xX])\]\s*(.+?)\s*$")
TOKEN = re.compile(r"[（(]\s*([A-Z][A-Z0-9_]*)\s*(?:=\s*([^）)]+?)\s*)?[）)]")


def parse(body: str):
    ticked = set()
    choice = {}
    order = []
    for raw in body.splitlines():
        m = LINE.match(raw)
        if not m:
            continue
        on = m.group(1).lower() == "x"
        text = m.group(2)
        tok = TOKEN.search(text)
        if not tok:
            continue
        key = tok.group(1)
        val = tok.group(2)
        if val is not None:
            val = val.strip()
        if val is None:
            if on:
                ticked.add(key)
            continue
        if on and key not in choice:
            choice[key] = val
            order.append(key)
    return ticked, choice


def main() -> int:
    body = sys.stdin.read()
    ticked, choice = parse(body)

    out = []

    for k in BOOL_KEYS:
        out.append("%s=%s" % (k, "true" if k in ticked else "false"))

    for k, default in CHOICE_KEYS.items():
        out.append("%s=%s" % (k, choice.get(k, default)))

    out.append("ZRAM=%s" % (ZRAM_ON if "ZRAM_ON" in ticked else ZRAM_OFF))
    # 默认不启用缓存：只有明确勾了「启用缓存」才允许复用 ccache
    out.append("BUILD_NOCACHE=%s" % ("false" if "CACHE" in ticked else "true"))

    for m in sorted(choice):
        print("::debug::选项 %s=%s" % (m, choice[m]), file=sys.stderr)

    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
