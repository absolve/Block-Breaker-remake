# Block-Breaker-remake

[English](README_EN.md) | [中文](README.md)

丁果 A320 上那款打砖块（《Block Breaker》）的 Godot 4.7 重制，目标按反汇编 1:1 还原。

## 文档入口

| 文件 | 内容 |
| --- | --- |
| [code_design.md](code_design.md) | **编码规范**：命名、格式、类型、代码顺序、项目架构、逆向硬规矩、自检要求 |
| [docs/code-analysis.md](docs/code-analysis.md) | **原版逆向分析**：全部数值、砖块表、道具跳转表、速度换算的唯一依据 |
| [game/README.md](game/README.md) | 工程说明：目录树、当前完成度、与原版的差异、调试钩子、导出方式 |
| [tools/README.md](tools/README.md) | 逆向工具链：容器解包、图集切分、关卡/掉落表导出、反汇编 dump |
| [game/assets/data/README.md](game/assets/data/README.md) | `levels.json` / `frames.json` / `drops.json` 的字段说明与生成方式 |

## 目录

```text
docs/        逆向分析文档
extracted/   反汇编与提取产物（不入库，可由 tools/ 重新生成）
oldgame/     原版 .app 归档
tools/       Python 逆向脚本 + 构建脚本
game/        Godot 工程
```

## 跑起来

```powershell
$c = 'Godot_v4.7.2-stable_win64_console.exe'
& $c --headless --path game --import                       # 首次导入
& $c --path game res://scene/title.tscn                    # 启动
& $c --headless --path game --quit-after 4000 res://scene/game.tscn -- --auto --level=3   # 自检
```

自检钩子全表见 [game/README.md](game/README.md#调试钩子)。

## 玩原版

`oldgame/Block Breaker (English).app` 是丁果 A320 上的原版程序本体（CCDL 包，4.4 MB），
想对照原版行为、或者单纯怀旧，直接拿模拟器跑它就行。

模拟器用 **DingooEmu**——丁果 A320 / 歌美 A330 的模拟器，Rust 编写，BSD-3-Clause 许可，
Windows / Linux / macOS 全平台，也是目前维护得比较勤的一个。

| 方式 | 地址 | 做法 |
| --- | --- | --- |
| 网页版（最快） | <https://AloysHF.github.io/DingooEmu/play.html> | 打开页面直接选 `.app`，核心编译成 WASM 在浏览器本地执行，文件不上传。只想看一眼原版长什么样用这个 |
| 独立版 | <https://github.com/AloysHF/DingooEmu/releases> | 下对应平台的压缩包，解压后 `dingoo-emu "oldgame/Block Breaker (English).app"` |
| RetroArch | <https://www.retroarch.com/> → Core Downloader | 装 **Dingoo Digital - Dingoo A320 / Gemei - Gemei A330 (DingooEmu)**，再 Load Content 选 `.app` |

项目主页：<https://github.com/AloysHF/DingooEmu>　核心文档：<https://docs.libretro.com/library/dingooemu/>

键盘映射（独立版与 RetroArch 默认一致）：

| 键盘 | 丁果按键 |
| --- | --- |
| 方向键 | 十字键 |
| X / Z | A / B |
| S / A | X / Y |
| Enter | START |
| 右 Shift | SELECT |
| Q / W | L / R 肩键 |
| Esc | 退出模拟器 |

丁果 A320 的屏幕是 320×240 横屏，而《Block Breaker》按 240×320 竖屏绘制，
所以模拟器里默认画面是侧着的——玩的时候把窗口转 90°（或者找模拟器的竖屏选项）就行。