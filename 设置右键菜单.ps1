# 安装/卸载 资源管理器右键菜单（只写 HKCU，不需要管理员）
param([switch]$Uninstall)

$ErrorActionPreference = 'Stop'
$here = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$ps1 = Join-Path $here 'BJFolderMeta.ps1'

$keys = @(
    @{ Key = 'HKCU:\Software\Classes\Directory\shell\BJFolderMetaQuick'; Title = 'BJ 备注…'; Icon = 'imageres.dll,3'; Args = "-NoProfile -STA -ExecutionPolicy Bypass -File `"$ps1`" -Quick -Set `"%1`"" },
    @{ Key = 'HKCU:\Software\Classes\Directory\shell\BJFolderMetaStudio'; Title = 'BJ 备注工坊'; Icon = 'imageres.dll,4'; Args = "-NoProfile -STA -ExecutionPolicy Bypass -File `"$ps1`" -Set `"%1`"" }
)

if ($Uninstall) {
    foreach ($k in $keys) {
        if (Test-Path $k.Key) { Remove-Item $k.Key -Recurse -Force }
    }
    Write-Host '右键菜单已卸载' -ForegroundColor Yellow
    return
}

foreach ($k in $keys) {
    if (-not (Test-Path $k.Key)) { New-Item -Path $k.Key -Force | Out-Null }
    Set-ItemProperty -Path $k.Key -Name '(default)' -Value $k.Title
    Set-ItemProperty -Path $k.Key -Name 'Icon' -Value $k.Icon
    $cmdKey = Join-Path $k.Key 'command'
    if (-not (Test-Path $cmdKey)) { New-Item -Path $cmdKey -Force | Out-Null }
    Set-ItemProperty -Path $cmdKey -Name '(default)' -Value ('powershell.exe ' + $k.Args)
}
Write-Host '右键菜单已安装：在任意文件夹上右键 → “BJ 备注…”（Win11 需点“显示更多选项”）' -ForegroundColor Green
