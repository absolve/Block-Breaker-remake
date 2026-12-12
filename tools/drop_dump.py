#!/usr/bin/env python3
"""b.bin 尾段「道具掉落表」dumper (Dingoo A320 "Block Breaker")

b.bin 的 [32550, 38964) 这 6414 字节里装的是每关的道具掉落点。结构和加载链:

    file[0x02] = 32540 是关卡块区结束位置, 尾段从 32550 开始
    tail[0:2]        u16  be32  关数 = 51
    tail[2:206]      u32 × 51   每关段末偏移 (相对 tail 数据起点, 累计)
    数据起点 = 2 + 4*51 = 206

每关一段:
    +0x00  u16 0x0100?   本 dump 里读作常量 {00 00 01 18}
    +0x02  u16 0x0000    同上 (四字节头 00 00 01 18)
    +0x04  u16 条数 N
    +0x06  N × 13 字节记录

记录 13 字节:
    +0x0  u32 0x00000600     固定
    +0x4  u16 LE  x          道具图标像素 x
    +0x6  u8      y          道具图标像素 y
    +0x7  u8×4    候选道具类型 (生成时 |rand| % 4 挑一个)
    +0xB  u8      row        行索引
    +0xC  u8      col        列索引, **和 levels.json 的 grid 列号同一基准, 直接用, 不要 +1**

为什么 col 直接用: 原版匹配代码是
    0x80A085C0 lb v1, 4($a0)  / 0x80A085CC bne -> 和 row 比
    0x80A085D4 lb v1, 5($a0)  / 0x80A085E0 bne -> 和 col 比
而 +0x36C / +0x370 (行列原点) 在全代码里只有清零, 恒为 0 (0x80A02960 等),
所以比较就是「记录 row == 当前行, 记录 col == 当前列」。用关卡格网逐条核对,
关 0 的 8 条原样就落在钻石砖上 (8/8), 全 51 关 454 条里 403 条落在 0/3 号砖,
14 条落在别的砖型、37 条落在空格 (原表残留)。剩下一部分是越界或空格残留。
（2026-12-11 修正: 早先误以为 col 比真实列号少 1、在读取时 +1, 结果 39 条只中 4 条,
  游戏里道具几乎不掉; 去掉 +1 后 --droptest 8/8、全表 403/454。）

只有两种砖会掉道具: 3 号钻石砖 (0x80A0862C) 与 0 号机关砖 (0x80A091D8),
两处都调 sub_80A094CC 生成。金砖 (5 号) 不掉, 它走的是第二层沉降 (sub_80A066B0)。

用法:
    python tools/drop_dump.py                 # 统计
    python tools/drop_dump.py -l 0 3          # 打印第 0~2 关的掉落点
    python tools/drop_dump.py --json          # 重写 game/assets/data/drops.json
    python tools/drop_dump.py --raw 0         # 第 0 关原始 hexdump
"""
import argparse
import collections
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from level_dump import parse as parse_levels  # noqa: E402

B_BIN = ROOT / "extracted" / "res" / "pak_0x250000" / "b.bin"
OUT_JSON = ROOT / "game" / "assets" / "data" / "drops.json"

REC = 13


def parse_drops(tail: bytes) -> dict:
    """tail -> {count, levels:[{index, items:[{row,col,types,x,y}]}]}"""
    count = int.from_bytes(tail[0:2], "big")
    offs = [int.from_bytes(tail[2 + 4 * i:6 + 4 * i], "big") for i in range(count)]
    base = 2 + 4 * count
    levels = []
    for i in range(count):
        s = base + (offs[i - 1] if i else 0)
        e = base + offs[i]
        seg = tail[s:e]
        n = int.from_bytes(seg[4:6], "big")
        items = []
        for k in range(n):
            r = seg[6 + k * REC:6 + (k + 1) * REC]
            items.append({
                "row": r[0x0B],
                "col": r[0x0C],
                "types": [r[0x07], r[0x08], r[0x09], r[0x0A]],
                "x": int.from_bytes(r[0x04:0x06], "little"),
                "y": r[0x06],
            })
        levels.append({"index": i, "items": items})
    return {"count": count, "levels": levels}


def load() -> dict:
    info = parse_levels(str(B_BIN))
    return parse_drops(info["tail"])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("-l", "--levels", nargs="+", type=int, help="打印指定关 (0 起)")
    ap.add_argument("--json", action="store_true", help="重写 drops.json")
    ap.add_argument("--raw", type=int, help="打印某关原始 hexdump")
    args = ap.parse_args()

    if args.raw is not None:
        info = parse_levels(str(B_BIN))
        tail = info["tail"]
        count = int.from_bytes(tail[0:2], "big")
        offs = [int.from_bytes(tail[2 + 4 * i:6 + 4 * i], "big") for i in range(count)]
        base = 2 + 4 * count
        i = args.raw
        s = base + (offs[i - 1] if i else 0)
        e = base + offs[i]
        seg = tail[s:e]
        for o in range(0, len(seg), 16):
            print("  +%03X  %s" % (o, seg[o:o + 16].hex(" ")))
        return 0

    data = load()
    lv = json.load(open(ROOT / "game" / "assets" / "data" / "levels.json", encoding="utf-8"))

    if args.levels:
        for i in args.levels:
            it = data["levels"][i]
            print("关 %d: %d 条" % (i, len(it["items"])))
            for o in it["items"]:
                print("    row=%2d col=%2d  候选 %s  像素(%d,%d)"
                      % (o["row"], o["col"], o["types"], o["x"], o["y"]))
        return 0

    if args.json:
        OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
        json.dump(data, open(OUT_JSON, "w", encoding="utf-8"),
                  ensure_ascii=False, separators=(",", ":"))
        print("已写", OUT_JSON)
        return 0

    dist = collections.Counter()
    hit = empty = oob = 0
    total = 0
    for l in data["levels"]:
        g = lv["levels"][l["index"]]["grid"]
        for o in l["items"]:
            total += 1
            c = o["col"]                         # col 就是 grid 列索引，不再 +1（2026-12-11 实测核对）
            for t in o["types"]:
                dist[t] += 1
            if c > 11:
                oob += 1
                continue
            ch = g[o["row"]][c]
            if ch == ".":
                empty += 1
            elif ch in "03":
                hit += 1
    print("关数 %d, 掉落点 %d" % (data["count"], total))
    print("每关条数:", [len(l["items"]) for l in data["levels"]])
    print("col 直接落在 0/3 号砖: %d (%.1f%%), 空格 %d, 越界 %d"
          % (hit, 100.0 * hit / total, empty, oob))
    print("候选类型出现次数:", dict(sorted(dist.items())))
    return 0


if __name__ == "__main__":
    sys.exit(main())