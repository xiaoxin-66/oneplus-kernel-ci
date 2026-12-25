#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""
ko-proc-dump.py — 逆向 oplus_bsp_sched_ext.ko 一类 AArch64 可重定位内核模块，
还原 proc_create_data / proc_mkdir 注册的 /proc 节点、proc_ops 与 write handler，
并摘要 write handler 内的字符串引用、函数调用与立即数校验。

只依赖 Python 标准库；反汇编可选 capstone（没有时只输出重定位级信息）。

用法:
  python3 tools/ko-proc-dump.py --ko vendor-modules/profiles/6.1.157/oplus_bsp_sched_ext.ko
  python3 tools/ko-proc-dump.py --ko x.ko --json /tmp/proc.json --md /tmp/proc.md
"""
import argparse, json, struct, sys

SHT_RELA = 4
SHN_UNDEF = 0
SHF_EXECINSTR = 0x4
R_AARCH64_JUMP26 = 282
R_AARCH64_CALL26 = 283
R_AARCH64_ADR_PREL_PG_HI21 = 275
R_AARCH64_ADD_ABS_LO12_NC = 277
R_AARCH64_LDST64_ABS_LO12_NC = 288
R_AARCH64_ABS64 = 257

# struct proc_ops 字段偏移（厂商 6.1.157 头文件：read 后含 proc_read_iter）
PROC_OPS_FIELDS = {
    0x00: "proc_flags", 0x08: "proc_open", 0x10: "proc_read",
    0x18: "proc_read_iter", 0x20: "proc_write", 0x28: "proc_lseek",
    0x30: "proc_release", 0x38: "proc_poll", 0x40: "proc_ioctl",
    0x48: "proc_compat_ioctl", 0x50: "proc_mmap",
    0x58: "proc_get_unmapped_area",
}
R_AARCH64_LD64_GOT_LO12_NC = 286
R_AARCH64_LDST64_ABS_LO12_NC = 288


class ELF:
    def __init__(self, path):
        self.path = path
        self.data = open(path, "rb").read()
        d = self.data
        if d[:4] != b"\x7fELF" or d[4] != 2 or d[18] != 0xB7:
            raise SystemExit("not a 64-bit little-endian AArch64 ELF: %s" % path)
        (self.e_shoff,) = struct.unpack_from("<Q", d, 0x28)
        (self.e_shentsize, self.e_shnum, self.e_shstrndx) = struct.unpack_from("<HHH", d, 0x3A)
        self.secs = []
        for i in range(self.e_shnum):
            off = self.e_shoff + i * self.e_shentsize
            name, typ, flags, addr, offset, size, link, info, align, entsize = \
                struct.unpack_from("<IIQQQQIIQQ", d, off)
            self.secs.append(dict(name_off=name, type=typ, flags=flags, addr=addr,
                                  off=offset, size=size, link=link, info=info,
                                  align=align, entsize=entsize, idx=i))
        shstr = self.secs[self.e_shstrndx]
        self.shstr = self.sec_bytes(shstr)
        for s in self.secs:
            s["name"] = self.cstr(self.shstr, s["name_off"])
        self.syms = []
        self._parse_symtab()
        self.relas = {}
        self._parse_relas()
        self.strings = {}
        self._index_strings()

    def sec_bytes(self, s):
        return self.data[s["off"]:s["off"] + s["size"]]

    def cstr(self, buf, off):
        end = buf.find(b"\x00", off)
        if end < 0:
            end = len(buf)
        return buf[off:end].decode("utf-8", "replace")

    def _parse_symtab(self):
        for s in self.secs:
            if s["type"] == 2:
                strsec = self.secs[s["link"]]
                strbuf = self.sec_bytes(strsec)
                buf = self.sec_bytes(s)
                for o in range(0, len(buf), 24):
                    st_name, st_info, st_other, st_shndx, st_value, st_size = \
                        struct.unpack_from("<IBBHQQ", buf, o)
                    name = self.cstr(strbuf, st_name) if st_name else ""
                    self.syms.append(dict(name=name, info=st_info, shndx=st_shndx,
                                          value=st_value, size=st_size, idx=len(self.syms)))

    def _parse_relas(self):
        for s in self.secs:
            if s["type"] != SHT_RELA:
                continue
            target = s["info"]
            buf = self.sec_bytes(s)
            lst = []
            for o in range(0, len(buf), 24):
                r_offset, r_info, r_addend = struct.unpack_from("<QQq", buf, o)
                lst.append(dict(offset=r_offset, sym=r_info >> 32,
                                type=r_info & 0xFFFFFFFF, addend=r_addend))
            self.relas.setdefault(target, []).extend(lst)
        for k in self.relas:
            self.relas[k].sort(key=lambda r: r["offset"])

    def _index_strings(self):
        for si, s in enumerate(self.secs):
            if s["name"] not in (".rodata", ".rodata.str1.1", ".data..ro_after_init"):
                continue
            buf = self.sec_bytes(s)
            arr, i = [], 0
            while i < len(buf):
                if 32 <= buf[i] < 127:
                    j = i
                    while j < len(buf) and buf[j] != 0:
                        j += 1
                    if j - i >= 1 and j < len(buf):
                        arr.append((i, buf[i:j].decode("utf-8", "replace")))
                    i = j + 1
                else:
                    i += 1
            self.strings[si] = arr

    def read_cstring_addr(self, si, addr):
        s = self.secs[si]
        off = addr - s["addr"]
        buf = self.sec_bytes(s)
        if 0 <= off < len(buf):
            end = buf.find(b"\x00", off)
            if end > off:
                return buf[off:end].decode("utf-8", "replace")
        return None

    def resolve(self, sym_idx, addend):
        if sym_idx >= len(self.syms):
            return ("?", "sym%d+%#x" % (sym_idx, addend))
        sy = self.syms[sym_idx]
        if sy["shndx"] == SHN_UNDEF:
            return ("undef", sy["name"] or ("sym%d" % sym_idx))
        target = sy["value"] + addend
        si = sy["shndx"] if sy["shndx"] < len(self.secs) else None
        if si is not None and si in self.strings:
            for start, text in self.strings[si]:
                if start <= target < start + len(text) + 1:
                    return ("string", text)
        best = None
        if si is not None:
            for o in self.syms:
                if o["shndx"] == si and o["value"] <= target and o["name"] \
                        and not o["name"].startswith("$"):
                    if best is None or o["value"] > best["value"]:
                        best = o
        if best and target - best["value"] < max(best["size"] or 1, 1):
            return ("sym", "%s+%#x" % (best["name"], target - best["value"]))
        sname = self.secs[si]["name"] if si is not None else "?"
        return ("addr", "%s+%#x" % (sname, target))

    def func_by_name(self, name):
        for sy in self.syms:
            if sy["name"] == name and (sy["info"] & 0xF) == 2 and sy["shndx"] != SHN_UNDEF:
                return sy
        return None

    def parse_ops_struct(self, sym_name):
        sy = next((o for o in self.syms if o["name"] == sym_name), None)
        if sy is None or sy["shndx"] == SHN_UNDEF:
            return None
        si, base = sy["shndx"], sy["value"]
        end = base + (sy["size"] or 0x60)
        fields = {}
        for r in self.relas.get(si, []):
            if r["type"] == R_AARCH64_ABS64 and base <= r["offset"] < end:
                _, text = self.resolve(r["sym"], r["addend"])
                fields[r["offset"] - base] = text
        return fields


def build_disasm(elf):
    """Return dict (sec_idx, sym_idx) -> (sym, insns), one entry per FUNC symbol."""
    try:
        from capstone import Cs, CS_ARCH_ARM64, CS_MODE_LITTLE_ENDIAN
    except ImportError:
        return None
    md = Cs(CS_ARCH_ARM64, CS_MODE_LITTLE_ENDIAN)
    md.skipdata = True
    out = {}
    for si, s in enumerate(elf.secs):
        if not (s["flags"] & SHF_EXECINSTR):
            continue
        code = elf.sec_bytes(s)
        for sy in elf.syms:
            if sy["shndx"] != si or (sy["info"] & 0xF) != 2 or sy["size"] <= 0 or not sy["name"]:
                continue
            fcode = code[sy["value"]:sy["value"] + sy["size"]]
            insns = list(md.disasm(fcode, s["addr"] + sy["value"]))
            out[(si, sy["idx"])] = (sy, insns)
    return out


def _norm_reg(r):
    r = r.strip()
    if r == "wzr":
        return "xzr"
    if len(r) >= 2 and r[0] == "w" and r[1:].isdigit():
        return "x" + r[1:]
    return r


def _val_text(elf, v, memvars, depth=0):
    if v is None or depth > 4:
        return None
    kind = v[0]
    if kind == "rela" and v[1] is not None:
        k, t = elf.resolve(v[1]["sym"], v[1]["addend"])
        return {"kind": k, "text": t}
    if kind == "int":
        return {"kind": "int", "text": v[1]}
    if kind == "reg":
        return _val_text(elf, v[1], memvars, depth + 1)
    if kind == "mem":
        name = v[1]
        if name in memvars:
            return _val_text(elf, memvars[name], memvars, depth + 1)
        return {"kind": "mem", "text": "<mem:%s>" % name}
    return None


def _track_and_collect(elf, dis, wanted):
    sites = []
    for (si, syi), (sy, insns) in dis.items():
        sec = elf.secs[si]
        relmap = {}
        for r in elf.relas.get(si, []):
            relmap.setdefault(r["offset"], []).append(r)
        regs = {}
        memvars = {}   # named local variable -> stored register value (best effort)
        pending_mkdir = None
        for ins in insns:
            off = ins.address - sec["addr"]
            rs = relmap.get(off, [])
            m, ops = ins.mnemonic, ins.op_str
            if m == "adrp":
                rd = _norm_reg(ops.split(",")[0])
                r = next((x for x in rs if x["type"] == R_AARCH64_ADR_PREL_PG_HI21), None)
                regs[rd] = ("rela", r) if r else ("raw", ops)
            elif m == "add" and "," in ops:
                parts = [p.strip() for p in ops.split(",")]
                if len(parts) == 3:
                    rd, rn = _norm_reg(parts[0]), _norm_reg(parts[1])
                    r = next((x for x in rs if x["type"] == R_AARCH64_ADD_ABS_LO12_NC), None)
                    if r:
                        regs[rd] = ("rela", r)
                    elif rn in regs and regs[rn][0] == "rela":
                        regs[rd] = regs[rn]
            elif m == "ldr" and "," in ops:
                parts = [p.strip() for p in ops.split(",", 1)]
                rt = _norm_reg(parts[0])
                r = next((x for x in rs if x["type"] in
                          (R_AARCH64_LD64_GOT_LO12_NC, R_AARCH64_LDST64_ABS_LO12_NC)), None)
                if r:
                    _, t = elf.resolve(r["sym"], r["addend"])
                    if r["type"] == R_AARCH64_LD64_GOT_LO12_NC:
                        # GOT load yields the addressed symbol itself (imported var/func)
                        regs[rt] = ("rela", r)
                    else:
                        regs[rt] = ("mem", t.split("+")[0])
                else:
                    # ldr rt, [rn] with tracked address register
                    inner = _norm_reg(ops[ops.find("[") + 1:ops.find("]")].split(",")[0])
                    pv = regs.get(inner)
                    if pv and pv[0] == "rela" and pv[1] is not None:
                        _, t = elf.resolve(pv[1]["sym"], pv[1]["addend"])
                        regs[rt] = ("mem", t.split("+")[0])
            elif m == "str" and "," in ops:
                # str rt, [rn] — track stores into named locals
                try:
                    rt = _norm_reg(ops.split(",")[0])
                    inner = _norm_reg(ops[ops.find("[") + 1:ops.find("]")].split(",")[0])
                    pv = regs.get(inner)
                    if pv and pv[0] == "rela" and pv[1] is not None:
                        _, t = elf.resolve(pv[1]["sym"], pv[1]["addend"])
                        memvars[t.split("+")[0]] = regs.get(rt)
                    # capture proc_mkdir() return stored to a named dir variable
                    if pending_mkdir is not None and rt == "x0":
                        rr = next((x for x in rs if x["type"] in
                                   (R_AARCH64_LDST64_ABS_LO12_NC, R_AARCH64_ABS64,
                                    R_AARCH64_ADD_ABS_LO12_NC)), None)
                        if rr is None and pv and pv[0] == "rela":
                            rr = pv[1]
                        if rr is not None:
                            _, st = elf.resolve(rr["sym"], rr["addend"])
                            pending_mkdir["store"] = st.split("+")[0]
                            pending_mkdir = None
                except Exception:
                    pass
            elif m == "mov" and "," in ops:
                parts = [p.strip() for p in ops.split(",")]
                if len(parts) == 2:
                    rd, src = _norm_reg(parts[0]), _norm_reg(parts[1])
                    if src.startswith("#"):
                        try:
                            regs[rd] = ("int", int(src.lstrip("#"), 0))
                        except ValueError:
                            pass
                    elif src in regs:
                        regs[rd] = ("reg", regs[src])
            elif m in ("movz",) and "," in ops:
                parts = [p.strip() for p in ops.split(",")]
                if len(parts) == 2 and parts[1].startswith("#"):
                    try:
                        regs[_norm_reg(parts[0])] = ("int", int(parts[1].lstrip("#"), 0))
                    except ValueError:
                        pass
            elif m == "bl":
                target = None
                for r in rs:
                    if r["type"] in (R_AARCH64_CALL26, R_AARCH64_JUMP26):
                        _, target = elf.resolve(r["sym"], r["addend"])
                if target in wanted:
                    snap = {}
                    for i in range(5):
                        snap["x%d" % i] = _val_text(elf, regs.get("x%d" % i), memvars)
                    site = dict(func=sy["name"], off=off, target=target,
                                args=snap, store=None)
                    sites.append(site)
                    if target == "proc_mkdir":
                        pending_mkdir = site
    return sites


def summarize_func(elf, dis, func):
    if func is None:
        return None
    entry = None
    for (si, syi), (sy, insns) in dis.items():
        if sy["idx"] == func["idx"]:
            entry = (si, sy, insns)
            break
    if entry is None:
        return None
    si, sy, insns = entry
    sec = elf.secs[si]
    relmap = {}
    for r in elf.relas.get(si, []):
        relmap.setdefault(r["offset"], []).append(r)
    calls, strings, imms = [], [], []
    for ins in insns:
        off = ins.address - sec["addr"]
        for r in relmap.get(off, []):
            if r["type"] in (R_AARCH64_CALL26, R_AARCH64_JUMP26):
                _, nm = elf.resolve(r["sym"], r["addend"])
                if nm not in calls:
                    calls.append(nm)
            elif r["type"] in (R_AARCH64_ADR_PREL_PG_HI21, R_AARCH64_ADD_ABS_LO12_NC,
                               R_AARCH64_LDST64_ABS_LO12_NC):
                kind, txt = elf.resolve(r["sym"], r["addend"])
                if kind == "string" and txt not in strings:
                    strings.append(txt)
        if ins.mnemonic in ("cmp", "sub", "subs", "mov", "movz") and "#" in ins.op_str:
            for tok in ins.op_str.split("#")[1:]:
                try:
                    v = int(tok.strip().rstrip(","), 0)
                    if v not in imms:
                        imms.append(v)
                except ValueError:
                    pass
    return dict(calls=calls, strings=strings, immediates=sorted(imms))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ko", required=True)
    ap.add_argument("--json")
    ap.add_argument("--md")
    args = ap.parse_args()

    elf = ELF(args.ko)
    dis = build_disasm(elf) or {}
    sites = _track_and_collect(elf, dis, {"proc_create_data", "proc_mkdir"}) if dis else []

    nodes, dirs = [], []
    for st in sites:
        a = st["args"]
        if st["target"] == "proc_mkdir":
            dirs.append(dict(func=st["func"], name=(a.get("x0") or {}).get("text"),
                             parent=(a.get("x1") or {}).get("text")))
            continue
        name = (a.get("x0") or {}).get("text")
        mode = (a.get("x1") or {}).get("text")
        parent = (a.get("x2") or {}).get("text")
        ops = (a.get("x3") or {}).get("text")
        data = (a.get("x4") or {}).get("text")
        ops_name = ops.split("+")[0] if ops else None
        ops_fields = elf.parse_ops_struct(ops_name) if ops_name else None
        write_sym = None
        if ops_fields:
            w = ops_fields.get(0x20) or ops_fields.get(0x18)
            if w:
                write_sym = w.split("+")[0]
            else:
                for off, fn in ops_fields.items():
                    base = fn.split("+")[0]
                    if base.endswith("_write") and base != "seq_write":
                        write_sym = base
                        break
        hfunc = elf.func_by_name(write_sym) if write_sym else None
        summary = summarize_func(elf, dis, hfunc) if hfunc else None
        nodes.append(dict(func=st["func"], name=name, mode=mode, parent=parent,
                          ops=ops, data=data, ops_fields=ops_fields,
                          write=write_sym, handler_summary=summary))

    report = dict(ko=args.ko, n_syms=len(elf.syms), n_funcs=len(dis),
                  dirs=dirs, nodes=nodes)
    if args.json:
        json.dump(report, open(args.json, "w"), ensure_ascii=False, indent=2)

    lines = ["# ko-proc-dump: %s" % args.ko, "",
             "符号 %d；函数 %d；proc_mkdir %d；proc_create_data %d"
             % (len(elf.syms), len(dis), len(dirs), len(nodes)), ""]
    lines.append("## 目录 (proc_mkdir)")
    for d in dirs:
        lines.append("- `%s` parent=%s (in %s)" % (d["name"], d["parent"], d["func"]))
    lines.append("")
    lines.append("## 节点 (proc_create_data)")
    for n in nodes:
        lines += ["", "### `%s`" % n["name"],
                  "- mode=%s parent=%s data=`%s` ops=`%s` write=`%s`"
                  % (n["mode"], n["parent"], n["data"], n["ops"], n["write"])]
        if n["ops_fields"]:
            for off, fn in sorted(n["ops_fields"].items()):
                lines.append("  - %s = `%s`" % (PROC_OPS_FIELDS.get(off, "off%#x" % off), fn))
        hs = n["handler_summary"]
        if hs:
            if hs["strings"]:
                lines.append("- 字符串:")
                lines += ["    - %r" % s for s in hs["strings"]]
            if hs["calls"]:
                lines.append("- 调用: `%s`" % "`, `".join(hs["calls"]))
            if hs["immediates"]:
                lines.append("- 立即数: %s" % hs["immediates"])
    md = "\n".join(lines)
    if args.md:
        open(args.md, "w").write(md + "\n")
    print(md)


if __name__ == "__main__":
    main()
