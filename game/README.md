# Block Breaker Remake —— Godot 工程

原版《Block Breaker》（丁果 A320，2008 年左右的国产掌机内置游戏）的非商业重制，仅供学习研究。
结构与同机的《Dingoo Snake》重制工程保持一致，方便两边互相对照。

## 打开 / 运行

- 引擎：Godot **4.7**（GL Compatibility 渲染后端）。可执行文件路径按本机实际情况填，
  例如本机（F 盘）是 `F:\Godot_v4.7.2-stable_win64.exe`，另一台是 `E:\Godot_v4.7.2-stable_win64.exe`。
- 直接用 Godot 打开本目录（`project.godot` 在这里），F5 运行。
- 命令行跑（下面命令里的 `$godot` 指本机的 `Godot_v4.7.2-stable_win64_console.exe`）：

```powershell
$godot = 'F:\Godot_v4.7.2-stable_win64_console.exe'
& $godot --path 'F:\Block-Breaker-remake\game'
```

**操作**：标题画面按空格进菜单 → 选 START / CONTINUE / LEVEL 进对局；对局里 A/D 或 ←/→
移动挡板，空格发射，**Esc 打开暂停页**（CONTINUE GAME / RESTART / QUIT）。

想直接看某一关（跳过标题）：

```powershell
& $godot --path 'F:\Block-Breaker-remake\game' res://scene/game.tscn -- --level=30
```

无头跑一局自动测试、或存一张视口截图：

```powershell
& $godot --headless --path game res://scene/game.tscn -- --auto --level=30
& $godot --path game --position -2000,-2000 res://scene/game.tscn -- "--shot=F:\shot.png" --level=0
```

调试钩子（都在 `--` 之后）：

| 参数 | 作用 |
| --- | --- |
| `--level=N` | 直接进第 N 关（0 起） |
| `--auto` | 无头自测 3000 个物理帧，结束打印剩余砖块/命/分 |
| `--demo` | 敲裂 3 块绿砖 + 打碎 3 块，看裂纹与分数 |
| `--break=列,行` | 开局砸掉那一格，配合 `--shotframe` 看碎裂动画 |
| `--fx` | 6 套碎裂纹各播一次，用于核对矩形与落点 |
| `--clear` | 砸空本关所有砖块，走真实的过关路径 |
| `--result=win` / `--result=fail` | 开局直接停在结算画面（截图用） |
| `--resultanim=win` / `=fail` | 进结算但**不**跳到定格，用来截 WIN/礼花动画的中间帧（配 `--shotframe=`） |
| `--resulttest` | 验证结算页四条出口（过关/失败 × NEXT·RETRY / SAVE），**不写存档** |
| `--item=N` | 在挡板上方摆 4 颗 N 号道具，开局就能吃到（验证效果用） |
| `--sfxtest` | 打印 9 个音效的时长/采样率/每路并发上限 + 原版映射表，并试播一遍 |
| `--padlevel=N` | 直接把挡板设成第 N 档（0/1/2 → 全宽 44/52/60），截图对比用；要写在 `--level=` 后面 |
| `--items` | 14 种道具 7×2 铺在场地中间且不下落，核对 `item.png` 切分 |
| `--shot=路径` / `--shotframe=N` | 第 N 帧（默认 8）存一张 png 后退出 |

- 首次打开会导入 `assets/` 下所有素材（53 张 png + 10 个 wav + 3 份 `.tres`），生成 `.import` 与 `.godot/`（后者已在 gitignore 里）。
- **带 `--auto` / `--clear` / `--result*` / `--break=` 时自动关掉写档**（`_no_save`）。
  这几个开关都会走真实的「过关 → 下一关」流程，不关的话每跑一次回归就把存档进度往前推一关，
  几十次测试下来存档里的高分表就全被 0 分占满了。

## 视口

原机是 **竖屏 240x320**，这里按 2 倍整数放大做 480x640 视口，`stretch/mode="viewport"`，
默认纹理过滤设为 Nearest（`rendering/textures/canvas_textures/default_texture_filter=0`），
保证像素图放大后不糊。所有坐标按原机像素写，再统一 ×2，别用 1.5 倍这种非整数缩放。

## 目录

