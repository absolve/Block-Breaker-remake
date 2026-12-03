#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
dingoo_app.py —— 丁果 A320 原生 .app (CCDL 容器) 解析 / 解包工具

用法:
    python dingoo_app.py info   "oldgame/Block Breaker (English).app"
    python dingoo_app.py unpack "oldgame/Block Breaker (English).app" -o extracted

容器结构 (逆向结果, 小端):
    0x00  char  magic[4]      "CCDL"
    0x04  u32   version
    0x08  u32   flags
    0x0C  u32   section_count
    0x20  sect[section_count], 每项 0x20 字节:
              char name[4]    "IMPT" 导入表 / "EXPT" 导出表 / "RAWD" 代码+数据
              u32  type
              u32  offset    (文件内偏移)
              u32  size
              ...             (其余字段未使用)
    RAWD 段即整块被载入内存的 MIPS32 小端镜像, 载入基址 0x80A00000, 入口 0x80A00310
    (导出表里可见 getext / AppMain, 对应 0x80A003F4 / 0x80A0040C)。

    .app 文件尾部 (RAWD 之后) 是若干 "pak" 资源包, 按 0x10000 对齐摆放, 每个包:
        u16  count
        count × { char name[0x20]; u32 offset }    offset 相对本包起点
        文件数据区 (紧跟在表后面)

本模块既能当命令行用, 也能被其它脚本 import:
    from dingoo_app import DingooApp
    app = DingooApp.load(path)
    app.code          # bytes, MIPS 镜像
    app.base          # 0x80A00000
    for pak in app.paks:
        for e in pak.entries:  # e.name / e.offset / e.size / e.data
            ...
