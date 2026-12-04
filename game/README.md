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
| `--sfxtest` | 打印 9 个音效的时长/采样率/声道数 + 原版映射表，并试播一遍 |
| `--padlevel=N` | 直接把挡板设成第 N 档（0/1/2 → 全宽 44/52/60），截图对比用；要写在 `--level=` 后面 |
| `--items` | 14 种道具 7×2 铺在场地中间且不下落，核对 `item.png` 切分 |
| `--shot=路径` / `--shotframe=N` | 第 N 帧（默认 8）存一张 png 后退出 |

- 首次打开会导入 `assets/` 下 61 个文件，生成 `.import` 与 `.godot/`（后者已在 gitignore 里）。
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
│   ├── sprite/        # 51 张 PNG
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
│   └── game.tscn      # 对局：Paddle(AnimatableBody2D) / Bricks / 三面墙（球是代码动态创建的）
└── script/
    ├── save.gd        # autoload Save：关卡进度 / 高分表 / 音效开关，存 user://
    ├── bgm.gd         # autoload Bgm：title.wav 循环播放，跟着音效开关起停
    ├── title.gd
    ├── menu.gd
    ├── help.gd
    ├── ending.gd      # 结局页：大 WIN + ALL CLEAR + 总分 + 礼花下落
    ├── select.gd
    ├── screen_shot.gd # UI 场景的 --shot 截图钩子
    ├── main.gd
    ├── level_data.gd  # 读 levels.json，提供网格 / 格心坐标
    ├── brick.gd       # class_name Brick：StaticBody2D，一格一个，自带 Sprite2D 切图
    ├── brick_fx.gd    # 碎砖序列特效
    ├── ball.gd        # class_name Ball：CharacterBody2D，每颗球自带 vel/尺寸/球模式
    └── game.gd        # 对局逻辑：物理节点只做检测，反弹/球速/得分/道具手算
```

球的检测走 `CharacterBody2D.move_and_collide()`，挡板是 `AnimatableBody2D`（位置自己写），
砖块是 `StaticBody2D`（一格一个节点）。反弹方向仍然用原版的**最小重叠轴**，不用物理法线。
物理帧已设成 64Hz，与原版一致。

参考工程里还有 `autoload/`（GameState / Settings / SfxManage / I18n / Transition）、`lang/`、
`font/ui_theme.tres`、`shaders/`，本项目等玩法规格定下来再补，避免先堆空壳。

## 当前状态

- [x] 素材提取（CCDL 容器 / pak / s3dtex / war 全部跑通，见 `../tools/README.md`）
- [x] 工程骨架：视口、输入映射、资源导入、占位主场景
- [x] 关卡数据还原：`b.bin` 51 关 → `assets/data/levels.json`，`script/level_data.gd` 读取
- [x] 可玩原型 `script/game.gd`：关卡摆砖 + 挡板加速度 + 球碰撞 + 发射角度（参数全部照抄原版）
- [x] 砖墙几何校正：原点 (6,32)、格 19×10、步长 12，顶部 32px 是状态栏
- [x] 改用 Godot 物理节点做检测（CharacterBody2D / AnimatableBody2D / StaticBody2D），反弹仍手算
- [x] 砖块贴图：**按 `brick.bin` 帧表取真矩形**（`frames.json`，组号=类型号，12 种砖各不相同，含第 1 行那 1 格）
- [x] 球 / 挡板贴图：球在 `ball.png` 里横排 6 格（每格 10px）：`0` 紫球 / `1` 绿球 / `2~5` 橙红碎块。
      **原版画球走 `sub_80A2F7A4` → `sub_80A2EB6C`，第 7 个参数直接拿球对象 `+0x38` 当帧号**，
      而 `+0x38` 只有两处写入：道具 9（变宽球）写 `1`、道具 10（穿透球）写 `3`。所以真正常用的皮肤是
      「普通/待发射 = 帧 0 紫」「变宽球 = 帧 1 绿」，穿透球在原版会掉进橙红碎块帧（遗留），
      这里回落到帧 0 并保留一圈淡蓝光环。挡板按 `racket.bin` 组 3/4/5 切 16+20+16，中段拉到当前档位宽（44/52/60）
- [x] 背景与边框：`beijing_[a..e]`(228×274) 画在 (6,23)、`casing`(240×320) 盖在最上层（色键 `0x000e` 已抠），HUD 数字写进边框自带格子里
- [x] 音效：9 个 `.wav` 全部接上，**按反汇编的「事件 → id」一一对位**（见 `docs/code-analysis.md` 音效表）：
  发射 9 / 撞墙 6 / 撞板 7 / 1 号砖碎 5 / 2 号砖碎 4 / 只裂·钢板·铁半边 6 / 道具 8 / 掉球 2 / 过关 1 / 没命 3；
  每音色 7 个播放器（对应原版声道池 1..7），`--sfxtest` 可自检
- [x] 得分：原版字段是 `screen+0xCC`，1 号砖 +10、2/11 号 +30，HUD 中间长条显示分数
- [x] 砖块耐久：类型 2 → 10 → 11 三下才碎（前两下只换裂纹贴图），其余类型一下碎
- [x] 过关 / 失败结算：原版是**状态 15（`0x80A064D0`）**，锚点 (120,108)、每帧只画当前步那一组，
      步表 `{组号,帧数}` 全是 1 帧（成功 10 步 / 失败 11 步）。**原版 64Hz 下整段只有 0.16 秒，
      礼花来不及看见**，这里每步停 3 个物理帧（`RESULT_STEP_TICKS`），总长约 0.47 秒；
      三行数字 y=40 通关数、y=70 分数、y=208 关号
- [x] 结算礼花：就在同一个图集的组里，不是额外素材。`sucessful` 的 10 组每组是
      「1 个大 WIN + 2~3 团彩色碎片」，碎片用 `#10 (42,71,47×42)` / `#12 (0,117,32×34)` /
      `#13 (32,116,47×42)` / `#7 (157,35,32×36)` 这几张。`--resultanim=win --shotframe=15`
      能截到 WIN 中部带蓝、橙、白礼花的那一帧
