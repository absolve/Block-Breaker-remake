"""把连续的 var / const 声明块的行尾注释对齐到同一列。

只处理「顶格或单级缩进的 var/const 声明」连续块，块内 >=2 行才对齐；
字符串字面量里的 # 不算注释（复用 protect_ranges）。

用法：python tools/align_comments.py [--apply]
"""

import re
import sys
from pathlib import Path

SCRIPT_DIR = Path(r"E:\Block-Breaker-remake\game\script")
RE_DECL = re.compile(
    r"^(\t*)((?:@onready\s+|@export\s+(?:\([^)]*\)\s*)?)?(?:var|const)\s+\w+\s*(?::[^=]+)?=\s*[^#\n]*?)"
    r"(\s+)#\s(.*)$"
)


def protect_ranges(text: str):
    ranges, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c == "#":
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif c in "\"'":
            if text[i:i + 3] == c * 3:
                j = text.find(c * 3, i + 3)
                j = n if j < 0 else j + 3
            else:
                j = i + 1
                while j < n:
                    if text[j] == "\\":
                        j += 2
                        continue
                    if text[j] == c:
                        j += 1
                        break
                    if text[j] == "\n":
                        break
                    j += 1
            ranges.append((i, j))
            i = j
        else:
            i += 1
    return ranges


def in_ranges(pos: int, ranges) -> bool:
    return any(a <= pos < b for a, b in ranges)


def process(text: str) -> tuple[str, int]:
    lines = text.splitlines()
    # 每行的绝对起始偏移
    starts, acc = [], 0
    for l in lines:
        starts.append(acc)
        acc += len(l) + 1
    ranges = protect_ranges(text)

    changed = 0
    i = 0
    while i < len(lines):
        m = RE_DECL.match(lines[i])
        hash_pos = starts[i] + (lines[i].find("#") if m else -1)
        if not m or in_ranges(hash_pos, ranges):
            i += 1
            continue
        block = [i]
        j = i + 1
        while j < len(lines):
            m2 = RE_DECL.match(lines[j])
            hp = starts[j] + (lines[j].find("#") if m2 else -1)
            if not m2 or in_ranges(hp, ranges):
                break
            block.append(j)
            j += 1
        if len(block) >= 2:
            widths = [len(RE_DECL.match(lines[k]).group(1)) + len(RE_DECL.match(lines[k]).group(2))
                      for k in block]
            col = max(widths) + 2
            for k, w in zip(block, widths):
                mm = RE_DECL.match(lines[k])
                new = mm.group(1) + mm.group(2) + " " * (col - w) + "# " + mm.group(4)
                if new != lines[k]:
                    lines[k] = new
                    changed += 1
        i = j
    return "\n".join(lines) + "\n", changed


def main() -> int:
    dry = "--apply" not in sys.argv
    total = 0
    for f in sorted(SCRIPT_DIR.glob("*.gd")):
        src = f.read_text(encoding="utf-8")
        dst, n = process(src)
        if n:
            print(f"{f.name:18} 对齐 {n} 行")
            total += n
            if not dry and dst != src:
                f.write_text(dst, encoding="utf-8", newline="\n")
    print(f"合计 {total} 行" + ("（dry-run）" if dry else ""))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())