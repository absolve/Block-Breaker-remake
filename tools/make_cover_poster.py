#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""B 站封面（街机海报版）：左边文案、右边带霓虹框的实机画面。

和 make_cover.py 那两版（整屏大字压在像素底图上）构图完全不同：
这一版主体是**真实游戏画面**，文字排成左栏，适合「重制介绍」这类视频。

用法：
    python tools/make_cover_poster.py

字体固定用 game/assets/font/AlibabaPuHuiTi-3-85-Bold.ttf（和游戏内一致），
实机截图是 docs/media/cover/shot_lv23.png（第 23 关跑了一小会儿、砖块还满，
`--auto --shotframe=150` 截的 240×320 原尺寸），成品 1920×1080 输出到
docs/media/cover/cover_c.png。

文案只留三层：经典复刻 / 打砖块 + BLOCK BREAKER / GODOT 全流程重制，
不写关卡数量、不写引擎版本号，也不把平台（J2ME、丁果）写进画面。
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT_PATH = ROOT / "game" / "assets" / "font" / "AlibabaPuHuiTi-3-85-Bold.ttf"
COVER_DIR = ROOT / "docs" / "media" / "cover"
SHOT_PATH = COVER_DIR / "shot_lv23.png"
OUT_PATH = COVER_DIR / "cover_c.png"

W, H = 1920, 1080
CYAN = (70, 226, 255)
MAGENTA = (255, 82, 168)
INK = (6, 4, 16)


def font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT_PATH), size)


def text_width(text: str, fnt: ImageFont.FreeTypeFont, spacing: int = 0) -> int:
    total = sum(fnt.getlength(ch) for ch in text)
    return int(total + spacing * max(0, len(text) - 1))


def draw_spaced(layer: Image.Image, center_x: int, top_y: int, text: str,
                fnt: ImageFont.FreeTypeFont, spacing: int, fill,
                stroke_width: int = 0, stroke_fill=None) -> None:
    """按字距逐字绘制，整体居中于 center_x，按 top_y 对齐字顶。"""
    d = ImageDraw.Draw(layer)
    x = center_x - text_width(text, fnt, spacing) / 2
    for ch in text:
        d.text((x, top_y), ch, font=fnt, fill=fill,
               stroke_width=stroke_width, stroke_fill=stroke_fill)
        x += fnt.getlength(ch) + spacing


def backdrop() -> Image.Image:
    """深色底：竖向渐变 + 像素网格 + 两团霓虹光。"""
    img = Image.new("RGBA", (W, H), (10, 10, 20, 255))
    d = ImageDraw.Draw(img)
    top = (10, 10, 22, 255)
    bottom = (26, 14, 44, 255)
    for y in range(H):
        t = y / (H - 1)
        d.line([(0, y), (W, y)], fill=tuple(
            int(top[i] + (bottom[i] - top[i]) * t) for i in range(4)))

    # 像素网格：32px 一格，很淡
    grid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    for x in range(0, W, 32):
        gd.line([(x, 0), (x, H)], fill=(120, 170, 255, 10))
    for y in range(0, H, 32):
        gd.line([(0, y), (W, y)], fill=(120, 170, 255, 10))
    img = Image.alpha_composite(img, grid)

    # 两团光：左上青、右下品红
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((-260, -300, 780, 620), fill=CYAN + (44,))
    gd.ellipse((1180, 520, 2200, 1420), fill=MAGENTA + (46,))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(140)))
    return img


