extends Node
## `game.tscn` 里的 `Debug` 节点：所有自检 / 调试钩子都住在这里。
##
## 为什么单开一个脚本：这些功能只有带 `--` 参数无头跑自检时才用得上，
## 正式对局一行都不会执行。以前它们散在 `game.gd` 的 `_ready` 和末尾 300 多行里，
## 读正式逻辑时要一路跳过，改一次玩法还得在一堆 `--xxxxtest` 之间找位置。
##
## 用法（`--` 之后才是用户参数，见 code_design.md §9）：
## ```powershell
## & $c --headless --path . --quit-after 4000 res://scene/game.tscn -- --auto --level=3
## ```
## 这个节点**只在有钩子参数时**才开物理帧处理（截图计数、`--dietest` 计时），
## 平时 `set_physics_process(false)`，没有额外开销。
##
## 与 `game.gd` 的接口只有两处：`noSave`（不写档）和 `suppressDrops`（`--item=N` 时
## 不让关卡自带的掉落混进来）。其余全部通过方法 / 属性直接调 `game`。

const DIE_TEST_DELAY = 30   ## --dietest：开局第几个物理帧进掉球演出（原版没这个开关）

var game: Game = null       ## 父节点（game.gd 的实例）

var shotPath = ""           ## --shot=<绝对路径>：跑几帧后存一张 png 再退出
var shotFrames = 0
var shotAt = 8              ## --shotframe=N：第几帧截图（默认 8，小于 5 会截到黑屏）
var resultAnim = false      ## --resultanim：截结算动画中间帧用，不跳到定格
var dieTestFlag = false     ## --dietest：开局直接进掉球演出（截挡板下沉帧用）
var dieTestTick = 0


func _ready() -> void:
	game = get_parent() as Game
	if game == null:
		push_error("game_debug.gd: 父节点不是 game.gd，Debug 节点必须挂在 Game 下面")
		return
	set_physics_process(false)      # 只有截图 / --dietest 才需要逐帧，别常开
	var args = parseArgs()
	# 钩子会走真实的过关 / 失败流程，先把写档关掉，否则每跑一次 --auto --clear
	# 就把存档进度往前推一关。Debug 是子节点，_ready 比父节点早，正好赶在
	# Game._ready 的 loadLevel 之前生效。
	if args.get("noSave", false):
		game.noSave = true
	if args.has("item"):
		game.suppressDrops = true
	# Game._ready 还没跑（子节点先 ready），关卡表 / 砖块 / 场景节点都还没就绪，
	# 等一个 process 帧再开始。
	await get_tree().process_frame
	if not is_instance_valid(game):
		return
	runHooks(args)
	if shotPath != "" or dieTestFlag:
		set_physics_process(true)