```
game/
├── project.godot
├── export_presets.cfg # Windows / Linux 导出配置（跑 ../tools/build.ps1；**本文件不入库**）
├── export_presets.example.cfg  # 上面那份的模板，入库存档，build.ps1 会自动复制
├── icon.svg
├── assets/            # 从原版 .app 提取的素材（见 assets/README.md）
│   ├── sprite/        # 53 张 PNG（51 张原版图 + 烘焙出的 result_win/fail.png）+ 3 份 SpriteFrames(.tres)
│   ├── sound/         # 10 个 WAV
│   └── data/          # levels.json（51 关）+ frames.json（图集切分表）+ drops.json（掉落表），由 tools 导出后入库
│                      # 原始 .bin 表不入库（.gitignore 已排除），需要时用 tools/bin_table.py 等重新生成
├── scene/
│   ├── title.tscn     # 标题页（主场景）
│   ├── menu.tscn      # 主菜单 6 项
│   ├── help.tscn      # 操作说明（就是 bzwz.png 那张图）
│   ├── select.tscn    # 选关：5 世界 × 10 关 + 第 5 世界末尾多一行放第 51 关
│   ├── ending.tscn    # 全通关结局页（原版没有这一屏，属补充）
│   ├── main.tscn      # 旧骨架，已不作入口
│   ├── item.tscn      # 掉落道具（Area2D + AnimatedSprite2D，自己下落 / 自己消失）
│   ├── ball.tscn      # 一颗球（CharacterBody2D + CircleShape2D，球图集也在这里填好）
│   ├── paddle.tscn    # 挡板（AnimatableBody2D + RectangleShape2D，三段拉伸绘制都在 paddle.gd）
│   └── game.tscn      # 对局：Paddle(instance) / Bricks / Items / 三面墙 / Result / Pause / Debug
├── autoload/          # 自动加载脚本（project.godot [autoload] 段引用的都在这里）
│   ├── save.gd        # autoload Save：关卡进度 / 高分表 / 音效开关，存 user://
│   ├── bgm.gd         # autoload Bgm：title.wav 循环播放，跟着音效开关起停
│   ├── sfx_manager.gd # autoload Sfx：音效管理器，每次播放临时建一个播放器、播完自毁
│   ├── ui_font.gd     # autoload UI：全工程字体（UI.font()）
│   └── screen_shot.gd # autoload Shot：任意场景的 --shot 截图钩子（game 有自己的，检测到就让开）
└── script/
    ├── title.gd
    ├── menu.gd
    ├── help.gd
    ├── ending.gd      # 结局页：大 WIN + ALL CLEAR + 总分 + 礼花下落
    ├── select.gd
    ├── main.gd
    ├── level_data.gd  # 读 levels.json，提供网格 / 格心坐标
    ├── brick.gd       # class_name Brick：StaticBody2D，一格一个，自带 Sprite2D 切图
    ├── brick_fx.gd    # 碎砖序列特效
    ├── ball.gd        # class_name Ball：每颗球自带 vel/尺寸/球模式 + 自绘/单帧位移/砖格反射/发射角
    ├── paddle.gd      # class_name Paddle：三段拉伸绘制 / 三档宽度 / 移动 / 掉球下沉+爆炸环
    ├── item.gd        # 掉落道具：下落、Area2D 拾取、吃到时发信号
    ├── game.gd        # class_name Game：对局逻辑，物理节点只做检测，反弹/球速/得分/道具手算
    └── game_debug.gd  # game.tscn 里 Debug 节点：自检钩子的解析与执行（--auto / --shot / 各 *test）
```

三份 SpriteFrames 资源（`assets/sprite/`）由 `../tools/bake_sprites.py` 生成，别手改：

| 资源 | 内容 | 场景里的用法 |
| --- | --- | --- |
| `result_frames.tres` | `win` / `fail` 两条 11 帧动画（每帧 166×98） | `Result/ResultAnim`（AnimatedSprite2D），`play()` 即可 |
| `item_frames.tres` | `t0`..`t13` 十四条单帧动画（item.png 每格 26×22） | `item.tscn` 的 `Sprite`，按类型切动画 |
| `bg_frames.tres` | `bg` 一条 5 帧动画（beijing_a..e） | `Bg`（AnimatedSprite2D），按关卡切帧不播 |

