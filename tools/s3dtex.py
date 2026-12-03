#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
s3dtex.py —— 丁果 "s2d" 引擎的 .s3dtex 纹理 -> PNG

格式 (逆向结果, 小端):
    u16 version   1 = 8bpp 调色板, 2 = 16bpp RGB565
    u16 flags     0x0001 / 0x4001 / 0x0003 / 0x4003 (用途未知, 与像素格式无关)
    u32 width
    u32 height
    u32 extra     常见为 -1 或 帧/子图数量, 语义未确认
    ---- version 2: width*height 个 u16 RGB565, 行优先
    ---- version 1: 256 个 u16 RGB565 调色板, 之后 width*height 个 u8 索引

透明色: 引擎用每张图左上角像素作为 color key (各文件取值不同:
brick 是 0x0007, ball 是 0x0005, casing 是 0x000e), 所以默认 --key auto
取像素(0,0) 当透明色。

用法:
    python s3dtex.py extracted/res -o extracted/png
    python s3dtex.py "oldgame/Block Breaker (English).app" -o extracted/png
    python s3dtex.py a.s3dtex -o out.png --key none
"""

import argparse
import os
import struct
import sys
from collections import Counter

from PIL import Image


def rgb565(v):
    r = (v >> 11) & 0x1f
    g = (v >> 5) & 0x3f
    b = v & 0x1f
    return (r * 255 // 31, g * 255 // 63, b * 255 // 31)


def parse_header(data):
    version, flags, w, h, extra = struct.unpack_from('<HHIII', data, 0)
    return version, flags, w, h, extra


def decode(data, key='auto', alpha=True):
    """把 s3dtex 字节解成 PIL.Image (RGBA 或 RGB)。"""
    version, flags, w, h, extra = parse_header(data)
    if version == 2:
        need = 16 + w * h * 2
        if len(data) < need:
            raise ValueError('数据不足: 需要 %d, 实际 %d' % (need, len(data)))
        vals = struct.unpack_from('<%dH' % (w * h), data, 16)
        px = [rgb565(v) for v in vals]
        raw_vals = vals
        offset = 16
    elif version == 1:
        need = 16 + 512 + w * h
        if len(data) < need:
            raise ValueError('数据不足: 需要 %d, 实际 %d' % (need, len(data)))
        pal = [rgb565(v) for v in struct.unpack_from('<256H', data, 16)]
        idx = data[16 + 512:16 + 512 + w * h]
        px = [pal[i] for i in idx]
        raw_vals = list(idx)
        offset = 16 + 512
    else:
        raise ValueError('未知的 s3dtex 版本 %d' % version)

    if not alpha:
        img = Image.new('RGB', (w, h))
        img.putdata(px)
        return img, (version, flags, w, h, extra)

    if key == 'auto':
        key_val = raw_vals[0]
    elif key == 'freq':
        # casing 这类图 (0,0) 落在圆角上，真正的色键是场地那块纯色（出现次数最多）
        key_val = Counter(raw_vals).most_common(1)[0][0]
    elif key in (None, 'none'):
        key_val = None
    else:
        key_val = int(key, 0)

    out = []
    for v, c in zip(raw_vals, px):
        out.append(c + (0,) if (key_val is not None and v == key_val) else c + (255,))
    img = Image.new('RGBA', (w, h))
    img.putdata(out)
    return img, (version, flags, w, h, extra)


def convert_file(path, outdir, key='auto', scale=1, alpha=True, verbose=True):
    data = open(path, 'rb').read()
    img, info = decode(data, key, alpha)
    if scale != 1:
        img = img.resize((img.width * scale, img.height * scale), Image.NEAREST)
    os.makedirs(outdir, exist_ok=True)
    name = os.path.splitext(os.path.basename(path))[0] + '.png'
    out = os.path.join(outdir, name)
    img.save(out)
    if verbose:
        v, f, w, h, extra = info
        print('  %-26s %4dx%-4d ver=%d flags=0x%04x extra=%-4s -> %s' % (
            os.path.basename(path), w, h, v, f,
            ('%d' % extra) if extra != 0xffffffff else '-', name))
    return out


def iter_s3dtex(root):
    if os.path.isfile(root):
        yield root
        return
    for dirpath, _dirnames, filenames in os.walk(root):
        for fn in sorted(filenames):
            if fn.lower().endswith('.s3dtex'):
                yield os.path.join(dirpath, fn)


def main(argv=None):
    ap = argparse.ArgumentParser(description='s3dtex -> PNG')
    ap.add_argument('input', help='.s3dtex 文件 / 目录 / 丁果 .app')
    ap.add_argument('-o', '--output', default='extracted/png')
    ap.add_argument('--key', default='auto', help="透明色: auto(默认,取(0,0)) / freq(出现最多的颜色) / none / 0xNNNN")
    ap.add_argument('--no-alpha', action='store_true', help='输出不带 alpha 的 RGB')
    ap.add_argument('--scale', type=int, default=1, help='最近邻放大倍数')
    args = ap.parse_args(argv)

    if args.input.lower().endswith('.app'):
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        from dingoo_app import DingooApp
        app = DingooApp.load(args.input)
        n = 0
        for pak in app.paks:
            outdir = os.path.join(args.output, 'pak_0x%06x' % pak.base)
            print('pak @0x%06x' % pak.base)
            for e in pak.entries:
                if e.name.lower().endswith('.s3dtex'):
                    img, _ = decode(e.data, args.key, not args.no_alpha)
                    os.makedirs(outdir, exist_ok=True)
                    img.save(os.path.join(outdir, os.path.splitext(e.name)[0] + '.png'))
                    n += 1
        print('done, %d textures' % n)
        return

    files = list(iter_s3dtex(args.input))
    if len(files) == 1 and args.output.lower().endswith('.png'):
        img, _ = decode(open(files[0], 'rb').read(), args.key, not args.no_alpha)
        img.save(args.output)
        print('->', args.output)
        return
    for p in files:
        convert_file(p, args.output, args.key, args.scale, not args.no_alpha)


if __name__ == '__main__':
    main()