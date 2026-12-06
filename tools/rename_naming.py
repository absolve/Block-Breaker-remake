"""按 boxHead 规范重命名 Block-Breaker 脚本标识符。

规范（E:\\boxHead-remake\\code_design.md §2）：
  函数 / 变量 / 参数 / 信号 → camelCase
  私有成员 → camelCase，**不加** `_` 前缀
  常量 → CONSTANT_CASE（不动）
  类名 → PascalCase（不动）
  引擎回调 → 保留 `_` 前缀（_ready / _process / _draw ...）
  `:=` 推断 → 改成 `=`（规范要求局部变量不写类型、也不用 :=）

用法：
  python tools/rename_naming.py            # 只打印映射表，不改文件
  python tools/rename_naming.py --apply    # 写回
"""

import re
import sys
from pathlib import Path

SCRIPT_DIR = Path(r"E:\Block-Breaker-remake\game\script")

# 引擎按名字调用的回调，绝对不能改名
ENGINE_CALLBACKS = {
    "_ready", "_process", "_physics_process", "_draw", "_input",
    "_unhandled_input", "_unhandled_key_input", "_notification", "_init",
    "_enter_tree", "_exit_tree", "_integrate_forces", "_gui_input",
    "_input_event", "_to_string", "_get", "_set", "_has_method",
}

RE_VAR = re.compile(r"^\s*(?:@onready\s+|@export\s+(?:\([^)]*\)\s*)?)?var\s+([A-Za-z_]\w*)")
RE_FUNC = re.compile(r"^func\s+([A-Za-z_]\w*)\s*\(")
RE_FUNC_ARGS = re.compile(r"^func\s+[A-Za-z_]\w*\s*\(([^)]*)\)")
RE_SIGNAL = re.compile(r"^signal\s+([A-Za-z_]\w*)")
RE_ENUM = re.compile(r"^enum\s+([A-Za-z_]\w*)")
RE_CLASS = re.compile(r"^class_name\s+([A-Za-z_]\w*)")
RE_FOR = re.compile(r"\bfor\s+([A-Za-z_]\w*)\s+in\b")

# 手工指定：默认 camelCase 会撞名或不合适的地方
MANUAL = {
    "cell_rect": "cellBox",       # game.gd 有局部变量，LevelData 有 static func，避开同类 cellRect()
    "fx_demo": "wantFxDemo",      # 局部命令行标志，避开 _fx_demo() 方法
    "hit_test": "wantHitTest",
    "pause_test": "wantPauseTest",
    "_font": "cachedFont",        # ui_font.gd 已有 func font()
}

# 以 _ 开头且属于「未使用参数」的，按 boxHead §2.3 保留（_delta / _fromExplosion 之类）
KEEP = {"_delta", "_fromExplosion", "_unused"}


def to_camel(name: str) -> str:
    """paddle_half / _paddle_half -> paddleHalf"""
    base = name.lstrip("_")
    parts = [p for p in base.split("_") if p]
    if not parts:
        return name
    head = parts[0]
    tail = "".join(p[:1].upper() + p[1:] for p in parts[1:])
    return head + tail


def needs_rename(name: str) -> bool:
    if name in ENGINE_CALLBACKS or name in KEEP:
        return False
    if name.strip("_") == "":          # 纯下划线，不是真名字
        return False
    return "_" in name.strip("_") or name.startswith("_")


def collect(text: str):
    """返回 (定义名列表, 常量名列表, 类名列表)。"""
    vars_, funcs, params, signals, enums, classes = set(), set(), set(), set(), set(), set()
    for line in text.splitlines():
        m = RE_VAR.match(line)
        if m:
            vars_.add(m.group(1))
        m = RE_FUNC.match(line)
        if m:
            funcs.add(m.group(1))
        m = RE_FUNC_ARGS.match(line)
        if m:
            for raw in m.group(1).split(","):
                raw = raw.strip()
                if not raw:
                    continue
                name = raw.split(":")[0].split("=")[0].strip()
                if re.fullmatch(r"[A-Za-z_]\w*", name):
                    params.add(name)
        m = RE_SIGNAL.match(line)
        if m:
            signals.add(m.group(1))
        m = RE_ENUM.match(line)
        if m:
            enums.add(m.group(1))
        m = RE_CLASS.match(line)
        if m:
            classes.add(m.group(1))
        for m in RE_FOR.finditer(line):
            vars_.add(m.group(1))
    return vars_ | funcs | params | signals | enums, classes


def protect_ranges(text: str):
    """字符串字面量区间（注释不保护，一起改）。"""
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
                ranges.append((i, j))
                i = j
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


def apply_map(text: str, mapping: dict) -> str:
    """按原文切块处理，避免替换改变长度后偏移错位。"""
    pat = None
    if mapping:
        pat = re.compile(
            r"\b(" + "|".join(sorted(map(re.escape, mapping), key=len, reverse=True)) + r")\b"
        )
    chunks, last = [], 0
    for a, b in protect_ranges(text):
        chunks.append((False, text[last:a]))
        chunks.append((True, text[a:b]))
        last = b
    chunks.append((False, text[last:]))

    out = []
    for prot, s in chunks:
        if prot:                      # 字符串字面量：原样保留
            out.append(s)
            continue
        if pat is not None:
            s = pat.sub(lambda m: mapping[m.group(1)], s)
        out.append(s.replace(":=", "="))
    return "".join(out)


def main() -> int:
    dry = "--apply" not in sys.argv
    files = sorted(SCRIPT_DIR.glob("*.gd"))
    all_names, class_names = set(), set()
    texts = {}
    for f in files:
        t = f.read_text(encoding="utf-8")
        texts[f] = t
        names, classes = collect(t)
        all_names |= names
        class_names |= classes

    mapping = {}
    for name in sorted(all_names):
        if not needs_rename(name):
            continue
        new = MANUAL.get(name) or to_camel(name)
        if new == name or new in class_names:
            continue
        mapping[name] = new

    # 重名检测
    inv = {}
    for old, new in mapping.items():
        inv.setdefault(new, []).append(old)
    clashes = {k: v for k, v in inv.items() if len(v) > 1}

    print(f"脚本 {len(files)} 个，待改标识符 {len(mapping)} 个")
    if clashes:
        print("!! 映射后重名：", clashes)
    print("\n--- 映射表 ---")
    for old, new in sorted(mapping.items(), key=lambda kv: kv[0].lower()):
        print(f"  {old:28} -> {new}")

    if dry:
        print("\n（dry-run，未写文件；加 --apply 落地）")
        return 0

    total = 0
    for f in files:
        src = texts[f]
        dst = apply_map(src, mapping)
        if dst != src:
            f.write_text(dst, encoding="utf-8", newline="\n")
            total += 1
    print(f"\n已写回 {total} 个文件")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())