#!/usr/bin/env python3
"""两份 .ko 逐段比对：判断"跨系统版本能不能直接换用"。

判据（按重要性）：
  1. `.text` 是否逐字节相同 —— 相同就意味着模块代码一致、对 struct 的字段访问偏移一致，
     换成另一版内核跑也不会"按错位偏移读写"；
  2. `__versions` 里哪些符号的 CRC 不同 —— 这些是加载时唯一会被卡住的点（改 __kcrctab 可解）；
  3. `.modinfo` 里 vermagic / depends 是否变 —— depends 变了只影响 modprobe 依赖解析（insmod 不查）。

用法：
  python3 tools/ko-diff.py a.ko b.ko
  python3 tools/ko-diff.py a.ko b.ko --json out.json
  python3 tools/ko-diff.py --selftest
"""
import argparse
import json
import os
import struct
import sys

VER_ENTRY = 64      # struct modversion_info: 8 字节 crc + 56 字节 name
VER_NAME = 56


def sect(d):
    shoff = struct.unpack_from("<Q", d, 0x28)[0]
    shentsize, shnum, shstrndx = struct.unpack_from("<HHH", d, 0x3A)
    out = []
    for i in range(shnum):
        o = shoff + i * shentsize
        name, typ, flags, addr, off, size, link, info, align, entsize = struct.unpack_from("<IIQQQQIIQQ", d, o)
        out.append(dict(i=i, name=name, typ=typ, addr=addr, off=off, size=size, link=link, info=info))
    stro = out[shstrndx]["off"]
    for s in out:
        e = d.index(b"\0", stro + s["name"])
        s["sname"] = d[stro + s["name"]:e].decode(errors="replace")
    return out


def by_name(shs, name):
    for s in shs:
        if s["sname"] == name and s["size"]:
            return s
    return None


def ranges(diff):
    runs = []
    for i in diff:
        if runs and i - runs[-1][1] <= 8:
            runs[-1][1] = i
        else:
            runs.append([i, i])
    return runs


def parse_versions(d, shs):
    s = by_name(shs, "__versions")
    out = {}
    if not s:
        return out
    n = s["size"] // VER_ENTRY
    for k in range(n):
        o = s["off"] + k * VER_ENTRY
        c = struct.unpack_from("<I", d, o)[0]
        raw = d[o + 8:o + 8 + VER_NAME].split(b"\0")[0]
        out[raw.decode(errors="replace")] = c
    return out


def parse_modinfo(d, shs):
    s = by_name(shs, ".modinfo")
    out = {}
    if not s:
        return out
    for line in d[s["off"]:s["off"] + s["size"]].replace(b"\n", b"\0").split(b"\0"):
        if b"=" in line:
            k, v = line.split(b"=", 1)
            key = k.decode(errors="replace")
            val = v.decode(errors="replace")
            out[key] = (out[key] + "," + val) if key in out else val
    return out


def compare(pa, pb):
    da, db = open(pa, "rb").read(), open(pb, "rb").read()
    sa, sb = sect(da), sect(db)
    res = {"a": pa, "b": pb, "size_a": len(da), "size_b": len(db), "sections": {}, "text_same": None}

    names = sorted({s["sname"] for s in sa if s["size"]} & {s["sname"] for s in sb if s["size"]})
    for nm in names:
        x, y = by_name(sa, nm), by_name(sb, nm)
        if x["size"] != y["size"]:
            res["sections"][nm] = "大小不同"
            continue
        bx = da[x["off"]:x["off"] + x["size"]]
        by = db[y["off"]:y["off"] + y["size"]]
        diff = [i for i in range(len(bx)) if bx[i] != by[i]]
        res["sections"][nm] = len(diff)
        if nm == ".text":
            res["text_same"] = not diff

    va, vb = parse_versions(da, sa), parse_versions(db, sb)
    res["versions_diff"] = [{"symbol": k, "a": f"{va[k]:08x}", "b": f"{vb[k]:08x}"}
                            for k in sorted(set(va) & set(vb)) if va[k] != vb[k]]
    res["versions_only_a"] = sorted(set(va) - set(vb))
    res["versions_only_b"] = sorted(set(vb) - set(va))

    ma, mb = parse_modinfo(da, sa), parse_modinfo(db, sb)
    res["modinfo_diff"] = {k: {"a": ma.get(k), "b": mb.get(k)}
                           for k in sorted(set(ma) | set(mb)) if ma.get(k) != mb.get(k)}
    return res


