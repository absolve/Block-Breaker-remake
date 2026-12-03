# extract_all.ps1 —— 一键跑完整条提取链
#
# 用法:
#   .\tools\extract_all.ps1
#   .\tools\extract_all.ps1 -App "oldgame\Block Breaker (English).app" -Out extracted
#
param(
    [string]$App = "oldgame\Block Breaker (English).app",
    [string]$Out = "extracted"
)

$ErrorActionPreference = 'Stop'
$env:PYTHONIOENCODING = 'utf-8'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

Write-Host "== 1/4 解包容器" -ForegroundColor Cyan
py -3 tools\dingoo_app.py unpack $App -o $Out

Write-Host "== 2/4 纹理 -> PNG" -ForegroundColor Cyan
Get-ChildItem "$Out\res" -Directory | ForEach-Object {
    py -3 tools\s3dtex.py $_.FullName -o (Join-Path $Out ("png\" + $_.Name))
}

Write-Host "== 3/4 音频 -> WAV" -ForegroundColor Cyan
Get-ChildItem "$Out\res" -Directory | ForEach-Object {
    py -3 tools\war_audio.py $_.FullName -o (Join-Path $Out ("wav\" + $_.Name))
}

Write-Host "== 4/4 反汇编 + 交叉引用表" -ForegroundColor Cyan
py -3 tools\s2d_dis.py asm --app $App -o "$Out\asm"

Write-Host "完成. 产物:" -ForegroundColor Green
Write-Host "  $Out\code.bin         MIPS 镜像 (base 0x80A00000)"
Write-Host "  $Out\res\pak_*        原始资源 (s3dtex / war / bin)"
Write-Host "  $Out\png\pak_*        纹理 PNG"
Write-Host "  $Out\wav\pak_*        音频 WAV"
Write-Host "  $Out\asm\*.asm|csv    反汇编 / 函数表 / 字符串与引用"