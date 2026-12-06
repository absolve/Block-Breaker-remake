"""把原版帧表烘焙成 Godot 能直接播的资源。

原版的 WIN / 失败结算动画是「一帧一组，每组由若干块拼起来」（draw_group 循环里
逐块 blit）。AnimatedSprite2D 一帧只能挂一张贴图，所以这里先按锚点把每组拼成
一张合成图，再把整段动画切成横向条带，最后包成 SpriteFrames 资源
（每帧一个 AtlasTexture，直接切条带）。

道具和背景本来是「平铺图集 / 多张整图」，不需要烘焙，这里顺手一起生成
SpriteFrames，让场景里一个 AnimatedSprite2D 就能切图。

用法：python tools/bake_sprites.py
输出：
    game/assets/sprite/result_win.png        成功动画条带（11 帧）
    game/assets/sprite/result_fail.png       失败动画条带（11 帧）
    game/assets/sprite/result_frames.tres    win / fail 两条动画
    game/assets/sprite/item_frames.tres      t0..t13 十四个道具图标
    game/assets/sprite/bg_frames.tres        bg 一条动画，5 张背景
"""

import json
import math
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPRITE = os.path.join(ROOT, "game", "assets", "sprite")
DATA = os.path.join(ROOT, "game", "assets", "data", "frames.json")

# 原版步进是「每步 1 帧」，帧率约 15.625 fps（见 docs/code-analysis.md §8 的球速反推），
# 10~11 步 ≈ 0.64~0.70 秒，本来就看得见 —— 所以这里直接按原版帧率放，不再刻意放慢。
ANIM_SPEED = 15.625

# (frames.json 里的表名, 图集文件, 输出条带, 动画名)
RESULT_SHEETS = [
    ("sucessful", "chenggong.png", "result_win.png", "win"),
    ("failed", "shibai.png", "result_fail.png", "fail"),
]


def load_tables():
    with open(DATA, encoding="utf-8") as fp:
        return json.load(fp)


def group_parts(data, sheet_name):
    """按步表顺序取出每一帧要拼的块：[[(rect, dx, dy), ...], ...]。

    步表是 steps[0] = [[组号, 帧数], ...]，两张表都是「一帧一步、每步一组」，
    帧数恒为 1，所以一个组号就是一帧。
    """
    sheet = data[sheet_name]
    rects = sheet["rects"]
    groups = sheet["groups"]
    parts = []
    for step in sheet["steps"][0]:
        gi = int(step[0])
        parts.append([(rects[int(f[0])], int(f[2]), int(f[3])) for f in groups[gi]])
    return parts


def bounds(frames):
    """所有帧里块相对锚点铺开的最大外扩量（左/上取绝对值，右/下取正）。"""
    left = top = right = bottom = 0
    for parts in frames:
        for (x, y, w, h), dx, dy in parts:
            left = min(left, dx)
            top = min(top, dy)
            right = max(right, dx + w)
            bottom = max(bottom, dy + h)
    return left, top, right, bottom


def bake_sheet(frames, src, size, anchor):
    """把每帧的块叠成一张合成图，返回横向条带。"""
    width, height = size
    strip = Image.new("RGBA", (width * len(frames), height), (0, 0, 0, 0))
    for i, parts in enumerate(frames):
        canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        for (x, y, w, h), dx, dy in parts:
            piece = src.crop((x, y, x + w, y + h))
            canvas.alpha_composite(piece, (anchor[0] + dx, anchor[1] + dy))
        strip.paste(canvas, (i * width, 0))
    return strip


def tres_header(load_steps):
    return '[gd_resource type="SpriteFrames" load_steps=%d format=3]\n\n' % load_steps


def tres_anim(name, frame_refs, speed, loop=False):
    """frame_refs 是 [SubResource("...")] 或 [ExtResource("...")]，每个元素一帧。"""
    lines = ["{", '"frames": [{']
    blobs = []
    for ref in frame_refs:
        blobs.append('"duration": 1.0,\n"texture": %s' % ref)
    lines.append("}, {\n".join(blobs))
    lines.append('}],')
    lines.append('"loop": %s,' % ("true" if loop else "false"))
    lines.append('"name": &"%s",' % name)
    lines.append('"speed": %s' % speed)
    lines.append("}")
    body = "\n".join(lines)
    return body


