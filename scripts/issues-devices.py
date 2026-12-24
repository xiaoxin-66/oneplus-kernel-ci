#!/usr/bin/env python3
"""从 issue 正文里抓出勾选的机型。

用法：python3 scripts/issues-devices.py < body.md
输出：空格分隔的 oneplus_* 机型 id（按 devices.json 校验、去重、保持正文里的先后顺序）

两种写法都认：
1) 模板渲染出来的行（最稳）：
       - [X] Ace 5（oneplus_ace5_b）
2) 自己手打的行（简写也算）：
       - [x] ace5_b
       - [x] 13t
简写规则与 build.yml 的 plan 步骤一致：去掉 oneplus_ 前缀 → 前缀命中 → 去掉下划线的尾部命中；
一条简写命中多台就算歧义，直接忽略并提示，不会瞎猜。
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
KNOWN = json.load(open(os.path.join(HERE, "..", "devices.json"), encoding="utf-8"))
KNOWN_SET = set(KNOWN)


def _tail(name: str) -> str:
    return name.split("oneplus_", 1)[-1]


def resolve(token: str):
    """把一个写法解析成唯一机型 id；歧义或解析不到返回 None。"""
    k = token.strip().lower().strip("`*_,.;:()（）")
    if not k:
        return None
    if k in KNOWN_SET:
        return k
    base = k if k.startswith("oneplus_") else "oneplus_" + k
    if base in KNOWN_SET:
        return base
    hits = [x for x in KNOWN if x.startswith(base + "_")]
    if len(hits) == 1:
        return hits[0]
    if len(hits) > 1:
        print("跳过有歧义的写法「%s」（可能是 %s，请写全名）" % (token, " / ".join(hits)), file=sys.stderr)
        return None
    flat = k.replace("_", "")
    hits = [
        x
        for x in KNOWN
        if _tail(x) == k
        or _tail(x).endswith("_" + k)
        or _tail(x).replace("_", "") == flat
        or _tail(x).replace("_", "").endswith(flat)
    ]
    if len(hits) == 1:
        return hits[0]
    if len(hits) > 1:
        print("跳过有歧义的写法「%s」（可能是 %s，请写全名）" % (token, " / ".join(hits)), file=sys.stderr)
    return None


def extract(body: str):
    picked = []
    for line in body.splitlines():
        m = re.match(r"\s*[-*]\s*\[[xX]\]\s*(.+)$", line)
        if not m:
            continue
        text = m.group(1)
        # 行里已经写了完整 id 就只认它（模板渲染出来的行都是这种，不会有多余告警）
        explicit = [x for x in re.findall(r"oneplus_[a-z0-9_]+", text) if x in KNOWN_SET]
        if explicit:
            for dev in explicit:
                if dev not in picked:
                    picked.append(dev)
            continue
        # 手打行：按简写解析，长度小于 2 的碎片（"5" 之类）直接跳过
        for tok in re.findall(r"[A-Za-z0-9_]+", text):
            if len(tok) < 2:
                continue
            dev = resolve(tok)
            if dev and dev not in picked:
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
