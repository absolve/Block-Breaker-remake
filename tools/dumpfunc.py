"""临时脚本：按地址范围从 disasm.asm 里抠函数体。

用法: python _dumpfunc.py 0x80A05B24 236
"""
import sys
from pathlib import Path

ASM = Path(r"E:\Block-Breaker-remake\extracted\asm\disasm.asm")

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