球的检测走 `CharacterBody2D.move_and_collide()`，挡板是 `AnimatableBody2D`（位置自己写），
砖块是 `StaticBody2D`（一格一个节点）。反弹方向仍然用原版的**最小重叠轴**，不用物理法线。
物理帧已设成 64Hz，与原版一致。

参考工程里还有 `autoload/`（GameState / Settings / SfxManage / I18n / Transition），
本项目只把真正常驻的 5 个放进 `autoload/`（`Save` / `Bgm` / `UI` / `Sfx` / `Shot`），
其余 `lang/`、`font/ui_theme.tres`、`shaders/` 等玩法规格定下来再补，避免先堆空壳。

## 当前状态

- [x] 素材提取（CCDL 容器 / pak / s3dtex / war 全部跑通，见 `../tools/README.md`）
- [x] 工程骨架：视口、输入映射、资源导入、占位主场景
- [x] 关卡数据还原：`b.bin` 51 关 → `assets/data/levels.json`，`script/level_data.gd` 读取
- [x] 可玩原型 `script/game.gd`：关卡摆砖 + 挡板加速度 + 球碰撞 + 发射角度（参数全部照抄原版）
- [x] 砖墙几何校正：原点 (6,32)、格 19×10、步长 12，顶部 32px 是状态栏
- [x] 改用 Godot 物理节点做检测（CharacterBody2D / AnimatableBody2D / StaticBody2D），反弹仍手算
- [x] 砖块贴图：**按 `brick.bin` 帧表取真矩形**（`frames.json`，组号=类型号，12 种砖各不相同，含第 1 行那 1 格）
- [x] 球 / 挡板贴图：球的 rect **按 `ball.bin` 组表取**，`+0x38` 是组号不是格号 ——
      组 0 = `(20,1,8×8)` 橙红火球（原版默认皮肤）、组 1 = `(28,0,11×11)` 同款大火球（变宽球）、
      组 3 = `(0,0,10×10)` 紫球（穿透球）。`+0x38` 只有两处写入：道具 9 写 `1`、道具 10 写 `3`。
      挡板按 `racket.bin` 组 3/4/5 切 16+20+16，中段拉到当前档位宽（44/52/60）
- [x] 掉光球演出：**挡板不换图**，整条跟着 `ctx->+0x10` 每帧下沉 3px（6 帧 → 18px），
      上面叠 `racket.bin` 动画 1（组 9..14）的 6 帧爆炸环，锚点在挡板左边界 +20；
      `+0x1C` 数到 11 帧（≈0.70s）才收尾、位置回 120/240。期间 `state = "die"`，
      砖块照留、道具和计时全停。`--dietest` 可直接截这段动画
- [x] 背景与边框：`beijing_[a..e]`(228×274) 画在 (6,23)、`casing`(240×320) 盖在最上层（色键 `0x000e` 已抠），HUD 数字写进边框自带格子里
- [x] 三面墙的内边压在场地边界上：左右 6 / 234、顶 23（原版挡板夹取就是 0x600/0xEA00 = 6.0/234.0），
      球心因此落在 11..229、最高只到 y=28，不会钻进边框和状态栏
- [x] 音效：9 个 `.wav` 全部接上，**按反汇编的「事件 → id」一一对位**（见 `docs/code-analysis.md` 音效表）：
  发射 9 / 撞墙 6 / 撞板 7 / 1 号砖碎 5 / 2 号砖碎 4 / 只裂·钢板·铁半边 6 / 道具 8 / 掉球 2 / 过关 1 / 没命 3。
  播放统一走 autoload `Sfx`（`autoload/sfx_manager.gd`）：每次播放临时 `new` 一个 `AudioStreamPlayer`，
  播完自己 `queue_free`（参考 `E:\boxHead-remake` 的 `sfxManage.gd`），同一音色最多 7 路并发对应原版声道池 1..7；
  `Sfx.play("fire")` 是唯一入口，`--sfxtest` 可自检
