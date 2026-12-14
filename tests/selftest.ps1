#requires -Version 5.1
<# 自检脚本：验证备注写入、UTF-16 编码、属性标记、ADS 存取、索引检索、自愈修复、旧备注接管 #>
$ErrorActionPreference = 'Stop'
$here = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$root = Split-Path -Parent $here
# 数据目录隔离：自检用自己的索引，绕不碰 user 的真实 data\index.json
$env:BJ_DATA_DIR = Join-Path $here '_data'
if (Test-Path $env:BJ_DATA_DIR) { Remove-Item $env:BJ_DATA_DIR -Recurse -Force }
Import-Module (Join-Path $root 'lib\BJCore.psm1') -Force
Initialize-BJ

$fails = New-Object 'System.Collections.Generic.List[string]'
function Check([string]$name, [bool]$ok, [string]$detail = '') {
    if ($ok) { Write-Host ("  [PASS] {0} {1}" -f $name, $detail) -ForegroundColor Green }
    else { Write-Host ("  [FAIL] {0} {1}" -f $name, $detail) -ForegroundColor Red; $fails.Add($name) }
}

$work = Join-Path $root 'tests\_work'
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory -Path $work -Force | Out-Null

$folder = Join-Path $work 'Photoshop_2024_Portable'
New-Item -ItemType Directory -Path $folder -Force | Out-Null
$note = '修图主力，绿色版免安装；路径必须是英文，否则滤镜插件报错'
$tags = @('设计', '绿色版', '常用')

Write-Host "`n== 1. 写入备注与标签 =="
$r = Set-BJFolderNote -Folder $folder -Note $note -Tags $tags
Check '返回存储方式' ($r.Storage -eq 'ads') "-> $($r.Storage)"

$ini = Join-Path $folder 'desktop.ini'
Check 'desktop.ini 已生成' (Test-Path -LiteralPath $ini)

$bytes = [System.IO.File]::ReadAllBytes($ini)
$isUtf16 = ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE)
Check 'desktop.ini 为 UTF-16LE + BOM' $isUtf16