def write_result_frames(sheets, width, height):
    """两张条带 → 一个 SpriteFrames（动画 win / fail）。"""
    ext = []
    subs = []
    anims = []
    for i, (name, png, count) in enumerate(sheets):
        eid = "tex_%d" % i
        ext.append('[ext_resource type="Texture2D" path="res://assets/sprite/%s" id="%s"]'
                   % (png, eid))
        refs = []
        for f in range(count):
            sid = "atlas_%s_%d" % (name, f)
            subs.append('[sub_resource type="AtlasTexture" id="%s"]\natlas = ExtResource("%s")\n'
                        'region = Rect2(%d, 0, %d, %d)' % (sid, eid, f * width, width, height))
            refs.append('SubResource("%s")' % sid)
        anims.append(tres_anim(name, refs, "%.4f" % ANIM_SPEED))

    load_steps = 1 + len(ext) + len(subs)
    text = tres_header(load_steps)
    text += "\n".join(ext) + "\n\n"
    text += "\n\n".join(subs) + "\n\n"
    text += "[resource]\nanimations = [" + ", ".join(anims) + "]\n"
    path = os.path.join(SPRITE, "result_frames.tres")
    with open(path, "w", encoding="utf-8", newline="\n") as fp:
        fp.write(text)
    return path


def write_item_frames():
    """item.png（370×22，14 格 × 26px）→ t0..t13 十四条单帧动画。"""
    ext = ['[ext_resource type="Texture2D" path="res://assets/sprite/item.png" id="tex_item"]']
    subs = []
    anims = []
    for t in range(14):
        sid = "atlas_item_%d" % t
        subs.append('[sub_resource type="AtlasTexture" id="%s"]\natlas = ExtResource("tex_item")\n'
                    'region = Rect2(%d, 0, 26, 22)' % (sid, t * 26))
        anims.append(tres_anim("t%d" % t, ['SubResource("%s")' % sid], "1.0"))

    text = tres_header(1 + len(ext) + len(subs))
    text += "\n".join(ext) + "\n\n"
    text += "\n\n".join(subs) + "\n\n"
    text += "[resource]\nanimations = [" + ", ".join(anims) + "]\n"
    path = os.path.join(SPRITE, "item_frames.tres")
    with open(path, "w", encoding="utf-8", newline="\n") as fp:
        fp.write(text)
    return path


BG_NAMES = ["beijing_a", "beijing_b", "beijing_c", "beijing_d", "beijing_e"]


def write_bg_frames():
    """5 张背景整图 → 一条 bg 动画（帧号就是原版 +0x1E0 的背景索引）。"""
    ext = []
    refs = []
    for i, n in enumerate(BG_NAMES):
        eid = "tex_bg_%d" % i
        ext.append('[ext_resource type="Texture2D" path="res://assets/sprite/%s.png" id="%s"]'
                   % (n, eid))
        refs.append('ExtResource("%s")' % eid)

    text = tres_header(1 + len(ext))
    text += "\n".join(ext) + "\n\n"
    text += "[resource]\nanimations = [" + tres_anim("bg", refs, "1.0") + "]\n"
    path = os.path.join(SPRITE, "bg_frames.tres")
    with open(path, "w", encoding="utf-8", newline="\n") as fp:
        fp.write(text)
    return path


def main():
    data = load_tables()

    baked = []
    for sheet_name, tex_name, out_name, anim_name in RESULT_SHEETS:
        frames = group_parts(data, sheet_name)
        if sheet_name == "sucessful":
            # 原版播完最后一组就整张字清掉（状态切到 16/17 的选项页），
            # 这里补一个全透明帧，播到它字自然消失，AnimatedSprite2D 收尾帧也就对上了。
            frames.append([])
        src = Image.open(os.path.join(SPRITE, tex_name)).convert("RGBA")
        baked.append((anim_name, out_name, frames, src))

    left = top = right = bottom = 0
    for _, _, frames, _ in baked:
        l, t, r, b = bounds(frames)
        left, top, right, bottom = min(left, l), min(top, t), max(right, r), max(bottom, b)
    # 锚点放在画布正中，AnimatedSprite2D 的 centered 才能直接对上原版 (120, 108)。
    half_w = max(-left, right)
    half_h = max(-top, bottom)
    width = int(math.ceil(half_w)) * 2
    height = int(math.ceil(half_h)) * 2
    anchor = (width // 2, height // 2)

    sheets = []
    for anim_name, out_name, frames, src in baked:
        strip = bake_sheet(frames, src, (width, height), anchor)
        strip.save(os.path.join(SPRITE, out_name))
        sheets.append((anim_name, out_name, len(frames)))
        print("  %-20s %d 帧 × %dx%d" % (out_name, len(frames), width, height))
    print("  画布 %dx%d，锚点 %s" % (width, height, anchor))

    print("  " + os.path.basename(write_result_frames(sheets, width, height)))
    print("  " + os.path.basename(write_item_frames()))
    print("  " + os.path.basename(write_bg_frames()))


if __name__ == "__main__":
    print("[bake] 生成结算条带与 SpriteFrames：")
    main()