- [x] 得分：原版字段是 `screen+0xCC`，1 号砖 +10、2/11 号 +30，HUD 中间长条显示分数
- [x] 砖块耐久：类型 2 → 10 → 11 三下才碎（前两下只换裂纹贴图），其余类型一下碎
- [x] 过关 / 失败结算：原版是**状态 15（`0x80A064D0`）**，锚点 (120,108)、每帧只画当前步那一组，
  步表 `{组号,帧数}` 全是 1 帧（成功 10 步 / 失败 11 步）。原版帧率约 15.625 fps，整段
  0.64~0.70 秒，本来就看得到，所以 `result_frames.tres` 的 `speed` 直接照 15.625 放，不额外放慢；
  三行数字 y=40 通关数、y=70 分数、y=208 关号。
  每组「多块拼一张」的合成交给 `tools/bake_sprites.py` 烘成 `result_win.png` / `result_fail.png`
  两条横向条带，场景里 `Result/ResultAnim`（一个 AnimatedSprite2D）直接 `play("win"/"fail")`，
  末帧是全透明的「字消失」帧，播到它出菜单（`resultDone()` 就是看帧号）
- [x] 结算礼花：就在同一个图集的组里，不是额外素材。`sucessful` 的 10 组每组是
      「1 个大 WIN + 2~3 团彩色碎片」，碎片用 `#10 (42,71,47×42)` / `#12 (0,117,32×34)` /
      `#13 (32,116,47×42)` / `#7 (157,35,32×36)` 这几张。`--resultanim=win --shotframe=15`
      能截到 WIN 中部带蓝、橙、白礼花的那一帧
- [x] 结算后的二选一过场：原版状态 17（`0x80A0718C` 过关）/ 16（`0x80A07440`），
      选项行 `y = 119 + 27*sel`、光标 `x=45`、两行文字 `y=124 / 150`；
      过关 `NEXT STAGE`（进下一关，最后一关存档回菜单）/ `QUIT`，
      失败 `RESTART`（命回 5 + 分数清零 + 重载本关）/ `QUIT`。跑 `--resulttest` 可验证四条出口
- [x] 结算页 / 暂停页改成**场景节点搭 UI**（不再 `_draw` 自绘）：`game.tscn` 里
      `Result`（Dim / ResultAnim / Cleared / Score / Stage / Hl / Opt0 / Opt1 / Hint）和
      `Pause`（Dim / Box / Title / Hl / Opt0..2 / Hint），字全是 Label 走 ttf；
      脚本只填字（`refreshResult()` / `refreshPause()`）、按 `resultSel` / `pauseCursor`
      挪 `Hl` 高亮框。选中态是**金色描边高亮框 + 文字变亮**，原版那张箭头 `jiantou.png` 不再用
- [x] ~~结算选项文字已换成原版素材~~ → 已改为 Label 文本（NEXT STAGE / RESTART / QUIT +
      一行中文说明），原版 cdwz 第 3/6/7 行的像素字不再参与这两页
- [ ] 一处刻意偏离原版：这页给了一层压暗。原版 `+0xAE8` 那张背景没定位到
      （`splashbg.png` 已排除：铺上去是标题 logo，跟文字打架），最可能是沿用对局的 `beijing_*`。
      压暗分两档：**动画阶段 25%**（不然 WIN 被压成灰、礼花看不见），定格进菜单后 62%
- [x] 字体：**不追原版的点阵表**（`shuzi_a..g` 数字、`cdwz`/`bzwz` 菜单字），统一走 ttf。
      所有 `draw_string` 从 `autoload/ui_font.gd`（autoload `UI`）取字体，改一处即全工程生效；
      `UI.SIZE_*` 是常用字号常量。`FONT_PATH` 留空 = 引擎内置字体（中文靠系统 fallback）
- [x] 砖块分值已全解：`SCORE_OF_TYPE = {1:10, 2:30, 11:30, 4:50, 6:70, 7:70, 8:70, 9:70}`
      （`brick_hit` 三个 `score +=` 立即数：`0x80A086BC` / `0x80A08B48` / `0x80A08D48`）；
      3 号钻石、5 号金砖 +0，0 号炸弹砖按 `BLAST_SCORE = 20` 计
- [x] 砖块耐久与方位：`4` 号钢板 24 点（慢球 1 / 快球 2，快球一击即碎 2 号绿砖）、`6/7/8/9` 是
      半砖半铁，只有砖那半边撞得碎（+70），且钢板砖不计入过关剩余数。判定用球落在格子的象限，
      不需要拆两条碰撞盒。跑 `--hittest` 可打印 8 种砖 × 4 个方位的碎/不碎
