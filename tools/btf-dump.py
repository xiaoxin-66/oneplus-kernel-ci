#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""
btf-dump.py — 从原始 arm64 Image（boot.img 解出的内核）里定位并解析 BTF，
按关键字导出结构体布局、全局变量、函数原型，供逆向风驰/写补丁使用。

不依赖 bpftool / pahole / pyelftools，只用标准库。

用法:
  python3 tools/btf-dump.py --image /tmp/vmlinuz17 --grep hmbird
  python3 tools/btf-dump.py --image /tmp/vmlinuz17 --grep walt --grep scx --json out.json
  python3 tools/btf-dump.py --image /tmp/vmlinuz17 --type 'struct sched_ext_ops'
"""
import argparse, json, struct, sys

BTF_MAGIC = 0xEB9F

KIND = {0: "UNKN", 1: "INT", 2: "PTR", 3: "ARRAY", 4: "STRUCT", 5: "UNION",
        6: "ENUM", 7: "FWD", 8: "TYPEDEF", 9: "VOLATILE", 10: "CONST",
        11: "RESTRICT", 12: "FUNC", 13: "FUNC_PROTO", 14: "VAR", 15: "DATASEC",
        16: "FLOAT", 17: "DECL_TAG", 18: "TYPE_TAG", 19: "ENUM64"}

# 每种 kind 的额外负载字节数（vlen 为 0 时）
EXTRA = {1: 4, 2: 0, 3: 12, 4: 12, 5: 12, 6: 8, 7: 0, 8: 0, 9: 0, 10: 0,
         11: 0, 12: 0, 13: 8, 14: 4, 15: 12, 16: 0, 17: 4, 18: 0, 19: 12}


class BTF:
    def __init__(self, blob, base=0):
        self.blob = blob
        magic, ver, flags = struct.unpack_from("<HBB", blob, base)
        if magic != BTF_MAGIC:
            raise ValueError("bad BTF magic %#x at %#x" % (magic, base))
        self.ver = ver
        (self.hdr_len, self.type_off, self.type_len,
         self.str_off, self.str_len) = struct.unpack_from("<IIIII", blob, base + 4)
        self.base = base
        self.types_start = base + self.hdr_len + self.type_off
        self.strs = blob[base + self.hdr_len + self.str_off:
                         base + self.hdr_len + self.str_off + self.str_len]
        self.types = []          # 1-based list; index 0 is void
        self._parse()

    def s(self, off):
        if off >= len(self.strs):
            return "<bad:%d>" % off
        end = self.strs.find(b"\x00", off)
        if end < 0:
            end = len(self.strs)
        return self.strs[off:end].decode("utf-8", "replace")

    def _parse(self):
        p = self.types_start
        end = self.types_start + self.type_len
        self.types.append(dict(kind="VOID", name="void"))
        while p < end:
            name_off, info, size_or_type = struct.unpack_from("<III", self.blob, p)
            p += 12
            vlen = info & 0xFFFF
            kind = (info >> 24) & 0x1F
            kflag = (info >> 31) & 1
            t = dict(kind=KIND.get(kind, str(kind)), kind_id=kind,
                     name=self.s(name_off), size=size_or_type,
                     type=size_or_type, vlen=vlen, kflag=kflag, members=[],
                     params=[], linkage=None, secinfos=[])

            if kind == 1:  # INT
                t["int_data"] = struct.unpack_from("<I", self.blob, p)[0]
                p += 4
            elif kind == 3:  # ARRAY
                at, it, ne = struct.unpack_from("<III", self.blob, p)
                t["array"] = dict(type=at, index_type=it, nelems=ne)
                p += 12
            elif kind in (4, 5):  # STRUCT / UNION
                for _ in range(vlen):
                    mo, mt, mof = struct.unpack_from("<III", self.blob, p)
                    p += 12
                    if kflag:
                        bit_off = mof & 0xFFFFFF
                        bit_sz = mof >> 24
                    else:
                        bit_off, bit_sz = mof, 0
                    t["members"].append(dict(name=self.s(mo), type=mt,
                                             bit_off=bit_off, bit_size=bit_sz))
            elif kind == 6:  # ENUM
                for _ in range(vlen):
                    eo, ev = struct.unpack_from("<Ii", self.blob, p)
                    p += 8
                    t["members"].append(dict(name=self.s(eo), value=ev))
            elif kind == 13:  # FUNC_PROTO
                for _ in range(vlen):
                    po, pt = struct.unpack_from("<II", self.blob, p)
                    p += 8
                    t["params"].append(dict(name=self.s(po), type=pt))
            elif kind == 14:  # VAR
                t["linkage"] = struct.unpack_from("<I", self.blob, p)[0]
                p += 4
            elif kind == 15:  # DATASEC
                for _ in range(vlen):
                    st, so, ss = struct.unpack_from("<III", self.blob, p)
                    p += 12
                    t["secinfos"].append(dict(type=st, offset=so, size=ss))
            elif kind == 19:  # ENUM64
                for _ in range(vlen):
                    eo, lo, hi = struct.unpack_from("<III", self.blob, p)
                    p += 12
                    t["members"].append(dict(name=self.s(eo), value=(hi << 32) | lo))
            elif kind == 17:  # DECL_TAG
                p += 4
            elif kind in (2, 7, 8, 9, 10, 11, 12, 16, 18):
                pass
            else:
                raise ValueError("unknown BTF kind %d at type #%d" % (kind, len(self.types)))
            self.types.append(t)

    def tname(self, tid, depth=0):
        if tid == 0:
            return "void"
        if tid >= len(self.types) or depth > 12:
            return "t%d?" % tid
        t = self.types[tid]
        k = t["kind"]
        if k in ("PTR",):
            return self.tname(t["type"], depth + 1) + " *"
        if k in ("CONST", "VOLATILE", "RESTRICT", "TYPE_TAG"):
            return self.tname(t["type"], depth + 1)
        if k == "TYPEDEF":
            return t["name"] or self.tname(t["type"], depth + 1)
        if k == "ARRAY":
            a = t["array"]
            return "%s[%d]" % (self.tname(a["type"], depth + 1), a["nelems"])
        if k in ("STRUCT", "UNION"):
            return ("struct " if k == "STRUCT" else "union ") + (t["name"] or "<anon>")
        if k == "FUNC_PROTO":
            ret = self.tname(t["type"], depth + 1)
            args = ", ".join("%s %s" % (self.tname(pp["type"], depth + 1), pp["name"] or "_")
                             for pp in t["params"]) or "void"
            return "%s (%s)" % (ret, args)
        if k == "ENUM":
            return "enum " + (t["name"] or "<anon>")
        if k in ("INT", "FLOAT", "FWD", "ENUM64"):
            return t["name"] or k.lower()
        return t["name"] or k

    def dump_struct(self, tid):
        t = self.types[tid]
        lines = ["%s %s {   /* size %d, %d members */"
                 % (t["kind"].lower(), t["name"] or "<anon>", t["size"], len(t["members"]))]
        for m in t["members"]:
            lines.append("    +%-5d %-32s %s%s"
                         % (m["bit_off"] // 8, m["name"] or "<pad>",
                            self.tname(m["type"]),
                            (" : %d bits" % m["bit_size"]) if m["bit_size"] else ""))
        lines.append("};")
        return "\n".join(lines)


def find_btf_candidates(d):
    cands = []
    pos = 0
    while True:
        i = d.find(b"\x9f\xeb", pos)
        if i < 0:
            break
        pos = i + 1
        try:
            b = BTF(d, i)
            if 0 < b.type_len < 64 << 20 and 0 < b.str_len < 32 << 20 \
                    and b.hdr_len in (24, 28, 32):
                cands.append(b)
        except Exception:
            continue
    return cands


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--image", required=True)
    ap.add_argument("--grep", action="append", default=[])
    ap.add_argument("--type", action="append", default=[])
    ap.add_argument("--json")
    ap.add_argument("--max-members", type=int, default=0)
    ap.add_argument("--only", choices=["var", "func", "struct", "typedef", "enum", "datasec"],
                    help="只输出某类")
    args = ap.parse_args()

    d = open(args.image, "rb").read()
    cands = find_btf_candidates(d)
    if not cands:
        raise SystemExit("no valid BTF found in %s" % args.image)
    cands.sort(key=lambda b: -b.type_len)
    b = cands[0]
    print("# BTF @ %#x  ver=%d  types=%d  strtab=%d bytes  (candidates=%d)"
          % (b.base, b.ver, len(b.types) - 1, b.str_len, len(cands)))

    kws = [k.lower() for k in args.grep]
    out = {"btf_offset": b.base, "n_types": len(b.types) - 1, "hits": {}}

    def match(name):
        n = (name or "").lower()
        return any(k in n for k in kws)

    if kws:
        buckets = {"var": [], "func": [], "struct": [], "typedef": [],
                   "enum": [], "datasec": []}
        for tid, t in enumerate(b.types):
            k = t["kind"]
            if k == "VAR" and match(t["name"]):
                buckets["var"].append(tid)
            elif k == "FUNC" and match(t["name"]):
                buckets["func"].append(tid)
            elif k in ("STRUCT", "UNION") and match(t["name"]):
                buckets["struct"].append(tid)
            elif k == "TYPEDEF" and match(t["name"]):
                buckets["typedef"].append(tid)
            elif k in ("ENUM", "ENUM64") and match(t["name"]):
                buckets["enum"].append(tid)
            elif k == "DATASEC" and match(t["name"]):
                buckets["datasec"].append(tid)

        for sec in ("var", "func", "typedef", "enum", "struct", "datasec"):
            if args.only and args.only != sec:
                continue
            ids = buckets[sec]
            if not ids:
                continue
            print("\n## %s (%d)" % (sec.upper(), len(ids)))
            for tid in ids:
                t = b.types[tid]
                if sec == "var":
                    link = {0: "static", 1: "global", 2: "extern"}.get(t["linkage"], "?")
                    print("  #%-6d VAR  %-36s type=%s  size=%d  linkage=%s"
                          % (tid, t["name"], b.tname(t["type"]), t["size"], link))
                    out["hits"].setdefault("var", []).append(
                        dict(id=tid, name=t["name"], type=b.tname(t["type"]),
                             size=t["size"], linkage=link))
                elif sec == "func":
                    proto = ""
                    link = ""
                    pt = b.types[t["type"]] if t["type"] < len(b.types) else None
                    if pt and pt["kind"] == "FUNC_PROTO":
                        proto = b.tname(t["type"])
                    if t.get("linkage") is not None:
                        link = {0: "static", 1: "global", 2: "extern"}.get(t["linkage"], "")
                    print("  #%-6d FUNC %-36s %s" % (tid, t["name"], proto))
                    out["hits"].setdefault("func", []).append(
                        dict(id=tid, name=t["name"], proto=proto))
                elif sec == "typedef":
                    print("  #%-6d TYPEDEF %-32s -> %s" % (tid, t["name"], b.tname(t["type"])))
                    out["hits"].setdefault("typedef", []).append(
                        dict(id=tid, name=t["name"], target=b.tname(t["type"])))
                elif sec == "enum":
                    print("  #%-6d %s %s (%d values)" % (tid, t["kind"], t["name"], len(t["members"])))
                    out["hits"].setdefault("enum", []).append(
                        dict(id=tid, name=t["name"], n=len(t["members"]),
                             members=[m["name"] for m in t["members"]]))
                elif sec == "struct":
                    body = b.dump_struct(tid)
                    if args.max_members:
                        ls = body.splitlines()
                        body = "\n".join(ls[:args.max_members + 2] + ["    ..."])
                    print("\n" + body)
                    out["hits"].setdefault("struct", []).append(
                        dict(id=tid, name=t["name"], size=t["size"],
                             members=[dict(name=m["name"], type=b.tname(m["type"]),
                                           bit_off=m["bit_off"])
                                      for m in t["members"]]))
                elif sec == "datasec":
                    print("  #%-6d DATASEC %-28s %d vars" % (tid, t["name"], len(t["secinfos"])))

    for spec in args.type:
        target = spec.strip()
        found = False
        for tid, t in enumerate(b.types):
            full = "%s %s" % (t["kind"].lower(), t["name"])
            if t["name"] == target or full == target:
                print("\n" + b.dump_struct(tid))
                found = True
        if not found:
            print("!! not found: %s" % target)

    if args.json:
        json.dump(out, open(args.json, "w"), ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