## 把 `--` 之后的用户参数解析成一个字典，顺便把截图 / 演出用的几个开关落到成员上。
func parseArgs() -> Dictionary:
	var a: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		if arg == "--auto":             # 自动对局：撞完所有砖后判定过关
			a["auto"] = true
			a["noSave"] = true
		elif arg == "--demo":           # 敲裂 3 块绿砖 + 打碎 3 块，用来看裂纹和分数
			a["demo"] = true
		elif arg == "--fx":             # 6 套碎裂纹各播一次
			a["fx"] = true
		elif arg == "--items":          # 14 种道具一屏铺开
			a["items"] = true
		elif arg == "--clear":          # 砸空本关，走真实的过关路径
			a["clear"] = true
			a["noSave"] = true
		elif arg == "--hittest":        # 逐类型 × 逐方位打一遍，核对耐久和半砖半铁
			a["hittest"] = true
		elif arg == "--pause":          # 开局直接进暂停页（截图用）
			a["pause"] = true
		elif arg == "--pausetest":      # 验证暂停停住 + CONTINUE / RESTART
			a["pausetest"] = true
		elif arg == "--droptest":       # 核对掉落表落点
			a["droptest"] = true
		elif arg == "--blasttest":      # 把所有 0 号砖引爆一遍，核对连锁范围
			a["blasttest"] = true
		elif arg == "--revealtest":     # 碎掉 5 号金砖，看下层逐列浮现对不对
			a["revealtest"] = true
		elif arg == "--sfxtest":        # 核对音效资源与「事件 → 音效」映射
			a["sfxtest"] = true
		elif arg == "--resulttest":     # 验证结算页二选一的四条出口
			a["resulttest"] = true
		elif arg == "--dietest":        # 开局直接进掉球演出（截挡板下沉帧用）
			dieTestFlag = true
		elif arg.begins_with("--level="):
			a["level"] = int(arg.split("=")[1])
		elif arg.begins_with("--padlevel="):    # 直接指定挡板档位 0/1/2（截图对比宽度用）
			a["padlevel"] = int(arg.split("=")[1])
		elif arg.begins_with("--skin="):        # 给所有球套皮肤 0 紫 / 1 绿（变宽球）
			a["skin"] = int(arg.split("=")[1])
		elif arg.begins_with("--shot="):
			shotPath = arg.split("=", true, 1)[1]
		elif arg.begins_with("--shotframe="):
			shotAt = int(arg.split("=")[1])
		elif arg.begins_with("--break="):       # 砸掉指定格 --break=列,行
			var cr = arg.split("=")[1].split(",")
			a["break"] = Vector2i(int(cr[0]), int(cr[1]))
			a["noSave"] = true
		elif arg.begins_with("--result="):      # 直接进结算 --result=win / --result=fail
			a["result"] = arg.split("=")[1]
			a["noSave"] = true
		elif arg.begins_with("--resultanim="):  # 进结算但保留动画，用来截中间帧
			a["result"] = arg.split("=")[1]
			resultAnim = true
			a["noSave"] = true
		elif arg.begins_with("--item="):        # 指定道具编号，开局摆几颗
			a["item"] = int(arg.split("=")[1])
	return a


## 按原来的顺序把钩子跑一遍：先定位关卡，再按「打印型自检 → 演示 → 状态跳转 → 自动对局」。
func runHooks(a: Dictionary) -> void:
	if a.has("level"):
		game.loadLevel(a["level"])
	if a.has("padlevel"):
		game.paddle.setLevel(a["padlevel"])
	if a.has("hittest"):
		hitTest()
		return
	if a.has("droptest"):
		dropTestRun()
	if a.has("blasttest"):
		blastTest()
	if a.has("revealtest"):
		revealTest()
	if a.has("sfxtest"):
		sfxTest()
	if a.has("resulttest"):
		resultTest()
	if a.has("demo"):
		crackDemo()
	if a.has("fx"):
		fxDemo()
	if a.has("break") and game.brickNodes.has(a["break"]):
		game.hitBrick(game.brickNodes[a["break"]] as Brick)
	if a.has("clear"):
		clearDemo()
	if a.has("items"):
		itemsDemo()
	if a.has("item"):
		itemDemo(a["item"])
	# 变宽球：原版写 +0x38=1 → ball.bin 组 1（11×11 大火球）；0 → 组 0（8×8 橙红火球）
	if a.get("skin", -1) == 1:
		game.setBallShape(10.0, 5.0, 1)
	elif a.get("skin", -1) == 0:
		game.setBallShape(5.0, 5.0, 0)
	if a.has("pause"):
		game.openPause()
	if a.has("result"):
		game.enterResult(a["result"])
		# 截图默认跳到「动画放完、单词已经清掉」的样子；--resultanim 则保留动画，
		# 用 --shotframe 停在中间某一帧（看 WIN 长大、礼花炸开用）。
		if shotPath != "" and not resultAnim:
			game.resultT = 1.0
			game.resultSpriteJumpEnd()
		if game.overlay != null:
			game.refreshResult()

	print("[game] level=%d bricks=%d  paddle_w=%.0f(档%d)  ball_vy=%.0f"
		% [game.levelIndex, game.bricksTotal, game.paddle.width(), game.paddle.level, Game.BALL_VY])
	if a.has("pausetest"):
		pauseTest()
	if a.has("auto"):
		autotest()


# --- 打印型自检（只打印数字，不改流程） ---

