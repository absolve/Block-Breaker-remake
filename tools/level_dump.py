#!/usr/bin/env python3
"""b.bin 关卡数据 dumper (Dingoo A320 "Block Breaker")

b.bin 是原版的关卡数据文件, 不是精灵帧表. 加载链:
    0x80A04A8C  new_level(screen) 内部:
        0x80A04B20  a1 = screen->+0x380          ; 关卡索引
        0x80A04B28  jal 0x80A0A148               ; load_level(screen, index)
    0x80A0A148(screen, idx):
        open(".\\res\\b.bin", "rb")               ; 文件名字符串 @0x80A38334
        读版本 + be32 偏移表 -> seek -> 读整关 -> 0x80A0A254 解析

文件布局 (实测 38964 字节, 大端):
    0x00  u16  version                  = 2
    0x02  u32  end_of_levels + 10       = 32540
    0x06  u32  file_size - 10           = 38954
    0x0A  u16  level_count              = 51
    0x0C  u32  table[level_count]       累计结束偏移 (相对 base)
    base = 0x0C + 4*level_count = 216

关卡块固定 634 字节:
    +0x00  u16 0            保留
    +0x02  u16 12           列数
    +0x04  u16 26           行数 (容量; 实际内容只占前面若干行)
    +0x06  u16 0x0010       常量, 语义待定
    +0x08  u16 0x0008       常量, 语义待定
    +0x0A  12*26 = 312 个 2 字节单元格 (624 字节)   (0x0A+624 = 634, 无填充)

单元格 = {u8 下层, u8 上层}   <-- 注意字节顺序: 先下层后上层
    下层 (第 1 字节): 0xFF = 空, 0x00..0x09 = 类型
        全 51 关只有 22 关有内容, 恰好就是有 5 号金砖的那 22 关;
        金砖碎后向下层从中间列向两侧逐列搬上来 (见 docs 3.4.4 "双层砖")
    上层 (第 2 字节): 0xFF = 空, 0x00..0x09 = 砖块类型 (每关都非空)
    -> 对应游戏里两个平行的 360 字节网格数组 +0xB38 与 +0xCA0
       (+0xE08 第三层关卡数据里没有, 一直是 0)

    ！历史教训: 早期把表头当成 9 字节 (多算了 1 个填充字节), 整个网格
      按字节错位一位, 结果每格读到的是"前一格的下层 + 本格的上层",
      表现为所有砖块整体右移一列、且 row0 第 0 列凭空多出一个 0x08 砖。
      2026-12-05 用原版截图逐格核对发现并修正。

文件尾 [32550, 38964) 共 6414 字节是「道具掉落表」, 由 tools/drop_dump.py 解析.

用法:
    python tools/level_dump.py                # 全部 51 关统计
    python tools/level_dump.py -l 0 3         # 打印第 0~2 关
    python tools/level_dump.py -b -l 0 1      # 看第二层
    python tools/level_dump.py --raw 0        # 第 0 关原始 hexdump
"""
import argparse
import sys

HDR = 12
COLS, ROWS = 12, 26
PREFIX = 10
CHUNK = 634
EMPTY = 0xFF


def parse(path):
    d = open(path, "rb").read()
    version = int.from_bytes(d[0:2], "big")
    end_levels = int.from_bytes(d[2:6], "big")
    file_size = int.from_bytes(d[6:10], "big")
    count = int.from_bytes(d[10:12], "big")
    table = [int.from_bytes(d[HDR + 4 * i: HDR + 4 * i + 4], "big")
             for i in range(count)]
    base = HDR + 4 * count
    levels, prev = [], 0
    for v in table:
        levels.append(d[base + prev: base + v])
        prev = v
    return dict(version=version, end_levels=end_levels, file_size=file_size,
                count=count, base=base, levels=levels, size=len(d),
                tail=d[base + prev:])


def grid(chunk):
    """-> 26x12 的 (上层砖, 下层) 表. 文件里是 {下层, 上层}, 这里换个序."""
    return [[(chunk[PREFIX + (y * COLS + x) * 2 + 1],
              chunk[PREFIX + (y * COLS + x) * 2]) for x in range(COLS)]
            for y in range(ROWS)]


def render(chunk, layer=0):
    out = []
    for y, row in enumerate(grid(chunk)):
        cells = [".." if c[layer] == EMPTY else "%02x" % c[layer] for c in row]
        out.append("%2d %s" % (y, "".join(cells)))
    return "\n".join(out)


