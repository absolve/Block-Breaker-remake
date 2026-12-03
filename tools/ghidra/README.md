# 用 Ghidra 反编译丁果 .app

`s2d_dis.py` 只能给你线性反汇编和引用关系。要看懂逻辑（类结构、状态机、关卡数据布局），
还是得上 Ghidra 出 C 伪代码。这个目录就是给它准备的导入参数和初始化脚本。

## 一、准备

1. 装 JDK 21（Ghidra 11.x 要求 JDK 21；你机器上已有的 Oracle 运行时如果版本够就不用重装）。
2. 下载 Ghidra 解压即用（官方 GitHub Releases：`https://github.com/NationalSecurityAgency/ghidra/releases`，
   下载慢的话用任意 GitHub 加速镜像拿 `ghidra_11.x_PUBLIC_xxxxx.zip`）。

## 二、导入参数（关键，填错就全乱）

先跑 `python tools/dingoo_app.py unpack ...` 拿到 `extracted/code.bin`，然后：

| 选项 | 值 |
| --- | --- |
| Format | Raw Binary |
| Language | `MIPS:LE:32:default` |
| Base Address | `0x80a00000` |
| Entry（可选） | `0x80a00310` |

注意是**小端**：Ingenic JZ4740 是 MIPS32 little-endian，选成 BE 会得到一坨垃圾指令。

## 三、初始化

导入后 Script Manager 里跑本目录的 `DingooSetup.java`，它会：

- 在 `0x80a00310`（程序入口）、`0x80a003f4`（`getext`）、`0x80a0040c`（`AppMain`）建函数并命名；
- 把整段 `0x80a00000..0x80a3ed67` 全量反汇编。

之后再 `Analysis -> Auto Analyze`（默认选项就行）。这样 jal 目标会被自动识别成函数，
跳转表也能被接上。

## 四、命令行批量跑（可选）

```
analyzeHeadless.bat C:\ghidra_proj Dingoo ^
  -import extracted\code.bin ^
  -processor "MIPS:LE:32:default" ^
  -loader BinaryLoader -loader-baseAddr 0x80a00000 ^
  -scriptPath tools\ghidra -postScript DingooSetup.java ^
  -analysisTimeoutPerFile 900
```

## 五、已知符号（先手工改名，省一大截时间）

程序里带着 C++ RTTI 名字，可以直接拿来给类命名：

| 字符串 | 说明 |
| --- | --- |
| `N5Brick10DZK_ScreenE` | `Brick::DZK_Screen` —— 游戏主界面/关卡逻辑 |
| `N3s2d8VID_implE` 等 | `s2d::VID_impl` —— 引擎层 2D 视频实现 |
| `FilePak::Locate` / `LoadFromPak` | 资源包查找与加载（对应 .app 里的 pak 表） |
| `Texture::CreateFromPak` / `CreateFromFile` | 纹理加载 |
| `AudioDevice` / `waveout_open` | 音频输出 |

字符串表在 `extracted/asm/strings.csv`，哪些代码引用了哪个字符串在 `string_xrefs.csv`，
配合 Ghidra 的 `Search -> For Strings` 能迅速把加载器、音效表、UI 表定位出来。