#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
s2d_dis.py —— 丁果 MIPS32 代码段的快速反汇编 / 交叉引用 / 字符串定位

定位: 这是"先看清楚"的轻量工具; 要出可读 C 伪代码、恢复类与结构体,
      请把 code.bin 以 raw binary, MIPS:LE:32:default, base 0x80A00000 丢进 Ghidra
      (tools/ghidra/ 里有导入脚本)。

用法:
    python s2d_dis.py asm   --app "oldgame/Block Breaker (English).app" -o extracted/asm
    python s2d_dis.py strings --app "oldgame/Block Breaker (English).app"
    python s2d_dis.py around 0x80a14d78 --app "oldgame/Block Breaker (English).app" -n 60
    python s2d_dis.py xref 0x80a37d70 --app "oldgame/Block Breaker (English).app"
"""

import argparse
import csv
import os
import re
import struct
import sys

from capstone import Cs, CS_ARCH_MIPS, CS_MODE_MIPS32, CS_MODE_LITTLE_ENDIAN

BASE = 0x80A00000
CODE_FILE_OFFSET = 0xA10          # .app 内 RAWD 段起始
EXPORT_KNOWN = {0x80A003F4: 'getext', 0x80A0040C: 'AppMain'}


def load(args):
    if args.code:
        code = open(args.code, 'rb').read()
        return code
    if args.app:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        from dingoo_app import DingooApp
        return DingooApp.load(args.app).code
    raise SystemExit('需要 --app 或 --code')


def disassemble(code):
    md = Cs(CS_ARCH_MIPS, CS_MODE_MIPS32 + CS_MODE_LITTLE_ENDIAN)
    md.skipdata = True
    return list(md.disasm(code, BASE))


def find_functions(insns):
    """返回 (函数起始地址集合, 粗糙的函数边界估计)。"""
    starts = {BASE + 0x310} | set(EXPORT_KNOWN)
    for ins in insns:
        if ins.mnemonic in ('jal', 'j') and ins.op_str.startswith('0x'):
            try:
                tgt = int(ins.op_str, 16)
            except ValueError:
                continue
            if BASE <= tgt < BASE + 0x40000:
                starts.add(tgt)
    # 典型序言: addiu $sp,$sp,-N  后跟 sw $ra / sw $s?
    for i, ins in enumerate(insns[:-1]):
        if ins.mnemonic == 'addiu' and ins.op_str.startswith('$sp, $sp,'):
            nxt = insns[i + 1]
            if nxt.mnemonic == 'sw' and ('$ra' in nxt.op_str or '$s' in nxt.op_str):
                starts.add(ins.address)
    return starts


def resolve_refs(insns):
    """把 lui + addiu/ori/lw 组合还原成绝对地址, 返回 {指令地址: 目标地址}。

    MIPS 编译结果里 lui 和真正的访存往往被 jal 的延迟槽隔开, 所以从使用指令
    向前最多回看 3 条, 找同寄存器的 lui。
    """
    refs = {}
    for i, ins in enumerate(insns):
        if ins.mnemonic not in ('addiu', 'ori', 'lw', 'lb', 'lh', 'sb', 'sw', 'addi'):
            continue
        ops = ins.op_str.split(', ')
        if len(ops) < 2 or not ops[0].startswith('$'):
            continue
        reg = ops[0]
        try:
            low = int(ops[-1], 0)
        except ValueError:
            continue
        for k in range(1, 5):
            j = i - k
            if j < 0:
                break
            prev = insns[j]
            if prev.mnemonic == 'lui' and prev.op_str.startswith(reg + ', '):
                try:
                    hi = int(prev.op_str.split(', ')[1], 0)
                except ValueError:
                    break
                val = (hi << 16) + (low - 0x10000 if low & 0x8000 else low)
                if BASE <= val < BASE + 0x500000:
                    refs[ins.address] = val
                break
            if prev.mnemonic == 'lui' or prev.op_str.startswith(reg + ','):
                break
    return refs


def collect_strings(code, minlen=4):
    """提取 C 字符串; 允许结尾是 \\n 或 \\r 再跟 \\0 的形式。"""
    out = []
    for m in re.finditer(rb'[\x20-\x7e]{%d,}[\r\n]?\x00' % minlen, code):
        s = m.group()[:-1].rstrip(b'\r\n').decode('latin1')
        if not s.strip():
            continue
        out.append((BASE + m.start(), s))
    return out


def cmd_asm(args):
    code = load(args)
    insns = disassemble(code)
    starts = find_functions(insns)
    refs = resolve_refs(insns)
    strings = {a: s for a, s in collect_strings(code)}

    def label(addr):
        if addr in EXPORT_KNOWN:
            return EXPORT_KNOWN[addr]
        return 'sub_%08X' % addr

    os.makedirs(args.output, exist_ok=True)
    asm_path = os.path.join(args.output, 'disasm.asm')
    funcs = sorted(starts)
    count = 0
    with open(asm_path, 'w', encoding='utf-8') as f:
        f.write('; 丁果 MIPS32 LE 反汇编 (base 0x%08X)\n' % BASE)
        f.write('; 由 tools/s2d_dis.py 生成, 函数边界为启发式估计\n\n')
        for ins in insns:
            if ins.address in starts:
                f.write('\n; ---- %s (0x%08X) ----\n' % (label(ins.address), ins.address))
                f.write('%s:\n' % label(ins.address))
                count += 1
            line = '    %-8s %s' % (ins.mnemonic, ins.op_str)
            note = ''
            tgt = refs.get(ins.address)
            if tgt is not None:
                if tgt in strings:
                    note = '   ; "%s"' % strings[tgt]
                elif BASE <= tgt < BASE + len(code):
                    note = '   ; data_%08X' % tgt
                else:
                    note = '   ; 0x%08X' % tgt
            elif ins.mnemonic == 'jal' and ins.op_str.startswith('0x'):
                try:
                    note = '   ; -> %s' % label(int(ins.op_str, 16))
                except ValueError:
                    pass
            f.write('0x%08X%s%s\n' % (ins.address, line, note))

    with open(os.path.join(args.output, 'functions.csv'), 'w', newline='', encoding='utf-8') as f:
        w = csv.writer(f)
        w.writerow(['addr', 'name', 'size', 'file_offset'])
        for i, a in enumerate(funcs):
            nxt = funcs[i + 1] if i + 1 < len(funcs) else BASE + len(code)
            w.writerow(['0x%08X' % a, label(a), nxt - a, '0x%X' % (CODE_FILE_OFFSET + a - BASE)])

    with open(os.path.join(args.output, 'strings.csv'), 'w', newline='', encoding='utf-8') as f:
        w = csv.writer(f)
        w.writerow(['addr', 'file_offset', 'text'])
        for a, s in strings.items():
            w.writerow(['0x%08X' % a, '0x%X' % (CODE_FILE_OFFSET + a - BASE), s])

    # 字符串引用
    with open(os.path.join(args.output, 'string_xrefs.csv'), 'w', newline='', encoding='utf-8') as f:
        w = csv.writer(f)
        w.writerow(['string_addr', 'text', 'code_addr'])
        for ins_addr, tgt in sorted(refs.items()):
            if tgt in strings:
                w.writerow(['0x%08X' % tgt, strings[tgt], '0x%08X' % ins_addr])

    print('写入 %s' % asm_path)
    print('函数 %d 个, 字符串 %d 条' % (count, len(strings)))


def cmd_strings(args):
    code = load(args)
    for a, s in collect_strings(code):
        print('0x%08X  %s' % (a, s))


def cmd_around(args):
    code = load(args)
    insns = disassemble(code)
    addr = int(args.addr, 0)
    idx = next((i for i, x in enumerate(insns) if x.address == addr), None)
    if idx is None:
        raise SystemExit('地址不在代码段内')
    for ins in insns[max(0, idx - args.n // 2): idx + args.n // 2]:
        print('0x%08X: %-8s %s' % (ins.address, ins.mnemonic, ins.op_str))


def cmd_xref(args):
    code = load(args)
    insns = disassemble(code)
    refs = resolve_refs(insns)
    target = int(args.addr, 0)
    hit = False
    for ins_addr, tgt in sorted(refs.items()):
        if tgt == target:
            print('0x%08X -> 0x%08X' % (ins_addr, tgt))
            hit = True
    for ins in insns:
        if ins.mnemonic in ('jal', 'j'):
            try:
                if int(ins.op_str, 16) == target:
                    print('0x%08X -> 0x%08X (%s)' % (ins.address, target, ins.mnemonic))
                    hit = True
            except ValueError:
                pass
    if not hit:
        print('没有找到对该地址的直接引用 (可能是通过指针表/结构体间接访问)')


def main(argv=None):
    ap = argparse.ArgumentParser(description='丁果 MIPS32 反汇编辅助')
    ap.add_argument('command', choices=['asm', 'strings', 'around', 'xref'])
    ap.add_argument('addr', nargs='?')
    ap.add_argument('--app')
    ap.add_argument('--code')
    ap.add_argument('-o', '--output', default='extracted/asm')
    ap.add_argument('-n', type=int, default=40)
    args = ap.parse_args(argv)

    {'asm': cmd_asm, 'strings': cmd_strings, 'around': cmd_around, 'xref': cmd_xref}[args.command](args)


if __name__ == '__main__':
    main()