#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""B 站视频封面生成器：底图 + 阿里普惠体居中排版。

用法：
    python tools/make_cover.py

字体固定用 game/assets/font/AlibabaPuHuiTi-3-85-Bold.ttf（与游戏内一致），
底图放在 docs/media/cover/ 下，成品也输出到那里（1920x1080，B 站推荐 16:9）。
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT_PATH = ROOT / "game" / "assets" / "font" / "AlibabaPuHuiTi-3-85-Bold.ttf"
OUT_DIR = ROOT / "docs" / "media" / "cover"
W, H = 1920, 1080


def font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT_PATH), size)


def text_width(text: str, fnt: ImageFont.FreeTypeFont, spacing: int = 0) -> int:
    total = sum(fnt.getlength(ch) for ch in text)
    return int(total + spacing * max(0, len(text) - 1))


def draw_spaced(layer: Image.Image, center_x: int, top_y: int, text: str,
                fnt: ImageFont.FreeTypeFont, spacing: int, fill, stroke_width=0,
                stroke_fill=None) -> None:
    """按字距逐字绘制，居中于 center_x，返回时按 top_y 对齐字顶。"""
    draw = ImageDraw.Draw(layer)
    x = center_x - text_width(text, fnt, spacing) / 2
    for ch in text:
        draw.text((x, top_y), ch, font=fnt, fill=fill,
                  stroke_width=stroke_width, stroke_fill=stroke_fill)
        x += fnt.getlength(ch) + spacing


def glow(layer: Image.Image, radius: int, strength: float) -> Image.Image:
    """把图层整体模糊成光晕，强度靠 alpha 缩放控制。"""
    blurred = layer.filter(ImageFilter.GaussianBlur(radius))
    if strength != 1.0:
        alpha = blurred.getchannel("A").point(lambda v: int(v * strength))
        blurred.putalpha(alpha)
    return blurred


def build(bg_path: Path, out_name: str, *, title: str, subtitle: str,
          tagline: str, glow_color, title_y: int, sub_y: int, tag_y: int,
          title_size: int = 252, title_fill=(255, 255, 255, 255)) -> Path:
    bg = Image.open(bg_path).convert("RGBA").resize((W, H), Image.LANCZOS)

    # 中心压暗一点点，保证白字有底
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    sd.rectangle((0, 0, W, H), fill=(0, 0, 0, 55))
    bg = Image.alpha_composite(bg, shade)

    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    f_sub = font(60)
    f_title = font(title_size)
    f_tag = font(44)

    # 中文主标：白色 + 粗黑描边
    draw_spaced(layer, W // 2, title_y, title, f_title, 6,
                title_fill, stroke_width=18, stroke_fill=(5, 3, 14, 255))
    # 英文副标：白字黑边，放主标下方，压在任何背景上都读得出来
    draw_spaced(layer, W // 2, sub_y, subtitle, f_sub, 22,
                (255, 255, 255, 250), stroke_width=6, stroke_fill=(0, 0, 0, 240))
    # 底部说明（可留空，只出主标 + 英文两行）
    if tagline:
        draw_spaced(layer, W // 2, tag_y, tagline, f_tag, 8,
                    (255, 255, 255, 245), stroke_width=6, stroke_fill=(0, 0, 0, 220))

    # 主标外发光
    halo = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw_spaced(halo, W // 2, title_y, title, f_title, 6,
                glow_color[:3] + (160,), stroke_width=12, stroke_fill=glow_color[:3] + (160,))
    bg = Image.alpha_composite(bg, glow(halo, 40, 0.9))
    bg = Image.alpha_composite(bg, layer)

    out = OUT_DIR / out_name
    bg.convert("RGB").save(out, quality=95)
    return out


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    jobs = [
        (OUT_DIR / "bg_neon.png", "cover_a.png",
         dict(title="打砖块", subtitle="BLOCK BREAKER",
              tagline="J2ME 经典重制 · Godot 4 全流程",
              glow_color=(80, 220, 255),
              title_y=330, sub_y=650, tag_y=792)),
        (OUT_DIR / "bg_arcade.png", "cover_b.png",
         dict(title="打砖块", subtitle="BLOCK BREAKER",
              tagline="",
              glow_color=(255, 170, 60),
              title_size=200,
              title_y=512, sub_y=782, tag_y=830)),
    ]
    for bg, name, kw in jobs:
        if not bg.exists():
            print(f"跳过（缺底图）：{bg}")
            continue
        print("生成：", build(bg, name, **kw))


if __name__ == "__main__":
    main()