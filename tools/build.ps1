#requires -Version 7
<#
.SYNOPSIS
    一键导出 Block Breaker 重制版（Windows / Linux）。

.DESCRIPTION
    Godot 4 的导出模板和编辑器是分开装的，模板缺失时 --export-release 会直接失败。
    这个脚本先查模板，缺了就打印安装办法（而不是丢一段看不懂的报错），
    有模板就跑 export，最后把产物大小列出来。

.EXAMPLE
    pwsh tools/build.ps1              # 导 Windows + Linux
    pwsh tools/build.ps1 -Only win    # 只导 Windows
    pwsh tools/build.ps1 -Pack        # 不导可执行文件，只打 pck（无需模板，用来验证资源）
#>
param(
    [ValidateSet('all', 'win', 'linux')]
    [string]$Only = 'all',
    [switch]$Pack
)

$ErrorActionPreference = 'Stop'

$root   = Split-Path -Parent $PSScriptRoot
$game   = Join-Path $root 'game'
$outDir = Join-Path $root 'build'
# 优先级：环境变量 GODOT → 本机默认路径 → PATH 里的 godot
$godot  = $env:GODOT
if (-not $godot -or -not (Test-Path $godot)) {
    $godot = 'F:\Godot_v4.7.2-stable_win64_console.exe'
}
if (-not (Test-Path $godot)) {
    $godot = (Get-Command godot -ErrorAction SilentlyContinue)?.Source
}
if (-not $godot) {
    throw "找不到 Godot 可执行文件。设置环境变量 GODOT=你的 console 版 godot 路径，或改脚本里的 `$godot。"
}

# 导出预设不入库（每台机器自己的），第一次跑时从 example 复制一份出来
$preset    = Join-Path $game 'export_presets.cfg'
$presetEx  = Join-Path $game 'export_presets.example.cfg'
if (-not (Test-Path $preset)) {
    if (Test-Path $presetEx) {
        Copy-Item $presetEx $preset -Force
        Write-Host "已从 export_presets.example.cfg 生成 game/export_presets.cfg" -ForegroundColor DarkGray
    } else {
        throw "缺 game/export_presets.cfg，也没找到 export_presets.example.cfg。请在 Godot 里手动配置一次导出预设。"
    }
}

# 从 project.godot 里读版本号，避免两处手写不一致
$ver = (Select-String -Path (Join-Path $game 'project.godot') -Pattern '^config/version="(.+)"$').Matches[0].Groups[1].Value
if (-not $ver) { $ver = '0.0.0' }

$tplVer = (& $godot --version 2>&1 | Select-Object -First 1) -replace '^Godot Engine v', '' -replace '\.official.*$', ''
$tplDir = Join-Path $env:APPDATA "Godot\export_templates\$tplVer"

function Test-Template([string]$name) {
    return (Test-Path (Join-Path $tplDir "$name.exe")) -or (Test-Path (Join-Path $tplDir $name))
}

New-Item -ItemType Directory -Force -Path $outDir | Out-Null

if ($Pack) {
    # pck 不需要模板，能直接验证「资源配置 + 场景加载」是对的
    $pck = Join-Path $outDir "blockbreaker-$ver.pck"
    & $godot --headless --path $game --export-pack 'Windows Desktop' $pck 2>&1 |
        Select-String -Pattern 'ERROR|savepack' | Select-Object -Last 3
    if (Test-Path $pck) {
        '  pck  {0:N0} KB  {1}' -f ((Get-Item $pck).Length / 1KB), (Split-Path $pck -Leaf)
    }
    return
}

$needWin   = $Only -in @('all', 'win')
$needLinux = $Only -in @('all', 'linux')

if ($needWin -and -not (Test-Template 'windows_release_x86_64')) {
    Write-Host ''
    Write-Host "缺 Windows 导出模板：$tplDir\windows_release_x86_64.exe" -ForegroundColor Yellow
    Write-Host '  装法：Godot 编辑器 → 编辑器 → 管理导出模板 → 下载并安装（约 800 MB，一次就够）'
    Write-Host "  模板包：https://github.com/godotengine/godot/releases/download/$tplVer/Godot_v${tplVer}_export_templates.tpz"
    Write-Host '  装好后重跑本脚本。想先验证资源，可以加 -Pack 只打 pck（不需要模板）。'
    $needWin = $false
}
if ($needLinux -and -not (Test-Template 'linux_release.x86_64')) {
    Write-Host ''
    Write-Host "缺 Linux 导出模板：$tplDir\linux_release.x86_64" -ForegroundColor Yellow
    $needLinux = $false
}

$built = @()
if ($needWin) {
    $exe = Join-Path $outDir "BlockBreaker-$ver.exe"
    & $godot --headless --path $game --export-release 'Windows Desktop' $exe 2>&1 |
        Select-String -Pattern 'ERROR|savepack' | Select-Object -Last 3
    if (Test-Path $exe) { $built += $exe }
}
if ($needLinux) {
    $bin = Join-Path $outDir "BlockBreaker-$ver.x86_64"
    & $godot --headless --path $game --export-release 'Linux' $bin 2>&1 |
        Select-String -Pattern 'ERROR|savepack' | Select-Object -Last 3
    if (Test-Path $bin) { $built += $bin }
}

if ($built.Count -eq 0) {
    Write-Host ''
    Write-Host '没有产物。装好模板后重跑，或加 -Pack 只打 pck。' -ForegroundColor Yellow
    exit 1
}

Write-Host ''
Write-Host '产物：' -ForegroundColor Green
foreach ($f in $built) {
    $pck = "$f.pck"
    $size = (Get-Item $f).Length
    $extra = ''
    if (Test-Path $pck) { $size += (Get-Item $pck).Length; $extra = ' + .pck' }
    '  {0,10:N1} MB  {1}{2}' -f ($size / 1MB), (Split-Path $f -Leaf), $extra
}