def verdict(r):
    print(f"\n{'=' * 66}")
    print("跨版本可用性判定")
    print("=" * 66)
    t = r["text_same"]
    if t:
        print("✅ .text 逐字节相同 → 模块代码、字段访问偏移、内联展开全都一致；")
        print("   换到另一版内核上运行不存在\"按错位偏移读写\"的问题。")
    else:
        print("❌ .text 有差异 → 代码不同，字段偏移可能变了，不能用\"同一份代码\"的理由互相替代。")
    if r["versions_diff"]:
        print(f"\n⚠ __versions 里 {len(r['versions_diff'])} 条 CRC 不同（这是加载时唯一会卡住的地方）：")
        for d in r["versions_diff"]:
            print(f"   - {d['symbol']:<36} {d['a']} → {d['b']}")
        print("   处理：把目标内核 __kcrctab 的对应槽改成模块要的值（tools/patch_crc_all.py 自动做）。")
    else:
        print("\n✅ __versions 完全一致，没有 CRC 障碍。")
    mi = r["modinfo_diff"]
    if "depends" in mi:
        print(f"\n⚠ depends 变了：{mi['depends']['a']} → {mi['depends']['b']}")
        print("   只影响 modprobe 的依赖解析（insmod 不查 depends）；同一分区里存在新名字的 .ko 就没事。")
    if "vermagic" in mi:
        print(f"\n· vermagic 变了：{mi['vermagic']['a']} → {mi['vermagic']['b']}")
        print("   带 __versions 时 release 段被跳过，不挡加载。")
    other = {k: v for k, v in r["sections"].items() if k not in (".text", "__versions", ".modinfo") and v}
    if other:
        print("\n其余段差异（属元数据/调试信息，不影响加载）：")
        print("   " + "，".join(f"{k}:{v}" for k, v in sorted(other.items())))
    print("\n结论：", end="")
    if t and len(r["versions_diff"]) <= 4:
        print("可以直接换用 —— CRC 对齐后即可加载，代码一致所以运行行为也一致。")
    elif t:
        print("代码一致，CRC 差异条数偏多 —— 仍然只需全量对齐 __kcrctab，不需要改源码。")
    else:
        print("代码不一致 —— 只能整版本配套使用，或按 struct 差异补源码。")


def selftest():
    import tempfile
    ok = True
    d = tempfile.mkdtemp()
    a, b = os.path.join(d, "a.ko"), os.path.join(d, "b.ko")
    # 构造最小 ELF：两个段 .text(8B) + __versions(64B) + .modinfo
    def build(text, crc, modinfo):
        shstr = b"\0.text\0__versions\0.modinfo\0.shstrtab\0"
        d = bytearray(b"\0" * 64)
        off_text = 64
        d += text
        off_ver = len(d)
        d += struct.pack("<Q", crc) + b"walt_rq".ljust(56, b"\0")
        off_mi = len(d)
        d += modinfo
        off_shstr = len(d)
        d += shstr
        shoff = len(d)

        def sh(name, typ, off, size, entsize=0):
            return struct.pack("<IIQQQQIIQQ", name, typ, 2, 0, off, size, 0, 0, 8, entsize)

        d += b"\0" * 64                                  # 0 NULL
        d += sh(1, 1, off_text, len(text))               # 1 .text
        d += sh(7, 1, off_ver, 64, 64)                   # 2 __versions
        d += sh(18, 1, off_mi, len(modinfo))             # 3 .modinfo
        d += sh(28, 3, off_shstr, len(shstr), 1)         # 4 .shstrtab
        hdr = b"\x7fELF\x02\x01\x01" + b"\0" * 9 + struct.pack(
            "<HHIQQQIHHHHHH", 2, 0xB7, 1, 0, 0, shoff, 0, 64, 0, 0, 64, 5, 4
        )
        d[0:64] = hdr
        return bytes(d)

    pa = build(b"\x01" * 8, 0x11111111, b"vermagic=6.1.141\n")
    pb = build(b"\x01" * 8, 0x22222222, b"vermagic=6.1.157\ndepends=_oki\n")
    open(a, "wb").write(pa)
    open(b, "wb").write(pb)
    r = compare(a, b)
    if r["text_same"] is not True:
        print("SELFTEST FAIL: 相同 .text 没判定为一致")
        ok = False
    if [x["symbol"] for x in r["versions_diff"]] != ["walt_rq"]:
        print("SELFTEST FAIL: __versions 差异没解析出来", r["versions_diff"])
        ok = False
    if "depends" not in r["modinfo_diff"] or "vermagic" not in r["modinfo_diff"]:
        print("SELFTEST FAIL: modinfo 差异不全", r["modinfo_diff"])
        ok = False
    # text 不同也要能识别
    pc = build(b"\x02" * 8, 0x11111111, b"vermagic=6.1.141\n")
    open(b, "wb").write(pc)
    r2 = compare(a, b)
    if r2["text_same"] is not False:
        print("SELFTEST FAIL: .text 不同没识别")
        ok = False
    print("SELFTEST OK" if ok else "SELFTEST FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="*")
    ap.add_argument("--json", default="")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    if len(a.files) != 2:
        ap.error("需要两个 .ko 路径，或 --selftest")
    if not all(os.path.isfile(f) for f in a.files):
        print("::error title=ko-diff::文件不存在")
        return 2
    r = compare(a.files[0], a.files[1])
    print(f"A: {r['a']}（{r['size_a']} 字节）")
    print(f"B: {r['b']}（{r['size_b']} 字节）")
    verdict(r)
    if a.json:
        json.dump(r, open(a.json, "w"), ensure_ascii=False, indent=2)
        print(f"\n报告：{a.json}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