## `--hittest`：造一颗假球，把 1/3/4/5/6/7/8/9 号砖逐方位各打一次，
## 打印「碎 / 没碎」，用来核对 4 号钢板的 24 点耐久和 6–9 号的半砖半铁。
## 球放在格中心左上/右上/左下/右下 20px 处，逼 hitSide 算出 0..3 四个象限。
func hitTest() -> void:
	var names = {1: "黄砖", 3: "钻石", 4: "钢板", 5: "金砖",
		6: "上砖下铁", 7: "上铁下砖", 8: "左砖右铁", 9: "左铁右砖"}
	var ball = Ball.new()
	ball.halfW = 5.0
	ball.halfH = 5.0
	ball.vel = Vector2(Game.BALL_VY, 0.0)     # 快球
	for t in [1, 3, 4, 5, 6, 7, 8, 9]:
		var marks: Array[String] = []
		for side in 4:
			var b = Brick.new()
			b.cell = Vector2i(1, 1)
			b.type = t
			b.collision_layer = Brick.LAYER_BRICK
			var c = game.cellRect(b.cell).get_center()
			var ox = -20.0 if (side & 1) == 0 else 20.0  # 球在左 / 右
			var oy = -20.0 if side < 2 else 20.0         # 球在上 / 下
			ball.position = c + Vector2(ox, oy)
			game.hitBrick(b, ball)
			marks.append("碎" if b.collision_layer == 0 else "没")
			b.free()
		print("[hit] type %d %s 左上=%s 右上=%s 左下=%s 右下=%s"
			% [t, names[t], marks[0], marks[1], marks[2], marks[3]])

	# 4 号钢板：慢球一下一下磨，看是不是第 24 下才碎
	# 注意 hitBrick 的「快/慢球」判定读的是全局 ballSpeedMul（对应原版 +0x1C），
	# 不是这里传进去的球，所以先把倍率压到 0.5 模拟减速道具。
	game.ballSpeedMul = 0.5
	var slow = Ball.new()
	slow.halfW = 5.0
	slow.halfH = 5.0
	slow.vel = Vector2(Game.BALL_VY * 0.5, 0.0)
	var plate = Brick.new()
	plate.cell = Vector2i(1, 1)
	plate.type = 4
	plate.collision_layer = Brick.LAYER_BRICK
	slow.position = game.cellRect(plate.cell).get_center()
	var brokeAt = -1
	for i in 40:
		game.hitBrick(plate, slow)
		if plate.collision_layer == 0:
			brokeAt = i + 1
			break
	print("[hit] type 4 慢球第 %d 下碎（阈值 %d）" % [brokeAt, Game.BRICK4_HP])
	get_tree().quit()


## `--droptest`：把掉落表逐关摊开，核对落点是不是都在 3 号钻石砖 /
## 0 号机关砖上。原表里有少量越界和空格残留（载入时已丢弃），所以「其它」不为 0。
func dropTestRun() -> void:
	var per: Array = []
	var total = 0
	var hit = 0
	var other = 0
	var miss = 0
	for i in game.lv.count():
		var m: Dictionary = game.drops.get(i, {})
		per.append(m.size())
		var types = {}
		for b in game.lv.bricks(i):
			types[b["cell"]] = b["type"]
		for cell in m:
			total += 1
			var t: int = types.get(cell, -1)
			if t == 3 or t == 0:
				hit += 1
			elif t < 0:
				miss += 1
			else:
				other += 1
	print("[droptest] 每关点数 %s" % [per])
	print("[droptest] 合计 %d 点：0/3 号砖 %d、别的砖型 %d、空格 %d" % [total, hit, other, miss])
	print("[droptest] 第 0 关表 %s" % [game.drops.get(0, {})])
	print("[droptest] 第 0 关实测掉落 %d" % countTestDrops(0))
	# 真砸一遍：本关所有挂表的钻石砖，看道具数涨没涨
	var before = game.itemCount()
	var smashed = 0
	for c in game.brickNodes.keys().duplicate():
		var t: int = game.bricks.get(c, -1)
		if t == 3 and game.drops.get(game.levelIndex, {}).has(c):
			game.hitBrick(game.brickNodes[c] as Brick)
			smashed += 1
	var after = game.itemCount()
	print("[droptest] 砸掉本关 %d 个挂钩钻石砖：场上道具 %d -> %d" % [smashed, before, after])


## 数一数第 i 关里「钻石/机关砖且表里有条目」的格数，等于该关理论上会掉几次。
func countTestDrops(i: int) -> int:
	var m: Dictionary = game.drops.get(i, {})
	var n = 0
	for b in game.lv.bricks(i):
		var c: Vector2i = b["cell"]
		var t: int = b["type"]
		if (t == 3 or t == 0) and m.has(c):
			n += 1
	return n


