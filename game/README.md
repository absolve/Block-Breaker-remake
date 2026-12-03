# Block Breaker Remake —— Godot 工程

原版《Block Breaker》（丁果 A320，2008 年左右的国产掌机内置游戏）的非商业重制，仅供学习研究。
结构与同机的《Dingoo Snake》重制工程保持一致，方便两边互相对照。

## 打开 / 运行

- 引擎：Godot **4.7**（GL Compatibility 渲染后端），本机在 `F:\Godot_v4.7.2-stable_mono_win64\`。
- 直接用 Godot 打开本目录（`project.godot` 在这里），F5 运行。
- 命令行跑：

```powershell
& 'F:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe' --path 'F:\Block-Breaker-remake\game'
```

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
│   └── data/          # 9 个 .bin 表数据，待解析（.bin 本身不入库，见该目录 README）
├── scene/
│   └── main.tscn      # 骨架入口：标题图占位
└── script/
    └── main.gd
```

参考工程里还有 `autoload/`（GameState / Settings / SfxManage / I18n / Transition）、`lang/`、
`font/ui_theme.tres`、`shaders/`，本项目等玩法规格定下来再补，避免先堆空壳。

## 当前状态

- [x] 素材提取（CCDL 容器 / pak / s3dtex / war 全部跑通，见 `../tools/README.md`）
- [x] 工程骨架：视口、输入映射、资源导入、占位主场景
- [ ] `str.bin` 文本编码、`.bin` 图集切分表 —— 要把原版界面 1:1 还原就得先啃这两块
- [ ] 主循环：球板/球/砖块/道具的物理与碰撞
- [ ] 关卡数据还原（原版关卡在 `b.bin` 里，未拆）

## 输入映射

| 动作 | 键 |
| --- | --- |
| `move_left` / `move_right` | A / D、← / → |
| `launch` | Space |
| `pause` | Esc |

物理层命名：1 `ball`、2 `brick`、3 `wall`、4 `item`。

## 版权

原版素材版权归原作者所有，本仓库只做技术研究与重制演示，不用于任何商业用途。