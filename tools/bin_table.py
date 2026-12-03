#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""bin_table.py —— 解析丁果/CCDL 的 *.bin 帧表（brick.bin / ball.bin / racket.bin / item.bin ...）

文件结构（全部小端，字段宽度由反汇编 sub_80A2E558 的读字节原语推出）：

    偏移 0x00  u8   version      （实测恒为 1）
    偏移 0x01  u8   未知         （实测 0，加载器读了但没存）
    偏移 0x02  u8   rectCount    （图集里用到的所有矩形个数）
    偏移 0x03  rect[rectCount]   每条 4 字节，顺序是 {x, y, w, h}
    之后       u8   groupCount   （= 动画组个数，draw_group() 的最后一个参数就是组号）
    每组：
              u8   pad          （实测恒为 1，加载器读了但丢弃）
              u8   unknown[5]   （实测全 0）
              u8   frameCount
              frame[frameCount] 每条 4 字节 {rectIndex, flags, dx, dy}
                                 dx/dy 是相对 dst 的像素微调（有符号），
                                 flags bit0=水平翻转 bit1=垂直翻转 bit2=按整格对齐
    末尾       u8   animCount
    每个动画： u8   len, 然后 len 组 {u8 group, u8 1}
               —— 实测这 6 条是「砖块碎裂」的三帧/六帧序列，比如
                  brick.bin: [12,13,14] [15,16,17] [24,25,26] [18..23] [60,61,62] [63..67]

关键结论（早期误判的修正）：矩形记录是 {x, y, w, h}，y 是显式存在文件里的，
不需要任何推算；rect 区起点是 3 而不是 4。

用法：
    python tools/bin_table.py                        # 打印所有 .bin 的组表
    python tools/bin_table.py --json                 # 顺带写 game/assets/data/frames.json
    python tools/bin_table.py --tile brick 2         # 查「brick 组的第 2 组用哪个矩形」
"""

from __future__ import annotations

import argparse
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES_DIR = ROOT / "extracted" / "res" / "pak_0x250000"
JSON_OUT = ROOT / "game" / "assets" / "data" / "frames.json"

# 游戏里真正会 draw_group 的精灵表
SHEETS = ["brick", "ball", "racket", "item", "sucessful", "failed"]


def s8(v: int) -> int:
    return v - 256 if v > 127 else v


def parse(path: Path) -> dict:
    d = path.read_bytes()
    if len(d) < 4:
        raise ValueError(f"{path.name}: 太短，不是帧表")
    version, unknown, rect_count = d[0], d[1], d[2]
    o = 3

    rects = []
    for _ in range(rect_count):
        x, y, w, h = d[o], d[o + 1], d[o + 2], d[o + 3]
        rects.append([x, y, w, h])
        o += 4

    group_count = d[o]
    o += 1

    groups = []
    for _ in range(group_count):
        o += 1                      # pad，恒 1
        o += 5                      # 5 个未知字节，全 0
        n = d[o]
        o += 1
        frames = []
        for _ in range(n):
            ridx, flags, dx, dy = d[o], d[o + 1], d[o + 2], d[o + 3]
            o += 4
            frames.append([ridx, flags, s8(dx), s8(dy)])
        groups.append(frames)

    anims = []
    steps = []          # 每步 (组号, 帧数)。原版 sub_80A2E890 读的正是第二字节 = 该步停留几帧
    if o < len(d):
        anim_count = d[o]
        o += 1
        for _ in range(anim_count):
            n = d[o]
            o += 1
            seq = []
            seq_steps = []
            for _ in range(n):
                seq.append(d[o])
                seq_steps.append([d[o], d[o + 1]])
                o += 2
            anims.append(seq)
            steps.append(seq_steps)

    return {
        "file": path.name,
        "version": version,
        "unknown": unknown,
        "rects": rects,
        "groups": groups,
        "anims": anims,
        "steps": steps,
        "bytes_used": o,
        "bytes_total": len(d),
    }


def describe(table: dict, rects_first: int = 0) -> str:
    out = [
        "=== %s  ver=%d rects=%d groups=%d anims=%d  (%d/%d 字节)"
        % (
            table["file"], table["version"], len(table["rects"]),
            len(table["groups"]), len(table["anims"]),
            table["bytes_used"], table["bytes_total"],
        )
    ]
    rects = table["rects"]
    for gi, frames in enumerate(table["groups"]):
        if gi >= rects_first and rects_first:
            break
        parts = []
        for ridx, flags, dx, dy in frames:
            if 0 <= ridx < len(rects):
                x, y, w, h = rects[ridx]
                parts.append("r%d(%d,%d %dx%d fl%d %+d%+d)" % (ridx, x, y, w, h, flags, dx, dy))
            else:
                parts.append("r%d(越界)" % ridx)
        out.append("  组%-2d 帧%-2d %s" % (gi, len(frames), "  ".join(parts)))
    for i, seq in enumerate(table["anims"]):
        steps = table["steps"][i] if i < len(table["steps"]) else []
        dur = "".join("%d@%df " % (g, f) for g, f in steps)
        out.append("  动画%d: 步 %s" % (i, dur.strip()))
    return "\n".join(out)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="解析丁果 *.bin 帧表")
    ap.add_argument("--json", action="store_true", help="写出 game/assets/data/frames.json")
    ap.add_argument("--tile", nargs=2, metavar=("SHEET", "GROUP"),
                    help="只查某个精灵表某个组实际用的矩形")
    args = ap.parse_args(argv)

    if args.tile:
        sheet, group = args.tile[0], int(args.tile[1], 0)
        t = parse(RES_DIR / f"{sheet}.bin")
        frames = t["groups"][group]
        for ridx, flags, dx, dy in frames:
            x, y, w, h = t["rects"][ridx]
            print(f"{sheet} 组{group}: rect#{ridx} = x={x} y={y} w={w} h={h} "
                  f"flags={flags} offset=({dx},{dy})")
        return 0

    tables = {}
    for name in SHEETS:
        path = RES_DIR / f"{name}.bin"
        if not path.exists():
            print(f"[skip] {path} 不存在", file=sys.stderr)
            continue
        t = parse(path)
        tables[name] = t
        print(describe(t, rects_first=0 if name == "brick" else 12))

    if args.json:
        JSON_OUT.parent.mkdir(parents=True, exist_ok=True)
        payload = {
            name: {
                "rects": t["rects"],
                "groups": t["groups"],
                "anims": t["anims"],
                "steps": t["steps"],
            }
            for name, t in tables.items()
        }
        JSON_OUT.write_text(json.dumps(payload, indent=1, ensure_ascii=False), encoding="utf-8")
        print(f"\n已写出 {JSON_OUT}  ({JSON_OUT.stat().st_size} 字节)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())