$text = [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
Check '包含 [.ShellClassInfo]' ($text -match '\[\.ShellClassInfo\]')
Check '包含 InfoTip 且中文正确' ($text -match ('InfoTip=' + [regex]::Escape($note)))

$iniItem = Get-Item -LiteralPath $ini -Force
Check 'desktop.ini 带 Hidden+System' (($iniItem.Attributes -band [System.IO.FileAttributes]::Hidden) -and ($iniItem.Attributes -band [System.IO.FileAttributes]::System))
$dirItem = Get-Item -LiteralPath $folder -Force
Check '文件夹带生效标记' (($dirItem.Attributes -band [System.IO.FileAttributes]::System) -or ($dirItem.Attributes -band [System.IO.FileAttributes]::ReadOnly))
Check '文件夹真名仍是英文' ((Split-Path $folder -Leaf) -eq 'Photoshop_2024_Portable')

Write-Host "`n== 2. NTFS 数据流（跟着文件夹走的那份） =="
$meta = Get-BJMeta -Folder $folder
Check 'ADS 可读' ($meta.source -eq 'ads') "-> $($meta.source)"
Check 'ADS 备注一致' ($meta.note -eq $note)
Check 'ADS 标签一致' ((@($meta.tags) -join ',') -eq ($tags -join ','))

Write-Host "`n== 3. 索引与检索 =="
$byNote = @(Search-BJIndex -Query '插件报错' | Where-Object { $_.Path -like '*_work*' })
Check '按中文备注片段搜索' ($byNote.Count -ge 1)
$byTag = @(Search-BJIndex -Query '#绿色版' | Where-Object { $_.Path -like '*_work*' })
Check '按 #标签 搜索' ($byTag.Count -ge 1)
$byName = @(Search-BJIndex -Query 'photoshop' | Where-Object { $_.Path -like '*_work*' })
Check '按英文名搜索（不区分大小写）' ($byName.Count -ge 1)

Write-Host "`n== 4. 模拟损坏后自愈 =="
$iniItem2 = Get-Item -LiteralPath $ini -Force
$iniItem2.Attributes = [System.IO.FileAttributes]::Archive
Check '已人为打掉 Hidden+System' (-not ((Get-Item -LiteralPath $ini -Force).Attributes -band [System.IO.FileAttributes]::System))
$rep = Repair-BJAll
Check '修复动作执行' ($rep.repaired -ge 1) "-> repaired=$($rep.repaired)"
$iniItem3 = Get-Item -LiteralPath $ini -Force
Check 'Hidden+System 已补回' (($iniItem3.Attributes -band [System.IO.FileAttributes]::Hidden) -and ($iniItem3.Attributes -band [System.IO.FileAttributes]::System))

Write-Host "`n== 5. 接管别的工具写的老备注 =="
$legacy = Join-Path $work 'Blender_4_2'
New-Item -ItemType Directory -Path $legacy -Force | Out-Null
$legacyIni = Join-Path $legacy 'desktop.ini'
$enc = New-Object System.Text.UnicodeEncoding($false, $true)
[System.IO.File]::WriteAllText($legacyIni, "[.ShellClassInfo]`r`nInfoTip=三维建模备用`r`n", $enc)
$scan = Import-BJTree -Root $work -Depth 2
Check '扫描到并接管 1 条' ($scan.Imported -ge 1) "-> imported=$($scan.Imported)"
$lm = Get-BJMeta -Folder $legacy
Check '老备注已转成 ADS' ($lm.source -eq 'ads' -and $lm.note -eq '三维建模备用')

Write-Host "`n== 6. CSV 导出 =="
$csv = Export-BJCSV -OutFile (Join-Path $work 'export.csv')
Check 'CSV 文件存在' (Test-Path -LiteralPath $csv)
$csvText = Get-Content -LiteralPath $csv -Raw -Encoding UTF8
Check 'CSV 内含中文备注' ($csvText -match '插件报错')

Write-Host "`n== 7. 删除备注 =="
Remove-BJNote -Folder $legacy
Check 'ADS 已清除' ((Get-BJMeta -Folder $legacy).source -eq 'none')
Check '索引已移除' (@(Search-BJIndex -Query 'Blender').Count -eq 0)

Write-Host "`n== 8. 布尔检索 / 通配 / 拼音首字母 =="
$both = @(Search-BJIndex -Query '#设计 #绿色版' | Where-Object { $_.Path -like '*_work*' })
Check 'AND（空格即且）' ($both.Count -ge 1)
$ex = @(Search-BJIndex -Query '#绿色版 -设计' | Where-Object { $_.Path -like '*_work*' })
Check 'NOT / - 排除' ($ex.Count -eq 0)
$orA = Join-Path $work 'Gamma_Alpha'
$orB = Join-Path $work 'Delta_Beta'
New-Item -ItemType Directory -Path $orA, $orB -Force | Out-Null
Set-BJFolderNote -Folder $orA -Note '布尔测试一' -Tags @('布尔A') | Out-Null
Set-BJFolderNote -Folder $orB -Note '布尔测试二' -Tags @('布尔B') | Out-Null
$or = @(Search-BJIndex -Query '#布尔A OR #布尔B' | Where-Object { $_.Path -like '*_work*' })
Check 'OR 命中多条' ($or.Count -ge 2)
$wild = @(Search-BJIndex -Query 'Photo*Portable' | Where-Object { $_.Path -like '*_work*' })
Check '通配符 *' ($wild.Count -ge 1)
$py = @(Search-BJIndex -Query 'xtzl' | Where-Object { $_.Path -like '*_work*' })
Check '拼音首字母 xtzl 命中“修图主力”' ($py.Count -ge 1)
Check '拼音表可加载' ((Get-BJPinyinInitials -Text '修图主力') -eq 'xtzl')
$miss = @(Search-BJIndex -Query 'is:missing' | Where-Object { $_.Path -like '*_work*' })
Check 'is:missing 不误报' ($miss.Count -eq 0)

Write-Host "`n== 9. 索引健康校验 =="
$health = Test-BJIndexHealth
Check '健康校验可运行' ($health.Total -ge 1)
Check '临时目录条目全部正常' (@($health.Items | Where-Object { $_.Path -like '*_work*' }).Count -eq 0)

Write-Host "`n== 10. 标签管理 =="
$stat1 = @(Get-BJTagStats | Where-Object { $_.Tag -eq '绿色版' })
Check '标签统计含“绿色版”' ($stat1.Count -ge 1)
$nRename = Rename-BJTag -Old '绿色版' -New '便携版'
Check '重命名标签影响 >=1 个文件夹' ($nRename -ge 1)
Check '重命名后元数据已更新' (@((Get-BJMeta -Folder $folder).tags) -contains '便携版')
$nDel = Remove-BJTag -Tag '便携版'
Check '删除标签生效' (-not (@((Get-BJMeta -Folder $folder).tags) -contains '便携版'))
Set-BJTagColor -Tag '设计' -Color '#E06C75'
Check '标签颜色已保存' ((Get-BJTagColors)['设计'] -eq '#E06C75')

Write-Host ''
if ($fails.Count -eq 0) {
    Write-Host "全部通过 ✔  测试目录：$work" -ForegroundColor Green
}
else {
    Write-Host ("失败 {0} 项：{1}" -f $fails.Count, ($fails -join ' / ')) -ForegroundColor Red
    exit 1
}
