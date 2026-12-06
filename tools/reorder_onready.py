"""把 @onready 块从「成员之前」挪到「成员之后、第一个 func 之前」。

boxHead 规范 §5.1：常量 → @export → 成员变量 → @onready → _ready → 自定义函数 → 内置虚函数。

用法：python tools/reorder_onready.py [--apply]
"""

import re
import sys
from pathlib import Path

SCRIPT_DIR = Path(r"E:\Block-Breaker-remake\game\script")


def reorder(text: str) -> tuple[str, str]:
    lines = text.splitlines()
    idx = [i for i, l in enumerate(lines) if l.lstrip().startswith("@onready")]
    if not idx:
        return text, "无 @onready"
    i0, i1 = idx[0], idx[-1]

    # 后面还有没有成员声明？没有说明顺序已经对了
    rest = lines[:i0] + lines[i1 + 1:]
    tail = [i for i in range(i1 + 1, len(lines)) if re.match(r"^(var|@export)\b", lines[i])]
    if not tail:
        return text, "顺序已合规"

    block = lines[i0:i1 + 1]

    fi = next((i for i, l in enumerate(rest) if l.startswith("func ")), None)
    if fi is None:
        return text, "找不到 func，跳过"

    k = fi
    while k > 0 and rest[k - 1].strip() == "":
        k -= 1
    new = rest[:k] + [""] + block + [""] + rest[fi:]
    return "\n".join(new) + "\n", f"@onready {i0 + 1}-{i1 + 1} → 插到第 {k + 1} 行之后（成员 {len(tail)} 个之下）"


def main() -> int:
    dry = "--apply" not in sys.argv
    for f in sorted(SCRIPT_DIR.glob("*.gd")):
        src = f.read_text(encoding="utf-8")
        dst, note = reorder(src)
        print(f"{f.name:18} {note}")
        if not dry and dst != src:
            f.write_text(dst, encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())