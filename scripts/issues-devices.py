#!/usr/bin/env python3
"""从 issue 表单正文里抓出勾选的机型。

用法：python3 scripts/issues-devices.py < body.md
输出：空格分隔的 oneplus_* 机型 id（按 devices.json 校验、去重、保持表单里的先后顺序）

表单里每个勾选项长这样（GitHub 渲染后就是这一行）：
    - [X] Ace 5（oneplus_ace5_b）
所以只需要认 "- [x]" 行，再把括号里的 id 抠出来。
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
KNOWN = json.load(open(os.path.join(HERE, "..", "devices.json"), encoding="utf-8"))
KNOWN_SET = set(KNOWN)


def extract(body: str):
    picked = []
    for line in body.splitlines():
        m = re.match(r"\s*[-*]\s*\[[xX]\]\s*(.+)$", line)
        if not m:
            continue
        for dev in re.findall(r"oneplus_[a-z0-9_]+", m.group(1)):
            if dev in KNOWN_SET and dev not in picked:
                picked.append(dev)
    return picked


def main() -> int:
    body = sys.stdin.read()
    picked = extract(body)
    if not picked:
        print("没有勾选任何机型", file=sys.stderr)
        print("")
        return 0
    print(" ".join(picked))
    return 0


if __name__ == "__main__":
    sys.exit(main())
