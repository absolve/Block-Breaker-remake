# Block Breaker Remake —— Godot 工程

原版《Block Breaker》（丁果 A320，2008 年左右的国产掌机内置游戏）的非商业重制，仅供学习研究。
结构与同机的《Dingoo Snake》重制工程保持一致，方便两边互相对照。

## 打开 / 运行

- 引擎：Godot **4.7**（GL Compatibility 渲染后端）。这台机器在 `E:\Godot_v4.7.2-stable_win64.exe`。
- 直接用 Godot 打开本目录（`project.godot` 在这里），F5 运行。
- 命令行跑：

```powershell
& 'E:\Godot_v4.7.2-stable_win64_console.exe' --path 'E:\Block-Breaker-remake\game'
```

**操作**：标题画面按空格进对局；对局里 A/D 或 ←/→ 移动挡板，空格发射，Esc 回标题。

想直接看某一关（跳过标题）：

```powershell
& 'E:\Godot_v4.7.2-stable_win64_console.exe' --path 'E:\Block-Breaker-remake\game' res://scene/game.tscn -- --level=30
```

无头跑一局自动测试、或存一张视口截图：

```powershell
& '...console.exe' --headless --path game res://scene/game.tscn -- --auto --level=30
& '...console.exe' --path game --position -2000,-2000 res://scene/game.tscn -- "--shot=E:\shot.png" --level=0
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
| `--item=N` | 在挡板上方摆 4 颗 N 号道具，开局就能吃到（验证效果用） |
| `--items` | 14 种道具 7×2 铺在场地中间且不下落，核对 `item.png` 切分 |
| `--shot=路径` / `--shotframe=N` | 第 N 帧（默认 8）存一张 png 后退出 |

- 首次打开会导入 `assets/` 下 61 个文件，生成 `.import` 与 `.godot/`（后者已在 gitignore 里）。

## 视口

原机是 **竖屏 240x320**，这里按 2 倍整数放大做 480x640 视口，`stretch/mode="viewport"`，
默认纹理过滤设为 Nearest（`rendering/textures/canvas_textures/default_texture_filter=0`），
保证像素图放大后不糊。所有坐标按原机像素写，再统一 ×2，别用 1.5 倍这种非整数缩放。

## 目录

```
game/
├── project.godot
├── icon.svg
├── assets/            # 从原版 .app 提取的素材（见 assets/README.md）
│   ├── sprite/        # 51 张 PNG
│   ├── sound/         # 10 个 WAV
│   └── data/          # levels.json（51 关）+ frames.json（图集切分表），由 tools 导出后入库
│                      # 原始 .bin 表不入库（.gitignore 已排除），需要时用 tools/bin_table.py 等重新生成
├── scene/
│   ├── title.tscn     # 标题页（主场景）
│   ├── menu.tscn      # 主菜单 5 项
│   ├── select.tscn    # 选关：5 世界 × 10 关
│   ├── main.tscn      # 旧骨架，已不作入口
│   └── game.tscn      # 对局：Paddle(AnimatableBody2D) / Bricks / 三面墙（球是代码动态创建的）
└── script/
    ├── save.gd        # autoload Save：关卡进度 / 高分表 / 音效开关，存 user://
    ├── title.gd
    ├── menu.gd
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
- [x] 球 / 挡板贴图：球取 `ball.bin` 组 3 → `Rect2(0,0,10,10)`；挡板按 `racket.bin` 组 3/4/5 切 16+20+16，中段拉到 88 宽
- [x] 背景与边框：`beijing_[a..e]`(228×274) 画在 (6,23)、`casing`(240×320) 盖在最上层（色键 `0x000e` 已抠），HUD 数字写进边框自带格子里
- [x] 音效：9 个 `.wav` 接上（发射/撞墙/撞板/碎砖/裂砖/掉球/过关/失败），每音色 6 个播放器轮转
- [x] 得分：原版字段是 `screen+0xCC`，1 号砖 +10、2/11 号 +30，HUD 中间长条显示分数
- [x] 砖块耐久：类型 2 → 10 → 11 三下才碎（前两下只换裂纹贴图），其余类型一下碎
- [x] 过关 / 失败结算：原版是**状态 15（`0x80A064D0`）**，锚点 (120,108)、每帧只画当前步那一组，
      步表 `{组号,帧数}` 全是 1 帧（成功 10 步 / 失败 11 步 ≈ 0.16 秒闪完）；三行数字
      y=40 通关数、y=70 分数、y=208 关号；任意键退出。过关进下一关（保留分数），三条命用光回第 1 关
- [ ] 两处刻意偏离原版：①末步原版被 `gi < 步数-1` 跳过（画空），这里定格在面积最大的完整词上；
      ②原版按键是「任意键」，这里只认 Space / Esc（并给了 0.45 秒缓冲）