## `--blasttest`：把本关所有 0 号砖登记一次，跑到队列排空，打印炸掉多少块。
func blastTest() -> void:
	var before = game.bricks.size()
	var zero = 0
	for c in game.bricks:
		if game.bricks[c] == 0:
			zero += 1
			game.enqueueBlast(c)
	var guard = 0
	while not game.blastQueue.is_empty() and guard < 4000:
		game.stepBlast()
		guard += 1
	print("[blasttest] 0 号砖 %d 块，砖块 %d -> %d，队列残留 %d，分数 %d"
		% [zero, before, game.bricks.size(), game.blastQueue.size(), game.score])


## `--revealtest`：碎掉本关 5 号金砖，逐帧推进下层浮现，打印每一步搬了哪两列。
func revealTest() -> void:
	var node: Brick = null
	for c in game.brickNodes:
		var b = game.brickNodes[c] as Brick
		if b.type == 5:
			node = b
			break
	print("[revealtest] 关 %d：下层 %d 格，金砖 %s，砖块 %d，剩余 %d"
		% [game.levelIndex, game.layer2.size(), "有" if node != null else "无",
			game.bricks.size(), game.remaining()])
	if node == null:
		print("[revealtest] 本关没有 5 号金砖，下层永远不出现")
		return
	game.hitBrick(node)                # 走真实路径：碎金砖 → 当帧搬一次（step 1）
	print("  step 1：砖块 %d，下层剩 %d，剩余 %d"
		% [game.bricks.size(), game.layer2.size(), game.remaining()])
	var guard = 0
	while game.revealStep > 0 and guard < 32:
		var before = game.layer2.size()
		var step = game.revealStep
		game.stepReveal()
		print("  step %d：搬 %d 格，下层剩 %d，砖块 %d，剩余 %d"
			% [step, before - game.layer2.size(), game.layer2.size(),
				game.bricks.size(), game.remaining()])
		guard += 1
	print("[revealtest] 结束：下层残留 %d，砖块 %d，剩余 %d"
		% [game.layer2.size(), game.bricks.size(), game.remaining()])


## `--sfxtest`：核对音效资源、声道上限和原版「事件 → 音效」映射。
func sfxTest() -> void:
	print("[sfxtest] sound_on=%s  每路并发上限=%d  音量=%.1f dB"
		% [str(Save.soundOn if Save != null else true), Sfx.VOICES, Sfx.volumeDb()])
	for key in Sfx.SOUNDS:
		var path: String = Sfx.SOUNDS[key]
		var s = load(path) as AudioStreamWAV
		if s == null:
			print("  %-7s 载入失败！ %s" % [key, path])
			continue
		print("  %-7s %6.2fs  %5d Hz  %5d B  %s"
			% [key, s.get_length(), s.mix_rate, s.data.size(), path.get_file()])
	print("[sfxtest] 原版映射：")
	print("  发射 9 fire / 撞墙 6 hit_wall / 撞板 7 hit_racket")
	print("  1 号砖碎 5 hit_normal / 2 号砖碎 4 hit_strong / 没碎·铁半边·钢板 6 hit_wall")
	print("  吃道具 8 item / 球掉落 2 die / 过关 1 win / 没命 3 lose / BGM 0 title")
	print("[sfxtest] 试播一遍（无头模式听不到，只看有没有报错）")
	for key in Sfx.SOUNDS:
		Sfx.play(key)
	print("[sfxtest] done")


