extends Node2D

## 全通关结局页。
##
## 原版**没有**这一屏：最后一关过关后 `sub_80A0773C` 判 `+0x380 >= +0x37C`（51），直接存档回菜单。
## 这页是补的，素材全部复用现成的，没有新画任何东西：
##   - 大 WIN 取 `chenggong.png` 底部 `#18 (0,207,116×46)`（粉白，同一张图里 #19 是橙红版）
##   - 礼花取同一张图中段那 8 团彩色碎片（`sucessful` 表里的 r4/r7/r8/r10~r14）
##   - 文字按约定走 ttf（`shuzi_a..g` 点阵数字不接）
##
## 底色 / 大 WIN / 四行文字都在 `ending.tscn` 里；这里只跑礼花和按键。

const TITLE_SCENE = "res://scene/title.tscn"
const SCREEN = Vector2(240, 320)

## 8 团礼花碎片的源矩形，全部来自 chenggong.png，
## 和原版 `sucessful` 表里被用到的碎屑 rect 一一对应（r4/r7/r8/r10/r11/r12/r13/r14）。
const CONFETTI: Array[Rect2] = [
	Rect2(62, 46, 25, 21),      # r4
	Rect2(157, 35, 32, 36),     # r7
	Rect2(123, 71, 43, 43),     # r8
	Rect2(42, 71, 47, 42),      # r10
	Rect2(0, 71, 42, 46),       # r11
	Rect2(0, 117, 32, 34),      # r12
	Rect2(32, 116, 47, 42),     # r13
	Rect2(79, 112, 42, 45),     # r14
]

## 一波礼花的节奏照原版 WIN 动画：10 帧 @15.625 fps ≈ 0.64 s，
## 碎屑第 1 帧冒出来、第 6 帧收完，之后只剩字。原版不会淡出，
## 靠「每团寿命不同」制造逐帧减少的效果，所以这里也不写 alpha 渐变。
const BURST_TIME = 0.60         # 单团最长寿命
const BURST_LIFE_MIN = 0.34     # 最短寿命：先飞出来的先消失
const BURST_GAP = 1.35          # 两波之间歇一下，否则满屏碎屑没有间隔感
const PER_BURST = 5             # 每波几团：原版峰值一帧也就 3 团，再多会糊成一坨
const STAGGER = 0.020           # 同波内逐团错开出场，才有「砰」的层次
const ANGLE_JITTER = 0.34       # 角度按圈均分后加一点抖动，纯随机会几团挤在同一个方向

## 爆点：大 WIN 中心。原版碎屑中心落在距字中心 23~74 的环上，
## 这里起爆半径取字边缘，往外推到 78~105，让碎屑落在字外的四周而不是糊在字心。
## 垂直位移压到 72%，向下的那半边再砍到 40% —— 下面还有三行字，碎屑飞到那里太吵。
const START_R_MIN = 52.0
const START_R_MAX = 66.0
const RADIUS_MIN = 78.0
const RADIUS_MAX = 105.0
const SPREAD_Y = 0.72
const SPREAD_Y_DOWN = 0.40


var tex: Texture2D
var t = 0.0
var burstT = 0.0
var rng = RandomNumberGenerator.new()
var parts: Array = []

@onready var winSprite: Sprite2D = $Win
@onready var confetti: Node2D = $Confetti
@onready var titleLabel: Label = $Title
@onready var stagesLabel: Label = $Stages
@onready var scoreLabel: Label = $Score
@onready var pressLabel: Label = $Press

func _ready() -> void:
	UI.applyTo(self)
	tex = winSprite.texture
	titleLabel.text = I18n.t("ending.title")
	stagesLabel.text = I18n.t("ending.stages", [Save.LEVEL_COUNT, Save.LEVEL_COUNT])
	scoreLabel.text = I18n.t("ending.score", [totalScore()])
	pressLabel.text = I18n.t("ending.press")
	confetti.draw.connect(drawConfetti)
	rng.randomize()
	newBurst()
	burstT = BURST_GAP           # 进页面立刻炸第一波


## 大 WIN 的屏幕中心（region + scale 换算，centered=false）
func winCenter() -> Vector2:
	var size := winSprite.region_rect.size * winSprite.scale
	return winSprite.position + size * 0.5


## 炸一波：每团从字边缘朝一个随机方向飞出去，寿命各不相同。
func newBurst() -> void:
	var c := winCenter()
	for i in PER_BURST:
		var ang := TAU * (float(i) + 0.5) / float(PER_BURST) \
				+ rng.randf_range(-ANGLE_JITTER, ANGLE_JITTER)
		var sy := sin(ang)
		parts.append({
			"ri": rng.randi_range(0, CONFETTI.size() - 1),
			"c": c,
			"dx": cos(ang),
			"dy": sy * (SPREAD_Y_DOWN if sy > 0.0 else SPREAD_Y),
			"r0": rng.randf_range(START_R_MIN, START_R_MAX),
			"r1": rng.randf_range(RADIUS_MIN, RADIUS_MAX),
			"life": rng.randf_range(BURST_LIFE_MIN, BURST_TIME),
			"age": -float(i) * STAGGER,      # 负年龄 = 还没出场
		})


## 所有已解锁关卡的最高分之和
func totalScore() -> int:
	if Save == null:
		return 0
	var sum = 0
	for v in Save.high:
		if v > 0:
			sum += v
	return sum


func _process(delta: float) -> void:
	t += delta
	burstT += delta
	if burstT >= BURST_GAP:
		burstT = 0.0
		newBurst()

	for i in range(parts.size() - 1, -1, -1):
		var q: Dictionary = parts[i]
		q["age"] = float(q["age"]) + delta
		if float(q["age"]) >= float(q["life"]):
			parts.remove_at(i)
	pressLabel.visible = fmod(t, 1.2) < 0.8
	confetti.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# 进入本页那一次按键会顺带落进来，等一下再收
	if t < 0.5:
		return
	var mouseClick = event is InputEventMouseButton \
		and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if event.is_action_pressed("launch") or event.is_action_pressed("pause") \
			or event.is_action_pressed("ui_accept") or mouseClick:
		get_viewport().set_input_as_handled()
		goTitle()


func goTitle() -> void:
	var err = get_tree().change_scene_to_file(TITLE_SCENE)
	if err != OK:
		push_error("ending.gd: 打不开 %s (%d)" % [TITLE_SCENE, err])


## 礼花画在独立图层上，垫在大 WIN 之上、四行文字之下：
## 原版每帧就是「WIN 先画、碎屑后画覆盖上去」，所以碎屑压在字上，
## 但结局页多出来的几行文字要在最上层才看得清。
func drawConfetti() -> void:
	if tex == null:
		return
	for q in parts:
		var age: float = q["age"]
		if age < 0.0:
			continue
		var k := clampf(age / float(q["life"]), 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)        # easeOutCubic：先快后慢
		var r := lerpf(float(q["r0"]), float(q["r1"]), e)
		var p: Vector2 = q["c"] + Vector2(float(q["dx"]) * r, float(q["dy"]) * r)
		var src: Rect2 = CONFETTI[int(q["ri"])]
		confetti.draw_texture_rect_region(tex,
			Rect2(p - src.size * 0.5, src.size), src,
			Color(1, 1, 1, 1))