- [ ] 结算之后的过场：状态 16（`0x80A07440` 失败后）、状态 17（`0x80A0718C` 过关后）还没细读
- [ ] 结算页的礼花与点阵数字（`shuzi_a..g`）未接，数字用默认字体
- [ ] 砖块真实分值：4（红）/5（金）/6–9 的分值未解，暂时都按 10 分
- [x] 碎裂动画：`brick.bin` 末尾 6 套序列按 `brick_hit` 的变体号播放（`script/brick_fx.gd`），
      变体表 0/1/2/3/4 分别对应蓝碎屑/绿碎屑/橙火球/六帧大火球/四帧火球
- [ ] 3 号金钻石砖：原版只刷特效不改网格，但它计入剩余数，说明有别的路径能打掉（疑似 4 号砖的爆炸链）
- [ ] 4 号钢板砖的爆炸链；它原版**不计入剩余数**
- [ ] 挡板真实宽度存疑：图里条只有 52 px，逻辑用的 44 半宽（88），等模拟器截图定
- [x] 道具系统：20 槽池 + 每帧 128 px/s 下落 + 挡板 AABB 拾取，14 种效果
      （多球 / 挡板宽窄 / 自动发球 / 加命 / 减命 / 加分 / 球快慢 / 变宽球 / 穿透球 / 挡板极速）
      全部按原版 `0x80A382F0` 跳转表实现，数值见 `../docs/code-analysis.md` 3.4.5
- [x] 多球：球从单节点改成数组（`script/ball.gd`），最多 9 颗；掉球规则改为**球全掉光才扣命**
- [ ] 道具掉落的一处近似：原版是关卡脚本指定格子在掉，脚本表还没挖出来，现按 16% 概率掉落
      （`ITEM_DROP_CHANCE`，调 0 即关闭）
- [ ] `str.bin` 文本编码 —— 要把原版界面 1:1 还原就得先啃这块

### 界面主干（标题 → 菜单 → 选关 → 对局）

- [x] 状态机骨架：`project.godot` 主场景改为 `scene/title.tscn`，进游戏后走
      `title → menu → select → game`，对局内 Esc 回选关、结算回选关
- [x] 存档 `script/save.gd`（autoload 名 `Save`）：`user://block_breaker.cfg`，
      存当前关 `level`、51 关高分表 `high`（-1 = 未解锁）、音效开关 `sound_on`
- [x] 标题页 `scene/title.tscn`：`splashbg` 铺满 + 底部暗带 + 闪烁 `PRESS SPACE`
- [x] 菜单 `scene/menu.tscn`：logo 区裁自 `splashbg`，5 项 START / LEVEL / CONTINUE GAME /
      SOUND / QUIT，文字全部从 `cdwz.png` 逐行裁原版像素字，高亮是半透明白 + 金色描边
- [x] 选关 `scene/select.tscn`：`bt.png` 按世界号取横幅条（每条 23px）、10 行关卡、
      未解锁画 `suo.png`、已有分数画金色，左右切世界（5 个）、上下选关
- [x] 命数改为 5（原版 `+0x390` 初值 5，此前误当 3）
- [ ] 两处刻意偏离原版：① 原版菜单只有 4 项、没有选关入口，这里加了 LEVEL；
      ② 失败结算回选关（原版回第 1 关）
- [ ] 原版菜单是 4 项固定 y=80/112/144/176，本项目 5 项重排成 y=130 起、间距 31

## 调试钩子

| 参数 | 作用 |
| --- | --- |
| `--auto` | 对局自动演示（挡板跟球、自动发球），配合 `--level=N` 指定关卡 |
| `--clear` | 配合 `--auto`，开局把砖块清到只剩几块，方便看结算 |
| `--shot=<绝对路径>` | 任意场景截一张图存 PNG 后退出（UI 场景挂了 `screen_shot.gd`） |
| `--shotframe=<N>` | 截图前等待的帧数，默认 12；小于 5 会截到黑屏 |

截图示例：

```
E:\Godot_v4.7.2-stable_win64.exe --path game --position -2000,-2000 ^
  --resolution 480x640 res://scene/menu.tscn -- "--shot=D:\menu.png" "--shotframe=14"
```

## 输入映射

| 动作 | 键 |
| --- | --- |
| `move_left` / `move_right` | A / D、← / → |
| `launch` | Space |
| `pause` | Esc |

物理层命名：1 `ball`、2 `brick`、3 `wall`、4 `item`。

## 版权

原版素材版权归原作者所有，本仓库只做技术研究与重制演示，不用于任何商业用途。