## `--resulttest`：把结算页四个出口各走一遍，验证 1:1 的行为
## （过关 NEXT / 过关 SAVE / 失败 RETRY / 失败 SAVE）。
func resultTest() -> void:
	game.noSave = true            # 不写档：这个自检只验证状态转移
	print("[rtest] 起点 level=%d lives=%d score=%d" % [game.levelIndex, game.lives, game.score])
	# ① 过关 → 选 NEXT：关号 +1，分数清零，重新进 play
	var l0 = game.levelIndex
	game.enterResult("win")
	game.resultT = 99.0
	game.resultSel = 0
	game.resultContinue()
	print("[rtest] win/NEXT STAGE : %d → %d  state=%s  score=%d"
		% [l0, game.levelIndex, game.state, game.score])
	# ② 过关 → 选 SAVE（原版选项 1 = QUIT：刷最高分 + 存档后回菜单）
	game.loadLevel(0)
	game.enterResult("win")
	game.resultSel = 1
	print("[rtest] win/QUIT       : 会调 goSelect（切到 select.tscn）")
	# ③ 失败 → 选 RESTART：本关重开、命回 5、分数清零
	game.loadLevel(3)
	game.lives = 1
	game.score = 999
	game.enterResult("fail")
	game.resultSel = 0
	game.resultContinue()
	print("[rtest] fail/RESTART  : level=%d  lives=%d  score=%d  state=%s"
		% [game.levelIndex, game.lives, game.score, game.state])
	# ④ 失败 → 选 QUIT
	game.enterResult("fail")
	game.resultSel = 1
	print("[rtest] fail/QUIT     : 会调 goSelect（切到 select.tscn）")
	game.resultSel = 0
	game.state = "play"
	game.noSave = false
	print("[rtest] done")


# --- 画面演示（截图形状核对用） ---

## `--demo`：敲裂 3 块类型 2 的砖（2 → 10 → 11），再打碎 3 块，看裂纹贴图和分数。
func crackDemo() -> void:
	var cracked = 0
	var broken = 0
	for c in game.brickNodes.keys():
		if cracked >= 3 and broken >= 3:
			break
		var b: Brick = game.brickNodes[c]
		if b.type == 2 and cracked < 3:
			game.hitBrick(b)
			game.hitBrick(b)
			cracked += 1
		elif b.type == 1 and broken < 3:
			game.hitBrick(b)
			broken += 1
	# 最后再用一颗快球把「11 号裂纹砖」打碎：这条路径播 hit_strong（原版 4 号音），
	# 慢球永远走不到，得单独验一次。
	for c in game.brickNodes.keys():
		var b2: Brick = game.brickNodes[c]
		if b2.type != 11:
			continue
		var fast = Ball.new()
		fast.halfW = 5.0
		fast.halfH = 5.0
		fast.vel = Vector2(Game.BALL_VY, 0.0)
		fast.position = game.cellRect(b2.cell).get_center() + Vector2(1.0, 1.0)
		game.hitBrick(b2, fast)
		print("[crack] 快球打碎 11 号裂纹砖（应播 strong / hit_strong）")
		break


## `--fx`：把 6 套碎裂序列并排各播一次，用于核对矩形和落点。
func fxDemo() -> void:
	for v in 6:
		var c = Vector2i(1 + v * 2, 6)
		game.fx.play(Game.GRID_ORIGIN
			+ Vector2(c.x * Game.CELL.x + 9.0, c.y * Game.CELL.y + 1.0), v)


## `--clear`：把本关所有砖块砸掉，走真实的过关路径。
## 直接调 breakBrick，绕开耐久/方位判定，否则钢板砖和半砖半铁根本清不完。
func clearDemo() -> void:
	game.layer2.clear()                 # 下层也算剩余砖块，不清掉永远过不了关
	for c in game.brickNodes.keys().duplicate():
		if game.brickNodes.has(c):
			game.breakBrick(game.brickNodes[c] as Brick)


## `--items`：14 种图标 7×2 铺在场地中间，核对 item.png 的切分是否正确。
## 摆上去之后把下落关掉，截图才是静止的（道具现在自己走物理，不能靠 game 的 freezeItems）。
func itemsDemo() -> void:
	for i in Game.ITEM_TYPES:
		game.spawnItemAt(i, Vector2(24.0 + (i % 7) * 30.0, 120.0 + int(i / 7) * 26.0))
	for it in game.itemsRoot.get_children():
		it.falling = false


## `--item=N`：在挡板上方摆 4 颗指定道具，开局就能吃到。
func itemDemo(t: int) -> void:
	for i in 4:
		game.spawnItemAt(t, Vector2(game.paddle.centerX, 180.0 + i * 26.0))


# --- 会改变状态的流程自检 ---