def write_json(info, path):
    """导出给 Godot 用的关卡表. 每格一个 hex 字符, '.' 表示空."""
    import os
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    lines = ['{',
             '  "source": "b.bin (Block Breaker, Dingoo A320)",',
             '  "version": %d,' % info["version"],
             '  "cols": %d,' % COLS,
             '  "rows": %d,' % ROWS,
             '  "cell_px": [19, 10],',
             '  "note": "grid[i][y][x] 一个 hex 字符 = 砖块类型(0-9), \'.\' = 空,'
             ' \'x\' 层无视; layer2 同尺寸, 多数关卡全空",',
             '  "levels": [']
    for i, ch in enumerate(info["levels"]):
        g = grid(ch)
        nA = sum(1 for r in g for c in r if c[0] != EMPTY)
        nB = sum(1 for r in g for c in r if c[1] != EMPTY)
        last = max([y for y, r in enumerate(g)
                    if any(c[0] != EMPTY for c in r)] or [-1])
        lines.append('    {"index": %d, "bricks": %d, "layer2_cells": %d,'
                     ' "last_row": %d,' % (i, nA, nB, last))
        for name, layer in (("grid", 0), ("layer2", 1)):
            rows = ["".join("." if c[layer] == EMPTY else "%x" % c[layer]
                            for c in r) for r in g]
            lines.append('     "%s": [' % name)
            lines.append(",\n".join('       "%s"' % r for r in rows))
            lines.append('     ]%s' % ("" if name == "layer2" else ","))
        lines.append('    }%s' % ("," if i + 1 < info["count"] else ""))
    lines += ['  ]', '}', '']
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print("已导出 %d 关 -> %s" % (info["count"], path))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-p", "--path", default="extracted/res/pak_0x250000/b.bin")
    ap.add_argument("-l", "--levels", nargs=2, type=int, metavar=("A", "B"))
    ap.add_argument("-b", "--second-layer", action="store_true",
                    help="显示第二层而不是砖块层")
    ap.add_argument("--raw", type=int)
    ap.add_argument("--json", nargs="?", const="game/assets/data/levels.json",
                    metavar="PATH",
                    help="导出全部关卡为 JSON（默认 game/assets/data/levels.json）")
    a = ap.parse_args()

    info = parse(a.path)
    total = sum(len(x) for x in info["levels"])
    print("version=%d  levels=%d  base=%d  chunk=%d  tail=%d  file=%d"
          % (info["version"], info["count"], info["base"],
             len(info["levels"][0]), len(info["tail"]), info["size"]))
    print("头里 end_of_levels+10=%d  file_size-10=%d  base+Σchunk=%d"
          % (info["end_levels"], info["file_size"], info["base"] + total))
    if info["end_levels"] + 10 != info["base"] + total:
        print("!! 偏移表与块长度不自洽")

    if a.json is not None:
        write_json(info, a.json)
        return 0

    if a.raw is not None:
        ch = info["levels"][a.raw]
        for i in range(0, len(ch), 32):
            print("%3d  %s" % (i, ch[i:i + 32].hex(" ")))
        return 0

    if a.levels:
        lo, hi = a.levels
        for i in range(lo, min(hi, info["count"])):
            ch = info["levels"][i]
            g = grid(ch)
            nA = sum(1 for r in g for c in r if c[0] != EMPTY)
            nB = sum(1 for r in g for c in r if c[1] != EMPTY)
            last = max([y for y, r in enumerate(g)
                        if any(c[0] != EMPTY for c in r)] or [-1])
            print("\n=== level %d  砖块 %d  第二层 %d  最低行 %d ==="
                  % (i, nA, nB, last))
            print(render(ch, 1 if a.second_layer else 0))
        return 0

    print("\nidx  砖块  第二层  最低行  砖块类型分布")
    for i, ch in enumerate(info["levels"]):
        g = grid(ch)
        hA = {}
        nB = 0
        last = -1
        for y, row in enumerate(g):
            for A, B in row:
                if A != EMPTY:
                    hA[A] = hA.get(A, 0) + 1
                    last = y
                if B != EMPTY:
                    nB += 1
        print("%3d  %4d  %5d  %5d   %s"
              % (i, sum(hA.values()), nB, last,
                 " ".join("%02x:%d" % kv for kv in sorted(hA.items()))))
    return 0


if __name__ == "__main__":
    sys.exit(main())