def screen(shot: Image.Image, scale: int = 2, angle: float = -3.0) -> Image.Image:
    """把 240×320 的实机画面做成一块带霓虹框、扫描线和外发光的屏幕。"""
    sw, sh = shot.width * scale, shot.height * scale
    bezel = 14
    pad = 40                                   # 留给外发光

    face = shot.resize((sw, sh), Image.NEAREST).convert("RGBA")

    # 扫描线：每 3 行压一条半透明黑
    lines = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lines)
    for y in range(0, sh, 3):
        ld.line([(0, y), (sw, y)], fill=(0, 0, 0, 46))
    face = Image.alpha_composite(face, lines)

    # 屏幕四角压暗，像老显示器
    vign = Image.new("L", (sw, sh), 0)
    vd = ImageDraw.Draw(vign)
    vd.ellipse((-sw * 0.25, -sh * 0.25, sw * 1.25, sh * 1.25), fill=255)
    vign = vign.filter(ImageFilter.GaussianBlur(90))
    dark = Image.new("RGBA", (sw, sh), (0, 0, 0, 120))
    face = Image.composite(face, Image.alpha_composite(face, dark), vign)

    # 四角切成小圆角，和外框的圆角对上，不然方角画面会从框角里露出来
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius=8, fill=255)
    face.putalpha(ImageChops.multiply(face.getchannel("A"), mask))

    canvas = Image.new("RGBA", (sw + bezel * 2 + pad * 2, sh + bezel * 2 + pad * 2), (0, 0, 0, 0))

    # 外发光
    halo = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    hd.rounded_rectangle((pad, pad, pad + sw + bezel * 2, pad + sh + bezel * 2),
                         radius=26, fill=CYAN + (150,))
    canvas = Image.alpha_composite(canvas, halo.filter(ImageFilter.GaussianBlur(26)))

    # 边框 + 屏幕
    frame = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.rounded_rectangle((pad, pad, pad + sw + bezel * 2, pad + sh + bezel * 2),
                         radius=26, fill=(16, 20, 38, 255), outline=CYAN + (230,), width=4)
    canvas = Image.alpha_composite(canvas, frame)
    canvas.alpha_composite(face, (pad + bezel, pad + bezel))

    # 屏幕内沿一圈更亮的高光
    edge = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ed = ImageDraw.Draw(edge)
    ed.rounded_rectangle((pad + bezel - 3, pad + bezel - 3,
                          pad + bezel + sw + 3, pad + bezel + sh + 3),
                         radius=6, outline=(255, 255, 255, 60), width=2)
    canvas = Image.alpha_composite(canvas, edge)

    return canvas.rotate(angle, resample=Image.NEAREST, expand=False)


def main() -> None:
    shot = Image.open(SHOT_PATH).convert("RGBA")
    img = backdrop()

    # 右侧屏幕（垂直居中）
    scr = screen(shot, scale=2)
    img.alpha_composite(scr, (1060, 126))

    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # 左上角小标（左沿对齐主标，短文案不能居中，否则会缩进进去）
    label = "经典复刻"
    f_label = font(52)
    draw_spaced(layer, 96 + text_width(label, f_label, 6) / 2, 190, label, f_label, 6,
                CYAN + (255,), stroke_width=6, stroke_fill=INK + (235,))

    # 主标题
    title = "打砖块"
    f_title = font(250)
    tw = text_width(title, f_title, 4)
    draw_spaced(layer, 480, 290, title, f_title, 4, (255, 255, 255, 255),
                stroke_width=20, stroke_fill=INK + (255,))
    # 主标双色外发光
    halo = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw_spaced(halo, 480, 290, title, f_title, 4, CYAN + (170,),
                stroke_width=14, stroke_fill=CYAN + (170,))
    img = Image.alpha_composite(img, halo.filter(ImageFilter.GaussianBlur(34)))
    halo2 = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw_spaced(halo2, 480, 290, title, f_title, 4, MAGENTA + (120,),
                stroke_width=10, stroke_fill=MAGENTA + (120,))
    shifted = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shifted.alpha_composite(halo2, (16, 12))
    img = Image.alpha_composite(img, shifted.filter(ImageFilter.GaussianBlur(26)))

    # 英文副标
    draw_spaced(layer, 480, 630, "BLOCK BREAKER", font(76), 14, (255, 255, 255, 252),
                stroke_width=10, stroke_fill=INK + (240,))

    # 分隔线
    d = ImageDraw.Draw(layer)
    d.line([(96, 776), (864, 776)], fill=CYAN + (170,), width=4)

    # 底部角标（不写引擎版本号，免得以后升级还要重出图；避开和上面重复的「复刻」）
    draw_spaced(layer, 480, 846, "GODOT 全流程重制", font(38), 2,
                CYAN + (230,), stroke_width=5, stroke_fill=INK + (220,))

    img = Image.alpha_composite(img, layer)
    img.convert("RGB").save(OUT_PATH, quality=95)
    print("生成：", OUT_PATH)


if __name__ == "__main__":
    main()