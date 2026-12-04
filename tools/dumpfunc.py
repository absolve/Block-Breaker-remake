"""按地址区间从 disasm.asm 里抠出单个函数的反汇编。

用法: python tools/dumpfunc.py 0x80A050A0 0x2B0

注意 functions.csv 给的字节数大多只到第一个 ret，状态函数常与下一个函数共用栈帧，
必要时把区间给大一点，看到下个函数的头部再停。
"""
import sys
from pathlib import Path

ASM = Path(__file__).resolve().parent.parent / "extracted" / "asm" / "disasm.asm"

start = int(sys.argv[1], 16)
size = int(sys.argv[2], 16) if len(sys.argv) > 2 else 0x100
end = start + size

for line in ASM.open(encoding="utf-8", errors="replace"):
    line = line.rstrip("\n")
    if not line.startswith("0x"):
        continue
    try:
        addr = int(line.split()[0], 16)
    except ValueError:
        continue
    if start <= addr < end:
        print(line)