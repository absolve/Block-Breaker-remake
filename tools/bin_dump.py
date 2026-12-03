#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
bin_dump.py —— 丁果游戏里那些小 .bin 数据表的快速查看器

已确认的部分 (ball/racket/brick/item/failed/sucessful.bin 都一样):
    u16 version (常见 1)
    u16 count
    count × 4 字节记录   (u8 × 4, 疑似 [type, w, h, param])
    之后是变长记录区, 形如 [n][n × {s8 x, s8 y, ...}] 的动画/偏移表, 尚未完全拆解

用法:
    python bin_dump.py extracted/res/pak_0x250000/ball.bin
    python bin_dump.py extracted/res/pak_0x250000/brick.bin --rec 4 --table-only
"""

import argparse
import os
import struct
import sys


def dump(path, rec=4, table_only=False, skip=4):
    data = open(path, 'rb').read()
    print('== %s  (%d bytes)' % (os.path.basename(path), len(data)))
    if len(data) < 4:
        print(data.hex())
        return
    ver, count = struct.unpack_from('<HH', data, 0)
    print('header: version=%d count=%d' % (ver, count))
    end = skip + count * rec
    if count and rec and end <= len(data) + rec:
        print('table: %d × %d bytes @0x%x' % (count, rec, skip))
        for i in range(count):
            o = skip + i * rec
            chunk = data[o:o + rec]
            if len(chunk) < rec:
                break
            as_u8 = list(chunk)
            as_s8 = [b - 256 if b > 127 else b for b in chunk]
            if rec == 4:
                as_u16 = list(struct.unpack('<HH', chunk))
                print('  [%2d] u8=%-18s s8=%-20s u16=%s' % (
                    i, as_u8, as_s8, ['0x%04x' % v for v in as_u16]))
            else:
                print('  [%2d] u8=%-24s s8=%s' % (i, as_u8, as_s8))
        if table_only:
            return
        rest = data[end:]
        print('rest: %d bytes @0x%x' % (len(rest), end))
        for i in range(0, len(rest), 16):
            row = rest[i:i + 16]
            print('  %04x  %-47s %s' % (end + i, ' '.join('%02x' % b for b in row),
                  ''.join(chr(b) if 32 <= b < 127 else '.' for b in row)))
    else:
        print('无法按 header 解析, 直接 hexdump:')
        for i in range(0, len(data), 16):
            row = data[i:i + 16]
            print('  %04x  %-47s %s' % (i, ' '.join('%02x' % b for b in row),
                  ''.join(chr(b) if 32 <= b < 127 else '.' for b in row)))


def main(argv=None):
    ap = argparse.ArgumentParser(description='小 .bin 数据表查看')
    ap.add_argument('paths', nargs='+')
    ap.add_argument('--rec', type=int, default=4)
    ap.add_argument('--table-only', action='store_true')
    args = ap.parse_args(argv)
    for p in args.paths:
        dump(p, args.rec, args.table_only)
        print()


if __name__ == '__main__':
    main()