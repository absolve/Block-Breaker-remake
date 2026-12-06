# Block-Breaker-remake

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