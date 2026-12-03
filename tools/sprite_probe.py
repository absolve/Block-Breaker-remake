"""贴图核对工具：放大、拼图、按行切分、找词块边界。

逆向界面时靠它把「文字条」贴图的每一行 / 每个词的像素范围量出来，
再照着这些数字在 Godot 里画，避免靠目测猜坐标。

用法（在仓库根目录）:
    python tools/sprite_probe.py zoom 6 cdwz suo          # 放大 6 倍存图
    python tools/sprite_probe.py sheet                     # 默认 UI 贴图拼一张对照表
    python tools/sprite_probe.py sheet bt cdwz xzgk        # 指定贴图拼图
    python tools/sprite_probe.py rows cdwz 8 bt 5          # 按行打印包围盒（图名 行数 成对给）
    python tools/sprite_probe.py cols cdwz 7 --rows 8      # 打印某行的逐列占用与词块

产物统一落在 extracted/ui_preview/（已被 .gitignore 忽略），不会污染 Godot 工程。
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "game" / "assets" / "sprite"
OUT = ROOT / "extracted" / "ui_preview"

ALPHA_MIN = 8           # 视为「有像素」的 alpha 阈值，原版贴图边缘很淡
DEFAULT_SHEET = [
    "splashbg", "gamelogo", "menuui", "bt", "bzwz", "cdwz", "djwz",
    "ksks", "shengyin", "xzgk", "xzgk_a", "xuankuang", "xuankuang_a",
    "xuankuang_b", "xuankuang_c", "xuankuang_d", "bjkuang_a", "bjkuang_b",
    "bjkuang_c", "bjkuang_d", "bjkuang_e", "suo", "jiantou", "daoju",
    "item1", "gunzi",
]


def load(name):
    p = SRC / f"{name}.png"
    if not p.exists():
        print(f"missing {name}")
        return None
    return Image.open(p).convert("RGBA")


def cmd_zoom(scale, names):
    OUT.mkdir(parents=True, exist_ok=True)
    for n in names:
        im = load(n)
        if im is None:
            continue
        big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        # 铺一层深灰底，透明区才看得见轮廓
        bg = Image.new("RGBA", big.size, (40, 40, 46, 255))
        bg.alpha_composite(big)
        dst = OUT / f"{n}_x{scale}.png"
        bg.save(dst)
        print(dst, im.size)


def cmd_sheet(names, scale=2, pad=8, label=14, maxw=900):
    OUT.mkdir(parents=True, exist_ok=True)
    imgs = []
    for n in names:
        im = load(n)
        if im is None:
            continue
        imgs.append((n, im.resize((im.width * scale, im.height * scale), Image.NEAREST)))
    if not imgs:
        return

    rows, cur, curw = [], [], 0
    for n, im in imgs:
        w = im.width + pad
        if curw + w > maxw and cur:
            rows.append(cur)
            cur, curw = [], 0
        cur.append((n, im))
        curw += w
    if cur:
        rows.append(cur)

    h = sum(max(im.height for _, im in r) + label + pad for r in rows) + pad
    sheet = Image.new("RGBA", (maxw, h), (24, 24, 28, 255))
    d = ImageDraw.Draw(sheet)
    y = pad
    for r in rows:
        x = pad
        rowh = max(im.height for _, im in r)
        for n, im in r:
            sheet.alpha_composite(im, (x, y + label))
            d.text((x, y), f"{n} {im.width // scale}x{im.height // scale}", fill=(255, 220, 120, 255))
            x += im.width + pad
        y += rowh + label + pad

    dst = OUT / "ui_sheet.png"
    sheet.save(dst)
    print(dst, sheet.size)


def _row_box(px, w, y0, y1):
    xmin, xmax, ymin, ymax = w, -1, y1, -1
    for y in range(y0, y1):
        for x in range(w):
            if px[x, y][3] > ALPHA_MIN:
                xmin = min(xmin, x)
                xmax = max(xmax, x)
                ymin = min(ymin, y)
                ymax = max(ymax, y)
    return xmin, xmax, ymin, ymax


def cmd_rows(pairs):
    for name, nrows in pairs:
        im = load(name)
        if im is None:
            continue
        w, h = im.size
        px = im.load()
        step = h // nrows
        print(f"== {name} {w}x{h} → {nrows} 行，每行高 {h / nrows:.2f}")
        for r in range(nrows):
            y0, y1 = r * step, min((r + 1) * step, h)
            xmin, xmax, ymin, ymax = _row_box(px, w, y0, y1)
            if xmax < 0:
                print(f"   行{r}: 空")
            else:
                print(f"   行{r}: x={xmin}..{xmax} (宽 {xmax - xmin + 1})"
                      f"  y={ymin}..{ymax} (高 {ymax - ymin + 1})")


def cmd_cols(name, row, nrows, gap=2):
    im = load(name)
    if im is None:
        return
    w, h = im.size
    px = im.load()
    step = h // nrows
    y0 = row * step
    y1 = min(y0 + step, h)
    cols = ["|" if any(px[x, y][3] > ALPHA_MIN for y in range(y0, y1)) else "." for x in range(w)]
    print(f"{name} 行 {row}   y={y0}..{y1}   (每 10 列一个标尺)")
    print("   " + "".join(str((x // 10) % 10) if x % 10 == 0 else " " for x in range(w)))
    print("   " + "".join(cols))

    segs, start = [], None
    for x, c in enumerate(cols):
        if c == "|" and start is None:
            start = x
        elif c == "." and start is not None:
            segs.append((start, x - 1))
            start = None
    if start is not None:
        segs.append((start, w - 1))
    merged = []
    for a, b in segs:
        if merged and a - merged[-1][1] <= gap:      # 间隙很小视为同一个词
            merged[-1] = (merged[-1][0], b)
        else:
            merged.append((a, b))
    print("   词块:", ", ".join(f"{a}..{b}" for a, b in merged))


def main(argv):
    if not argv:
        print(__doc__)
        return 1
    cmd, rest = argv[0], argv[1:]

    if cmd == "zoom":
        if len(rest) < 2:
            print("用法: zoom <倍数> <图名...>")
            return 1
        cmd_zoom(int(rest[0]), rest[1:])
    elif cmd == "sheet":
        cmd_sheet(rest or DEFAULT_SHEET)
    elif cmd == "rows":
        if len(rest) < 2 or len(rest) % 2:
            print("用法: rows <图名> <行数> [<图名> <行数> ...]")
            return 1
        cmd_rows([(rest[i], int(rest[i + 1])) for i in range(0, len(rest), 2)])
    elif cmd == "cols":
        if len(rest) < 2:
            print("用法: cols <图名> <行号> [--rows 总行数]")
            return 1
        name, row = rest[0], int(rest[1])
        nrows = 1
        if "--rows" in rest:
            nrows = int(rest[rest.index("--rows") + 1])
        cmd_cols(name, row, nrows)
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))