## `--pausetest`：验证暂停真的停住、CONTINUE / RESTART 两条路都对。
## 球是 CharacterBody2D 但没有自己的 _physics_process，全靠 updateBalls 推，
## 所以 state == "pause" 时球应该原地不动 —— 这里就是量这个位移。
func pauseTest() -> void:
	game.launch()
	for i in 200:
		await get_tree().physics_frame
		if game.ball != null and not game.ballAttached:
			break
	var p0: Vector2 = game.ball.position if game.ball != null else Vector2.ZERO
	game.openPause()
	for i in 90:
		await get_tree().physics_frame
	var p1: Vector2 = game.ball.position if game.ball != null else Vector2.ZERO
	print("[pause] 暂停 90 帧球位移 %.3f（应为 0.000）state=%s"
		% [p0.distance_to(p1), game.state])

	game.pauseCursor = 0                # CONTINUE GAME
	game.pauseConfirm()
	print("[pause] CONTINUE → state=%s" % game.state)
	for i in 90:
		await get_tree().physics_frame
	var p2: Vector2 = game.ball.position if game.ball != null else Vector2.ZERO
	print("[pause] 继续后 90 帧球位移 %.3f（应 > 0）" % p1.distance_to(p2))

	var keys: Array = game.brickNodes.keys()
	var guard = 0
	for k in keys:                      # 先砸掉两块，RESTART 之后应该回满
		if guard >= 2:
			break
		if game.bricks.get(k, 0) != 4:
			game.hitBrick(game.brickNodes[k] as Brick)
			guard += 1
	var before = game.remaining()
	var scoreBefore = game.score
	game.pauseCursor = 1                # RESTART
	game.pauseConfirm()
	print("[pause] RESTART 剩余 %d → %d（应回满 %d）分数 %d → %d（应保留）paddle_level=%d"
		% [before, game.remaining(), game.bricksTotal, scoreBefore, game.score, game.paddle.level])
	get_tree().quit()


## 自动打一局，用来在没有窗口的情况下验证物理不会炸（不参与正式运行）。
## 现在是真跑物理帧（引擎节点必须在物理帧里才会更新碰撞状态）。
func autotest() -> void:
	game.launch()
	var frames = 0
	while frames < 3000 and game.remaining() > 0:
		await get_tree().physics_frame
		frames += 1
		if frames % 600 == 0:
			print("[game] autotest tick=%d 球数=%d 剩余=%d attached=%s 命=%d"
				% [frames, game.balls.size(), game.remaining(), game.ballAttached, game.lives])
		if game.ballAttached:           # 掉底重来后自动再发射
			game.launch()
	var bp = Vector2.ZERO
	var bv = Vector2.ZERO
	if game.ball != null and is_instance_valid(game.ball):
		bp = game.ball.position
		bv = game.ball.vel
	print("[game] autotest: %.1fs 剩余砖块=%d 球=(%.1f,%.1f) 速度=(%.1f,%.1f) 命=%d 分=%d 球数=%d"
		% [frames / Game.FRAME_HZ, game.remaining(), bp.x, bp.y, bv.x, bv.y,
			game.lives, game.score, game.balls.size()])
	# 结算联调：停在结算态时等 1 秒再推进，确认「过关进下一关 / 失败回第 1 关」这条路是通的
	if game.state != "play":
		var before = game.state
		for i in int(Game.FRAME_HZ):
			await get_tree().physics_frame
		# 最后一关过关会切到结局页，Game 随即释放，之后连 game 都是 null
		if before == "win" and game.levelIndex + 1 >= game.lv.count():
			print("[game] autotest: 第 %d 关（最后一关）通过，切结局页" % (game.levelIndex + 1))
			game.resultContinue()
			return
		game.resultContinue()
		print("[game] autotest: 结算 %s → state=%s 关=%d 命=%d 分=%d 砖块=%d"
			% [before, game.state, game.levelIndex + 1, game.lives, game.score,
				game.remaining()])
	get_tree().quit()


# --- 引擎回调 ---

## 只为两种钩子存在：`--shot` 数物理帧存图、`--dietest` 数帧进掉球演出。
## 没有这两种参数时 `_ready` 里不会开物理帧处理，这里一行都不跑。
func _physics_process(_delta: float) -> void:
	if dieTestFlag and game != null and game.state == "play":
		dieTestTick += 1
		if dieTestTick == DIE_TEST_DELAY:
			game.startDie()
	if shotPath == "":
		return
	shotFrames += 1
	if shotFrames == shotAt:
		var img = get_viewport().get_texture().get_image()
		img.save_png(shotPath)
		print("[game] 截图 -> %s (%dx%d)" % [shotPath, img.get_width(), img.get_height()])
		get_tree().quit()