- [x] 碎裂动画：`brick.bin` 末尾 6 套序列按 `brick_hit` 的变体号播放（`script/brick_fx.gd`），
      变体表 0/1/2/3/4 分别对应蓝碎屑/绿碎屑/橙火球/六帧大火球/四帧火球
- [x] 3 号金钻石砖：一击碎、不加分（`0x80A086A4` 的 `sb -1` 就是清网格，早先「只刷特效」的结论是错的）
- [x] 0 号机关砖 = **炸弹砖**：命中时不当场碎，登记进引爆队列（原版 `+0x10E8/+0x10EC/+0x10F0`，
      12 字节/条），每帧 `sub_80A08FC0` 处理一条：该格还是机关砖就按半径 1 把 3×3 内
      **所有非钢板砖**（黄/绿/钻石/半砖…）登记进来，然后清格、**+20 分**、播变体 3 特效。
      成片的机关砖会连锁整片炸完；钢板（4 号）豁免。`--blasttest` 可复核
      （关 9：59 块机关砖 → 140 块炸掉 118 块，2360 分）
- [x] 挡板宽度已定案：`+0x18` 是**全宽**（`sub_80A0D160/0D17C` 取边界 = 中心 ± 值/2），三档 {44,52,60}，开局中档 52；`racket.bin` 16+20+16=52 正好对上
- [x] 道具系统：一颗道具就是一个 `scene/item.tscn`（Area2D + AnimatedSprite2D + 26×22 判定盒），
      挂到 `Items` 容器下自己下落（31.25 px/s）、自己消失，撞到挡板（层 16）就发 `collected` 信号。
      同屏上限 20 颗（原版 20 槽）+ 14 种效果
      （多球 / 挡板宽窄 / 自动发球 / 加命 / 减命 / 加分 / 球快慢 / 变宽球 / 穿透球 / 挡板极速）
      全部按原版 `0x80A382F0` 跳转表实现，数值见 `../docs/code-analysis.md` 3.4.5
- [x] 多球：球从单节点改成数组（`script/ball.gd`），最多 9 颗；掉球规则改为**球全掉光才扣命**
- [x] 道具掉落 1:1：`b.bin` 尾段那张表 → `assets/data/drops.json`，每关列出「哪一格掉 + 4 个候选类型」。
      只有 3 号钻石砖会查表，命中就 `rand() % 4` 挑一个；0 号机关砖引爆时，被波及的钻石砖
      也按自己的格刷一个（同一个生成入口的第二个调用点）。
      全 51 关 425 个有效点，375 个落在钻石砖上（`--droptest` 可复核）。
      5 号金砖不掉道具（已按反汇编更正，早先的「必掉一个」是误判）
- [x] 5 号金砖 = **下层砖的钥匙**：碎掉不加分、不掉道具，但会把 `levels.json` 里的 `layer2`
      从中心列向两侧逐列搬上来（原版 `sub_80A066B0`，7 帧铺满 12 列），**上层有砖也照顶**。
      全 51 关恰好 22 关有金砖、22 关有下层，一一对应；关 5 就是"钢板阵底下藏 40 块炸弹砖"。
      下层砖在浮现前也算进剩余砖块数，`--revealtest` 可复核
- [x] ~~`str.bin` 文本编码~~ —— 已确认是死资源（`code.bin` 里 0 处引用、路径表无此名），界面文字全部走 `.s3dtex` 贴图，无需解

### 界面主干（标题 → 菜单 → 选关 → 对局）

- [x] 状态机骨架：`project.godot` 主场景改为 `scene/title.tscn`，进游戏后走
      `title → menu → select → game`，对局内 Esc 回选关、结算回选关
- [x] 存档 `autoload/save.gd`（autoload 名 `Save`）：`user://block_breaker.cfg`，
      存当前关 `level`、51 关高分表 `high`（-1 = 未解锁）、音效开关 `sound_on`
- [x] 标题页 `scene/title.tscn`：`splashbg` 铺满 + 底部暗带 + 闪烁 `PRESS SPACE`
- [x] 菜单 `scene/menu.tscn`：logo 区裁自 `splashbg`，6 项 START / CONTINUE GAME / LEVEL /
      HELP / SOUND / QUIT（y=118 起、行距 26），文字全部从 `cdwz.png` 逐行裁原版像素字，
      高亮是半透明白 + 金色描边
