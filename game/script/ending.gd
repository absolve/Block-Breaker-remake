extends Node2D

## 全通关结局页。
##
## 原版**没有**这一屏：最后一关过关后 `sub_80A0773C` 判 `+0x380 >= +0x37C`（51），直接存档回菜单。
## 这页是补的，素材全部复用现成的，没有新画任何东西：
##   - 大 WIN 取 `chenggong.png` 底部 `#18 (0,207,116×46)`（粉白，同一张图里 #19 是橙红版）
##   - 飘落礼花取同一张图中段那 8 团彩色碎片 —— 结算动画组 3/4/5 用的就是这几块
##   - 文字按约定走 ttf（`shuzi_a..g` 点阵数字不接）
##
## 底色 / 大 WIN / 四行文字都在 `ending.tscn` 里；这里只跑礼花粒子和按键。

const TITLE_SCENE = "res://scene/title.tscn"
const SCREEN = Vector2(240, 320)

## 8 团礼花碎片的源矩形，全部来自 chenggong.png
const CONFETTI: Array[Rect2] = [
	Rect2(62, 46, 25, 21),
	Rect2(157, 35, 32, 36),
	Rect2(123, 71, 43, 43),
	Rect2(42, 71, 47, 42),
	Rect2(0, 71, 42, 46),
	Rect2(0, 117, 32, 34),
	Rect2(32, 116, 47, 42),
	Rect2(79, 112, 42, 45),
]

const PARTICLE_COUNT = 54
const BASE_SCALE = 0.6


var tex: Texture2D
var t = 0.0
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
	for i in PARTICLE_COUNT:
		parts.append(newPart(true))


## anywhere=true 时撒满整屏（开局），false 时从顶部外侧重新落下来
func newPart(anywhere: bool) -> Dictionary:
	return {
		"ri": rng.randi_range(0, CONFETTI.size() - 1),
		"p": Vector2(
			rng.randf_range(-12.0, SCREEN.x + 12.0),
			rng.randf_range(-SCREEN.y, SCREEN.y) if anywhere else rng.randf_range(-46.0, -8.0)
		),
		"v": Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(24.0, 64.0)),
		"s": BASE_SCALE * rng.randf_range(0.7, 1.2),
		"a": rng.randf_range(0.55, 1.0),
	}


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
	for i in parts.size():
		var q: Dictionary = parts[i]
		var p: Vector2 = q["p"]
		var v: Vector2 = q["v"]
		p += v * delta
		if p.y > SCREEN.y + 40.0 or p.x < -60.0 or p.x > SCREEN.x + 60.0:
			parts[i] = newPart(false)
		else:
			q["p"] = p
	pressLabel.visible = fmod(t, 1.2) < 0.8
	confetti.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# 进入本页那一次按键会顺带落进来，等一下再收
	if t < 0.5:
		return
	if event.is_action_pressed("launch") or event.is_action_pressed("pause") \
			or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		goTitle()


func goTitle() -> void:
	var err = get_tree().change_scene_to_file(TITLE_SCENE)
	if err != OK:
		push_error("ending.gd: 打不开 %s (%d)" % [TITLE_SCENE, err])


## 礼花画在独立图层上，这样它垫在大 WIN 和文字下面，又不受根节点绘制顺序影响。
func drawConfetti() -> void:
	if tex == null:
		return
	for q in parts:
		var r: Rect2 = CONFETTI[int(q["ri"])]
		var s: float = q["s"]
		var p: Vector2 = q["p"]
		var size = r.size * s
		confetti.draw_texture_rect_region(tex,
			Rect2(p - size * 0.5, size), r,
			Color(1, 1, 1, float(q["a"])))
