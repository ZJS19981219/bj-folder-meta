#requires -Version 5.1
<#
    生成拼音首字母表 lib\pinyin-initials.txt
    —— 表不随仓库分发（约 21 KB 纯数据），本地/CI 跑一次即可。
    数据来源：mozillazg/pinyin-data（MIT），只取每个汉字的第一个读音的首字母。
    用法：
        .\tools\make-pinyin-table.ps1                    # 联网下载数据源
        .\tools\make-pinyin-table.ps1 -Source pinyin.txt # 用本地数据源
#>
param(
    [string]$Source = '',
    [string]$OutFile = ''
)

$ErrorActionPreference = 'Stop'
$here = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$root = Split-Path -Parent $here
if (-not $OutFile) { $OutFile = Join-Path $root 'lib\pinyin-initials.txt' }

if (-not $Source) {
    $Source = Join-Path ([System.IO.Path]::GetTempPath()) 'pinyin-data.txt'
    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Host '下载数据源 pinyin-data …' -ForegroundColor Cyan
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/mozillazg/pinyin-data/master/pinyin.txt' `
            -OutFile $Source -UseBasicParsing
    }
}

$map = @{}
foreach ($line in (Get-Content -LiteralPath $Source -Encoding UTF8)) {
    if ($line -match '^U\+([0-9A-Fa-f]{4,6}):\s*([^\s#,]+)') {
        $cp = [Convert]::ToInt32($Matches[1], 16)
        $base = $Matches[2].Normalize([Text.NormalizationForm]::FormD) -replace '[^\x00-\x7F]', ''
        if ($base.Length -gt 0) { $map[$cp] = $base.Substring(0, 1).ToLower() }
    }
}

$start = 0x4E00
$end = 0x9FFF
$sb = New-Object System.Text.StringBuilder
for ($cp = $start; $cp -le $end; $cp++) {
    if ($map.ContainsKey($cp)) { [void]$sb.Append($map[$cp]) } else { [void]$sb.Append(' ') }
}

$dir = Split-Path -Parent $OutFile
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
[System.IO.File]::WriteAllText($OutFile, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))

Write-Host ("已生成 {0}（{1} 个码位，{2} 个汉字有读音）" -f $OutFile, $sb.Length, $map.Count) -ForegroundColor Green