- [x] 结算后的二选一过场：原版状态 17（`0x80A0718C` 过关）/ 16（`0x80A07440`），
      选项行 `y = 119 + 27*sel`、光标 `x=45`、两行文字 `y=124 / 150`；
      过关 `NEXT STAGE`（进下一关，最后一关存档回菜单）/ `QUIT`，
      失败 `RESTART`（命回 5 + 分数清零 + 重载本关）/ `QUIT`。跑 `--resulttest` 可验证四条出口
- [x] 结算选项文字已换成原版素材：就是 `cdwz.png` 的第 3/6/7 行（NEXT STAGE / RESTART / QUIT），
      `sub_80A0BE5C` 传的行偏移 30/75/90 除以 15 正好是行号；光标是 `jiantou.png`。
      注意原版选项 1 写的是 **QUIT** 不是 "SAVE & QUIT"（行为上是先存最高分再回菜单）
- [ ] 一处刻意偏离原版：这页给了一层压暗。原版 `+0xAE8` 那张背景没定位到
      （`splashbg.png` 已排除：铺上去是标题 logo，跟文字打架），最可能是沿用对局的 `beijing_*`。
      压暗分两档：**动画阶段 25%**（不然 WIN 被压成灰、礼花看不见），定格进菜单后 62%
- [x] 字体：**不追原版的点阵表**（`shuzi_a..g` 数字、`cdwz`/`bzwz` 菜单字），统一走 ttf。
      所有 `draw_string` 从 `script/ui_font.gd`（autoload `UI`）取字体，改一处即全工程生效；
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
- [x] 道具系统：20 槽池 + 每帧 128 px/s 下落 + 挡板 AABB 拾取，14 种效果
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
- [x] 存档 `script/save.gd`（autoload 名 `Save`）：`user://block_breaker.cfg`，
      存当前关 `level`、51 关高分表 `high`（-1 = 未解锁）、音效开关 `sound_on`
- [x] 标题页 `scene/title.tscn`：`splashbg` 铺满 + 底部暗带 + 闪烁 `PRESS SPACE`
- [x] 菜单 `scene/menu.tscn`：logo 区裁自 `splashbg`，6 项 START / CONTINUE GAME / LEVEL /
      HELP / SOUND / QUIT（y=118 起、行距 26），文字全部从 `cdwz.png` 逐行裁原版像素字，
      高亮是半透明白 + 金色描边
- [x] 音量滑条（**原版没有**，属补充）：`Save.volume` 11 档（0.0~1.0，步进 0.1），
      光标停在 SOUND 行时按 ← → 调，行下方 10 格金色音量条实时反馈；
      `Save.vol_db()` 给 dB 增益（0 档 = -80 dB），BGM 叠在 -13 dB 上、音效叠在 -6 dB 上，
      BGM 每帧比对、音效每次播放时取，改完立即生效