- [x] 音量滑条（**原版没有**，属补充）：`Save.volume` 11 档（0.0~1.0，步进 0.1），
      光标停在 SOUND 行时按 ← → 调，行下方 10 格金色音量条实时反馈；
      `Save.vol_db()` 给 dB 增益（0 档 = -80 dB），BGM 叠在 -13 dB 上、音效叠在 -6 dB 上，
      BGM 每帧比对、音效每次播放时取，改完立即生效
- [x] 选关 `scene/select.tscn`：`bt.png` 按世界号取横幅条（每条 23px）、未解锁画锁、
      已有分数画金色，左右切世界（5 个）、上下选关。锁是两张图：`suo_off.png`（灰，未选中）/
      `suo_on.png`（亮白，光标所在行）—— 原版 `suo.png` 是 18×11 并排两态，代码恒定裁右半，
      重制按选中状态分开用，两行节点 `Lock` / `LockSel` 只切显隐
- [x] 第 51 关可达：`b.bin` 是 51 关，但 `bt.png` 只有 5 条横幅（194×115），没地方另起世界，
      就把第 51 关挂在第 5 世界末尾多占一行（`_rows_of()`：前四个世界 10 行、最后一个 11 行，
      y=90+16×10=250）。`_ready` 反推光标也改成按行数夹，`Save.level=50` 现在会正确停在 51 上，
      不再错位到第 41 关。`_confirm` 加了 `lv >= 51` 保护
- [x] 命数改为 5（原版 `+0x390` 初值 5，此前误当 3）
- [x] 进场提示：原版没有独立状态，是状态 5 绘制尾部的 `+0xFAC` 倒计时（32 帧 ≈ 2.05 秒），
      场地中央两行 `START` / `LEVEL n`（`cdwz.png` 第 0/1 行 + 9×9 的 `shuzi_f.png` 关号，
      落在 y=125 / 165，见 `../docs/code-analysis.md` 3.4.7）。进关、过关进下一关、暂停页
      RESTART 都会重新计时；开菜单时立刻收掉（原版这一整段只在状态 5 里画）
- [x] 失败结算不再直接回选关：原版是**二选一菜单**（`RETRY` / `SAVE & QUIT`），
      已按状态 16 还原（见上一节），RETRY 走「命回 5 + 分数清零 + 重载本关」
- [ ] 一处刻意偏离原版：原版菜单只有 4 项、没有选关和帮助入口，这里加了 LEVEL / HELP
- [ ] 原版菜单是 4 项固定 y=80/112/144/176，本项目 6 项重排成 y=122 起、间距 27

### 暂停 / 帮助 / 音乐

- [x] 暂停页（原版 `bzwz.png` 里写的 "Open Menu — Play Key"）：Esc 打开，只改状态不动物理，
      球和道具原地冻结。三项 CONTINUE GAME / RESTART / QUIT 的位置和文字现在写在
      `game.tscn` 的 `Pause` 子树里（Label + ttf + 高亮框），脚本 `refreshPause()` 只挪高亮框、
      填底部中文说明。`--pausetest` 可打印
      「暂停 90 帧球位移 0.000 / 继续后恢复 / RESTART 砖块回满且分数保留」
- [x] 帮助页 `scene/help.tscn`：整页就是 `bzwz.png`（188×109，自带黑底和 "Break Brick" 标题，
      内容是 Move Left / Move Right / Emit Ball / Open Menu 四条按键说明），任意键返回
- [x] 背景音乐 `autoload/bgm.gd`（autoload 名 `Bgm`）：`title.wav`（6.7 秒）循环，-13 dB。
      原版全游戏就这一首曲子，播放入口 `0x80A0D838(music, &snd, loop, 7)` 第 3 个参数是循环标志
- [x] 音效开关真正生效：`_play()` 开头检查 `Save.sound_on`（原版 `+0xC5`），
      `Bgm` 每帧比对存档里的开关，关掉立刻停
- [x] 全通关结局 `scene/ending.tscn`（**原版没有这一屏**）：原版最后一关过关选 NEXT 时
      `sub_80A0773C` 判 `+0x380 >= +0x37C` 直接存档回菜单。这里补一页「ALL CLEAR」：
      大 WIN 取 `chenggong.png` 的 `#18 (0,207,116×46)`，礼花是同一张图中段 8 团碎片的
      随机下落（54 颗、24~64 px/s），文字走 ttf（51/51 STAGES + 各关最高分之和），任意键回标题