"""

import argparse
import json
import os
import re
import struct
import sys

BASE_ADDR = 0x80A00000
SECTION_DIR = 0x20
SECTION_SIZE = 0x20
PAK_ENTRY_SIZE = 0x24
NAME_LEN = 0x20


def u16(b, o):
    return struct.unpack_from('<H', b, o)[0]


def u32(b, o):
    return struct.unpack_from('<I', b, o)[0]


class Section:
    def __init__(self, name, type_, offset, size):
        self.name = name
        self.type = type_
        self.offset = offset
        self.size = size

    def __repr__(self):
        return '<Section %s off=0x%x size=0x%x>' % (self.name, self.offset, self.size)


class Entry:
    def __init__(self, name, offset, size, data, size_estimated=False):
        self.name = name
        self.offset = offset
        self.size = size
        self.data = data
        self.size_estimated = size_estimated

    def __repr__(self):
        return '<Entry %s off=0x%x size=0x%x%s>' % (
            self.name, self.offset, self.size, ' est' if self.size_estimated else '')


class Pak:
    def __init__(self, base, entries):
        self.base = base
        self.entries = entries

    def get(self, name):
        for e in self.entries:
            if e.name == name:
                return e
        return None

    def __repr__(self):
        return '<Pak @0x%x: %d files>' % (self.base, len(self.entries))


class DingooApp:
    def __init__(self, path, data):
        self.path = path
        self.data = data
        self.magic = data[0:4]
        self.version = u32(data, 0x04)
        self.flags = u32(data, 0x08)
        self.section_count = u32(data, 0x0C)
        self.sections = []
        for i in range(min(self.section_count, 8)):
            off = SECTION_DIR + i * SECTION_SIZE
            name = data[off:off + 4].decode('latin1')
            if not name.isprintable():
                continue
            self.sections.append(Section(name, u32(data, off + 4), u32(data, off + 8), u32(data, off + 12)))

        raw = next((s for s in self.sections if s.name == 'RAWD'), None)
        if raw is None:
            raise ValueError('找不到 RAWD 段, 可能不是丁果 .app 文件')
        self.base = BASE_ADDR
        self.code = data[raw.offset:raw.offset + raw.size]
        self.code_offset = raw.offset
        self.entry = 0x80A00310
        self.paks = self._find_paks()

    # ---------- 解析 ----------
    @classmethod
    def load(cls, path):
        with open(path, 'rb') as f:
            return cls(path, f.read())

    def _find_paks(self):
        """扫描 RAWD 之后的区域, 找出所有资源包目录表。

        判定条件: u16 count; 紧接着 count 条 {name[0x20], u32 offset};
        名字必须是可打印 ASCII, 且第一条记录的 offset 恰好等于表长 (2 + count*0x24)。
        """
        d = self.data
        start = self.code_offset + len(self.code)
        found = []
        pat = re.compile(rb'[A-Za-z0-9_\-]{2,28}\.[A-Za-z0-9]{2,6}\x00')
        seen = set()
        for m in pat.finditer(d, start):
            name_end = m.end()
            # 名字字段在 0x20 字节里左对齐, 推算表项起点
            for align in range(0, NAME_LEN):
                ent_off = m.start() - align
                if ent_off < start:
                    continue
                # ent_off 应为 base+2+i*0x24
                for base in range(max(start, ent_off - 0x24 * 400), ent_off + 1):
                    delta = ent_off - (base + 2)
                    if delta < 0 or delta % PAK_ENTRY_SIZE:
                        continue
                    if base in seen:
                        continue
                    pak = self._try_parse_pak(base)
                    if pak:
                        found.append(pak)
                        seen.add(base)
                break
        found.sort(key=lambda p: p.base)
        self._fix_last_entries(found)
        return found

    def _fix_last_entries(self, paks):
        """包里最后一条记录的 size 只能靠"下一个包的起点/文件尾"推出来,
        而且尾部通常被 0xFF 填充, 这里一并裁掉。"""
        d = self.data
        for i, pak in enumerate(paks):
            if not pak.entries:
                continue
            last = pak.entries[-1]
            limit = paks[i + 1].base if i + 1 < len(paks) else len(d)
            raw = d[pak.base + last.offset: limit]
            trimmed = raw.rstrip(b'\xff')
            last.data = trimmed
            last.size = len(trimmed)
            last.size_estimated = True

    def _try_parse_pak(self, base):
        d = self.data
        if base + 2 > len(d):
            return None
        cnt = u16(d, base)
        if not (0 < cnt <= 512):
            return None
        table_end = base + 2 + cnt * PAK_ENTRY_SIZE
        if table_end > len(d):
            return None
        entries = []
        prev = None
        for i in range(cnt):
            o = base + 2 + i * PAK_ENTRY_SIZE
            raw = d[o:o + NAME_LEN]
            name = raw.split(b'\x00')[0]
            if not name or len(name) > 30:
                return None
            try:
                name_s = name.decode('ascii')
            except UnicodeDecodeError:
                return None
            if any(c not in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.' for c in name_s):
                return None
            off = u32(d, o + NAME_LEN)
            if off < table_end - base:
                return None
            if prev is not None and off < prev:
                return None
            prev = off
            entries.append((name_s, off))
        # 校验: 第一条记录紧贴表尾
        if entries[0][1] != cnt * PAK_ENTRY_SIZE + 2:
            return None
        out = []
        for i, (name_s, off) in enumerate(entries):
            end = entries[i + 1][1] if i + 1 < len(entries) else len(d) - base
            abs_off = base + off
            abs_end = base + end
            if abs_end > len(d) or abs_end < abs_off:
                return None
            out.append(Entry(name_s, off, abs_end - abs_off, d[abs_off:abs_end]))
        return Pak(base, out)

    def compute_mapping(self):
        """文件偏移 <-> 虚拟地址 的换算函数 (只对 RAWD 段有效)。"""
        return lambda off: self.base + (off - self.code_offset)

    def reversed_mapping(self):
        return lambda addr: self.code_offset + (addr - self.base)


# ---------- 命令行 ----------
def print_info(app):
    print('file      : %s' % app.path)
    print('size      : %d bytes (0x%x)' % (len(app.data), len(app.data)))
    print('magic     : %s' % app.magic.decode('latin1'))
    print('version   : 0x%08x' % app.version)
    print('flags     : 0x%08x' % app.flags)
    print('sections  : %d' % app.section_count)
    for s in app.sections:
        print('  %-4s type=%d off=0x%-8x size=0x%-8x' % (s.name, s.type, s.offset, s.size))
    print('load base : 0x%08x   entry=0x%08x' % (app.base, app.entry))
    print('code      : 0x%x bytes' % len(app.code))
    print('paks      : %d' % len(app.paks))
    for p in app.paks:
        kinds = {}
        for e in p.entries:
            ext = os.path.splitext(e.name)[1].lower()
            kinds[ext] = kinds.get(ext, 0) + 1
        print('  @0x%-8x %3d files  %s' % (p.base, len(p.entries),
              ', '.join('%s:%d' % kv for kv in sorted(kinds.items()))))


def cmd_unpack(app, outdir):
    os.makedirs(outdir, exist_ok=True)
    meta = os.path.join(outdir, 'meta')
    os.makedirs(meta, exist_ok=True)

    with open(os.path.join(outdir, 'code.bin'), 'wb') as f:
        f.write(app.code)
    print('code.bin -> %d bytes (vaddr 0x%08x..0x%08x)' % (
        len(app.code), app.base, app.base + len(app.code) - 1))

    manifest = {'app': os.path.basename(app.path), 'base': app.base,
                'entry': app.entry, 'sections': [], 'paks': []}
    for s in app.sections:
        manifest['sections'].append(s.__dict__)

    for pak in app.paks:
        d = os.path.join(outdir, 'res', 'pak_0x%06x' % pak.base)
        os.makedirs(d, exist_ok=True)
        for e in pak.entries:
            with open(os.path.join(d, e.name), 'wb') as f:
                f.write(e.data)
        manifest['paks'].append({'base': pak.base,
                                 'files': [{'name': e.name, 'size': e.size,
                                            'vaddr_hint': None} for e in pak.entries]})
        print('pak @0x%06x -> res/pak_0x%06x (%d files)' % (pak.base, pak.base, len(pak.entries)))

    with open(os.path.join(meta, 'manifest.json'), 'w', encoding='utf-8') as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)
    print('meta/manifest.json written')


def main(argv=None):
    ap = argparse.ArgumentParser(description='丁果 A320 .app (CCDL) 解析工具')
    ap.add_argument('command', choices=['info', 'unpack'])
    ap.add_argument('app')
    ap.add_argument('-o', '--output', default='extracted')
    args = ap.parse_args(argv)

    app = DingooApp.load(args.app)
    if args.command == 'info':
        print_info(app)
    else:
        cmd_unpack(app, args.output)


if __name__ == '__main__':
    main()