- [x] 选关 `scene/select.tscn`：`bt.png` 按世界号取横幅条（每条 23px）、未解锁画 `suo.png`、
      已有分数画金色，左右切世界（5 个）、上下选关
- [x] 第 51 关可达：`b.bin` 是 51 关，但 `bt.png` 只有 5 条横幅（194×115），没地方另起世界，
      就把第 51 关挂在第 5 世界末尾多占一行（`_rows_of()`：前四个世界 10 行、最后一个 11 行，
      y=90+16×10=250）。`_ready` 反推光标也改成按行数夹，`Save.level=50` 现在会正确停在 51 上，
      不再错位到第 41 关。`_confirm` 加了 `lv >= 51` 保护
- [x] 命数改为 5（原版 `+0x390` 初值 5，此前误当 3）
- [x] 失败结算不再直接回选关：原版是**二选一菜单**（`RETRY` / `SAVE & QUIT`），
      已按状态 16 还原（见上一节），RETRY 走「命回 5 + 分数清零 + 重载本关」
- [ ] 一处刻意偏离原版：原版菜单只有 4 项、没有选关和帮助入口，这里加了 LEVEL / HELP
- [ ] 原版菜单是 4 项固定 y=80/112/144/176，本项目 6 项重排成 y=122 起、间距 27

### 暂停 / 帮助 / 音乐

- [x] 暂停页（原版 `bzwz.png` 里写的 "Open Menu — Play Key"）：Esc 打开，只改状态不动物理，
      球和道具原地冻结。三项 CONTINUE GAME / RESTART / QUIT 复用 `cdwz.png` 第 4/5/6 行，
      这三行在主菜单里没用上，本来就是留给暂停页的。`--pausetest` 可打印
      「暂停 90 帧球位移 0.000 / 继续后恢复 / RESTART 砖块回满且分数保留」
- [x] 帮助页 `scene/help.tscn`：整页就是 `bzwz.png`（188×109，自带黑底和 "Break Brick" 标题，
      内容是 Move Left / Move Right / Emit Ball / Open Menu 四条按键说明），任意键返回
- [x] 背景音乐 `script/bgm.gd`（autoload 名 `Bgm`）：`title.wav`（6.7 秒）循环，-13 dB。
      原版全游戏就这一首曲子，播放入口 `0x80A0D838(music, &snd, loop, 7)` 第 3 个参数是循环标志
- [x] 音效开关真正生效：`_play()` 开头检查 `Save.sound_on`（原版 `+0xC5`），
      `Bgm` 每帧比对存档里的开关，关掉立刻停
- [x] 全通关结局 `scene/ending.tscn`（**原版没有这一屏**）：原版最后一关过关选 NEXT 时
      `sub_80A0773C` 判 `+0x380 >= +0x37C` 直接存档回菜单。这里补一页「ALL CLEAR」：
      大 WIN 取 `chenggong.png` 的 `#18 (0,207,116×46)`，礼花是同一张图中段 8 团碎片的
      随机下落（54 颗、24~64 px/s），文字走 ttf（51/51 STAGES + 各关最高分之和），任意键回标题

## 调试钩子

| 参数 | 作用 |
| --- | --- |
| `--auto` | 对局自动演示（挡板跟球、自动发球），配合 `--level=N` 指定关卡 |
| `--clear` | 配合 `--auto`，开局把砖块清到只剩几块，方便看结算 |
| `--hittest` | 8 种砖 × 4 个方位各打一遍，打印碎/不碎，核对耐久与半砖半铁 |
| `--pause` | 开局直接进暂停页（截图用） |
| `--pausetest` | 验证暂停冻结、CONTINUE 恢复、RESTART 回满砖块 |
| `--droptest` | 摊开 51 关掉落表，核对落点，并真砸本关挂钩钻石砖看道具槽涨没涨 |
| `--blasttest` | 把本关所有 0 号机关砖一次性入队跑到排空，打印炸掉多少块、得多少分（分 = 块数 × 20） |
| `--revealtest` | 碎掉本关 5 号金砖，逐步打印下层浮现搬了哪两列、剩余砖块数怎么变 |
| `--skin=0\|1` | 直接给所有球套皮肤：`0` 普通紫球（10×10）、`1` 变宽绿球（20×10），截图对比用 |
| `--shot=<绝对路径>` | 任意场景截一张图存 PNG 后退出（UI 场景挂了 `screen_shot.gd`） |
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

物理层命名：1 `ball`、2 `brick`、3 `wall`、4 `item`。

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