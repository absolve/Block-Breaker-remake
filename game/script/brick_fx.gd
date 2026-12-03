class_name BrickFx
extends Node2D

## 砖块碎裂动画播放器。
##
## 原版不是「一块砖换一张图」，而是撞碎时在 `sub_80A093FC(screen, 变体, x, y)` 里
## 从 `brick.bin` 的 6 套爆炸序列中挑一套，逐帧画在砖块位置上（见 docs 3.4.2 末尾）。
## 这里就是那套播放器：数据全部来自 `frames.json` 的 `brick.groups` / `brick.anims`。

const FRAME_TIME := 0.05        # 一帧 3 个 64Hz tick ≈ 47 ms，取 50 ms 手感和原版接近

var tex: Texture2D
var frames: Array = []          # 组号 → {rect: Rect2, off: Vector2}
var anims: Array = []           # 变体号 → [组号, 组号, ...]
var _live: Array = []           # 正在播的 {pos: Vector2, groups: Array, t: float}


func setup(t: Texture2D, group_frames: Array, anim_list: Array) -> void:
	tex = t
	frames = group_frames
	anims = anim_list


## pos 用原版的落点公式：网格原点 + (列*19+9, 行*10+1)
func play(pos: Vector2, variant: int) -> void:
	if variant < 0 or variant >= anims.size():
		return
	var groups: Array = anims[variant]
	if groups.is_empty():
		return
	_live.append({"pos": pos, "groups": groups, "t": 0.0})


func _process(delta: float) -> void:
	if _live.is_empty():
		return
	var keep: Array = []
	for e in _live:
		var t: float = float(e["t"]) + delta
		e["t"] = t
		var groups: Array = e["groups"]
		if t < FRAME_TIME * float(groups.size()):
			keep.append(e)
	_live = keep
	queue_redraw()


func _draw() -> void:
	if tex == null:
		return
	for e in _live:
		var groups: Array = e["groups"]
		var idx: int = int(float(e["t"]) / FRAME_TIME)
		if idx < 0 or idx >= groups.size():
			continue
		var g: int = int(groups[idx])
		if g < 0 or g >= frames.size():
			continue
		var fr: Dictionary = frames[g]
		var r: Rect2 = fr["rect"]
		var pos: Vector2 = (e["pos"] as Vector2) + (fr["off"] as Vector2)
		draw_texture_rect_region(tex, Rect2(pos, r.size), r)