## 与原版的差异

上面带 `[ ]` 或标了「原版没有」的条目，集中列在这里。新增任何**原版不存在**的行为，
必须在 `code_design.md` §7.4 的要求下登记到这张表，并在代码注释里注明，别混在还原逻辑里。

| 偏离项 | 原版行为 | 本项目做法 | 位置 |
| --- | --- | --- | --- |
| 全通关结局页 | `sub_80A0773C` 判到 51 关直接存档回菜单，没有结局画面 | 加一页 ALL CLEAR（大 WIN + 礼花 + 总分） | `scene/ending.tscn` |
| 音量滑条 | 只有 `+0xC5` 布尔开关 | 11 档滑条 + 行下方 10 格音量条，BGM/音效分别叠 -13/-6 dB | `save.gd` `menu.gd` `bgm.gd` |
| 主菜单 6 项 | 4 项，y 固定 80/112/144/176 | 加 LEVEL / HELP 两项，y=118 起、行距 26 | `menu.gd` |
| 结算页压暗 | `+0xAE8` 那张背景未定位到 | 结算页 `Result/Dim` 是 ColorRect：动画期 0.25、定格后 0.62 | `game.gd` `refreshResult()` |
| 结算/暂停页选中光标 | `jiantou.png` 箭头钉在 `x=45` | 改用金色描边高亮框 + 文字提亮（与菜单/选关一致），箭头不再画 | `game.tscn` |
| 挡板场景化 | 原版一个 ctx 字段簇 | `scene/paddle.tscn` + `paddle.gd`，绘制/档位/下沉演出全在里面 | `paddle.gd` |
| 穿透球皮肤 | 组 3 = 10×10 紫球 | 照抄组表，另外多画一圈淡蓝光环，一眼看出处于穿透态 | `ball.gd` |
| 字体 | 点阵表 `shuzi_a..g` / `cdwz` / `bzwz` | 统一 ttf，走 `UI.font()`，改 `FONT_PATH` 一处全局生效 | `ui_font.gd` |
| 第 51 关的位置 | 51 关 | `bt.png` 只有 5 条横幅，挂第 5 世界末尾多占一行 | `select.gd` |
| 音效采样率 | 原版 war 音频 | 重采样到 16000 Hz | `assets/sound/` |
| 进场提示少一张小图 | 提示段开头还 `blit(+0x358)` 一张约 160×15 的图到 `(40,108)` | 该图未能在 51 张纹理里对上号，先不画，只留 START / LEVEL n | `game.gd` `drawIntro()` |

## 调试钩子

`game.tscn` 的钩子全在子节点 `Debug`（`script/game_debug.gd`）里：`_ready` 解析 `--` 之后的
参数、等 `Game._ready` 跑完再分派，正式对局不带参数时一行都不执行。`game.gd` 只保留
`noSave` / `suppressDrops` 两个开关给它们改。

| 参数 | 作用 |
| --- | --- |
| `--auto` | 对局自动演示（挡板跟球、自动发球），配合 `--level=N` 指定关卡 |
| `--clear` | 配合 `--auto`，开局把砖块清到只剩几块，方便看结算 |
| `--hittest` | 8 种砖 × 4 个方位各打一遍，打印碎/不碎，核对耐久与半砖半铁 |
| `--pause` | 开局直接进暂停页（截图用） |
| `--pausetest` | 验证暂停冻结、CONTINUE 恢复、RESTART 回满砖块 |
| `--droptest` | 摊开 51 关掉落表，核对落点，并真砸本关挂钩钻石砖看场上道具数涨没涨 |
| `--blasttest` | 把本关所有 0 号机关砖一次性入队跑到排空，打印炸掉多少块、得多少分（分 = 块数 × 20） |
| `--revealtest` | 碎掉本关 5 号金砖，逐步打印下层浮现搬了哪两列、剩余砖块数怎么变 |
| `--dietest` | 开局跑 30 个物理帧后直接进掉球演出，配合 `--shotframe` 截挡板下沉/爆炸帧 |
| `--skin=0\|1` | 直接给所有球套皮肤：`0` 普通球（组 0，8×8 橙火球）、`1` 变宽球（组 1，11×11），截图对比用 |
| `--shot=<绝对路径>` | 任意场景截一张图存 PNG 后退出。只有 `game` 场景按**物理帧**计（`Debug` 节点数帧，和 die / result 状态对齐）；别的场景走 autoload `Shot` 按渲染帧计 |
| `--shotframe=<N>` | 截图前等待的帧数，默认 12；小于 5 会截到黑屏 |
| `--menusel=<N>` | 菜单直接把光标放到第 N 项（`4` 就是 SOUND，用来截音量条） |

