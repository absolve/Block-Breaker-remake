"""扫出所有「写入状态字段 +0xD8」的常量，重建状态跳转图。

静态回溯：看到 sw $reg, 0xd8($xx) 就往前找最近一次给该 reg 赋常量的指令。
用法：python tools/statedump.py [状态号...]（只看指定状态，不给就全列）
"""
import re
import sys
from pathlib import Path

ASM = Path(__file__).resolve().parent.parent / "extracted" / "asm" / "disasm.asm"

addr_re = re.compile(r"^(0x[0-9A-Fa-f]+)\s+(\w+)\s*(.*)$")
sw_state = re.compile(r"^sw\s+\$(\w+),\s*0xd8\((\$\w+)\)")
const_set = re.compile(r"^(addiu|ori|li)\s+\$(\w+),\s*\$zero,\s*(0x[0-9A-Fa-f]+|\d+)$")
li_set = re.compile(r"^li\s+\$(\w+),\s*(0x[0-9A-Fa-f]+|\d+)$")

lines = []
for line in ASM.open(encoding="utf-8", errors="replace"):
    m = addr_re.match(line.strip())
    if m:
        lines.append((int(m.group(1), 16), m.group(2), m.group(3).strip()))

# 当前所在函数（用 functions.csv 的起点）
funcs = []
for line in (ASM.parent / "functions.csv").open(encoding="utf-8"):
    parts = line.strip().split(",")
    if len(parts) >= 2 and parts[0].startswith("0x"):
        funcs.append((int(parts[0], 16), parts[1]))
funcs.sort()

import bisect
faddrs = [f[0] for f in funcs]

def own_func(a):
    i = bisect.bisect_right(faddrs, a) - 1
    return funcs[i][1] if i >= 0 else "?"

hits = []
for i, (a, mn, ops) in enumerate(lines):
    m = sw_state.match(f"{mn} {ops}")
    if not m:
        continue
    reg = m.group(1)
    val = None
    # 往前回溯最多 40 条指令
    for j in range(i - 1, max(-1, i - 41), -1):
        _, mn2, ops2 = lines[j]
        c = const_set.match(f"{mn2} {ops2}")
        if c and c.group(2) == reg:
            val = int(c.group(3), 0)
            break
        c = li_set.match(f"{mn2} {ops2}")
        if c and c.group(1) == reg:
            val = int(c.group(2), 0)
            break
    hits.append((a, own_func(a), reg, val))

for a, f, reg, val in hits:
    v = f"{val:>3}" if val is not None else "  ?"
    print(f"0x{a:08X}  {f:<18} -> {v}")