截图示例：

```powershell
& $godot --path game --position -2000,-2000 --resolution 480x640 `
  res://scene/menu.tscn -- "--shot=D:\menu.png" "--shotframe=14"
# 暂停页
& $godot --path game --position -2000,-2000 --resolution 480x640 `
  res://scene/game.tscn -- "--shot=D:\pause.png" "--shotframe=14" --pause --level=4
```

## 输入映射

| 动作 | 键盘 | 手柄 |
| --- | --- | --- |
| `move_left` / `move_right` | A / D、← / → | D-pad 左/右、左摇杆 X 轴 |
| `launch` | Space | A |
| `pause` | Esc | Start |
| `ui_up` / `ui_down` | ↑ / ↓ | D-pad 上/下、左摇杆 Y 轴（Godot 内置） |
| `ui_accept` | Enter / Space | 走 `launch`：菜单和选关页两个都认 |

原版是掌机 d-pad，手柄映射按「D-pad 优先、左摇杆兜底」配。菜单 / 选关 / 结算都同时接受
`ui_accept` 和 `launch`，所以手柄 A 键一路能用下来。

物理层命名：1 `ball`、2 `brick`、3 `wall`、4 `item`、5 `paddle`。

第 5 层是给道具检测用的：挡板的 `collision_layer` 是 `4|16`（`paddle.gd` 的 `LAYER = 20`），
道具的 Area2D 只 mask 16。不能让道具 mask 4 —— 两边墙也在 4 层，贴着墙掉下来的道具会被墙「吃掉」。

> `scale = Vector2(2,2)` 写在 `game.gd` 的 `_enter_tree` 里，不能挪到 `_ready`：
> 挡板和三面墙是场景节点，早于 `_ready` 就登记物理刚体了，晚设缩放会让它们先按 1 倍入册，
> 之后新生成的道具（带缩放）会跟「没缩放的挡板」判一次假重叠，一出生就被吃掉。

## 导出

`export_presets.cfg` 里配好了 **Windows Desktop**（`../build/BlockBreaker.exe`）和 **Linux**（`BlockBreaker.x86_64`），
两边都排除了 `shot_*.png`（截图）和 `tools/*`（构建脚本）。

> 这份 `export_presets.cfg` **不入库**（`.gitignore` 已排除）：里面会混进每台机器自己的模板路径和签名信息。
> 仓库里保留的是 `export_presets.example.cfg`，`tools/build.ps1` 发现真文件不在会自动复制一份出来。

```powershell
pwsh tools/build.ps1            # 导 Windows + Linux，产物进 build/
pwsh tools/build.ps1 -Only win  # 只导 Windows
pwsh tools/build.ps1 -Pack      # 只打 pck，不需要导出模板，用来验证资源配置
```

`build.ps1` 找 Godot 的顺序是：环境变量 `GODOT` → 本机默认路径 → PATH 里的 `godot`，
换机器时设一下 `GODOT` 就行，不用改脚本。

**Godot 4 的导出模板和编辑器是分开装的**，模板没装时 `--export-release` 会直接失败并报
「在预期路径处未找到导出模板」。装法：编辑器 → 编辑器菜单 → 管理导出模板 → 下载并安装（约 800 MB，一次就够）。
`build.ps1` 会先查这一层，缺了就打印上面这段而不是丢一段原始报错。

`-Pack` 这条路不需要模板，能完整验证「资源过滤 + 场景加载」是通的：产出的 pck 可以直接
`godot --headless --main-pack build/xxx.pck` 跑起来，实测 60 帧零错误。

## 版权

原版素材版权归原作者所有，本仓库只做技术研究与重制演示，不用于任何商业用途。