#requires -Version 5.1
<#
    BJ 文件夹备注工坊  v1.0
    原生备注（资源管理器悬停/备注列可见） + 多标签 + 全局检索 + 一键自愈
    双击 BJ.cmd 打开界面；命令行用法见 README.md
#>
[CmdletBinding()]
param(
    [string]$Set,                 # 命令行：目标文件夹
    [string]$Note,                # 命令行：备注文本
    [string]$Tags,                # 命令行：标签，逗号分隔
    [switch]$Merge,               # 命令行：标签追加而非覆盖
    [string]$Search,              # 命令行：搜索关键词（#标签）
    [string]$Scan,                # 命令行：接管某目录树里已有的备注
    [int]$Depth = 3,              # 命令行：扫描深度
    [switch]$Repair,              # 命令行：一键修复全部
    [switch]$ShowList,            # 命令行：列出全部
    [string]$Export,              # 命令行：导出 CSV 路径
    [switch]$Remove,              # 命令行：删除备注
    [switch]$Quick,               # 右键菜单：弹小框直接改备注
    [switch]$Gui                  # 强制打开界面
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$here = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
Import-Module (Join-Path $here 'lib\BJCore.psm1') -Force
Initialize-BJ

function Split-Tags([string]$s) {
    if (-not $s) { return @() }
    return @($s -split '[,，;；\s]+' | Where-Object { $_ -ne '' } | Select-Object -Unique)
}

# ============================================================ 右键快速备注
if ($Quick -and $Set) {
    Add-Type -AssemblyName Microsoft.VisualBasic
    if (-not (Test-Path -LiteralPath $Set)) { return }
    $m = Get-BJMeta -Folder $Set
    $v = [Microsoft.VisualBasic.Interaction]::InputBox(
        "给这个文件夹写中文备注（文件夹真名不会被改动）：`r`n$Set",
        'BJ 快速备注', [string]$m.note)
    if ($v) {
        Set-BJFolderNote -Folder $Set -Note $v -Tags @($m.tags) | Out-Null
    }
    return
}

# ============================================================ 命令行模式
$isCli = $PSBoundParameters.ContainsKey('Set') -or $PSBoundParameters.ContainsKey('Search') -or
         $PSBoundParameters.ContainsKey('Scan') -or $PSBoundParameters.ContainsKey('Repair') -or
         $PSBoundParameters.ContainsKey('ShowList') -or $PSBoundParameters.ContainsKey('Export') -or
         $PSBoundParameters.ContainsKey('Remove')

if ($isCli -and -not $Gui) {
    if ($PSBoundParameters.ContainsKey('Set')) {
        if ($Remove) {
            Remove-BJNote -Folder $Set
            Write-Host "已删除备注: $Set" -ForegroundColor Yellow
        }
        else {
            $r = Set-BJFolderNote -Folder $Set -Note $Note -Tags (Split-Tags $Tags) -MergeTags:$Merge
            Write-Host "已保存: $($r.Path)" -ForegroundColor Green
            Write-Host "  标签: $((@($r.Tags) -join ', '))"
            Write-Host "  备注: $($r.Note)"
            Write-Host "  存储: $($r.Storage)"
        }
    }
    if ($PSBoundParameters.ContainsKey('Scan')) {
        $r = Import-BJTree -Root $Scan -Depth $Depth
        Write-Host "扫描 $($r.Scanned) 个文件夹，接管备注 $($r.Imported) 条" -ForegroundColor Green
    }
    if ($Repair) {
        $r = Repair-BJAll
        Write-Host "修复完成：回写 $($r.repaired)，接管 $($r.imported)，路径失效 $($r.missing)，跳过 $($r.skipped)" -ForegroundColor Green
    }
    if ($PSBoundParameters.ContainsKey('Export')) {
        $f = Export-BJCSV -OutFile $Export
        Write-Host "已导出: $f" -ForegroundColor Green
    }
    if ($PSBoundParameters.ContainsKey('Search')) {
        $rows = Search-BJIndex -Query $Search
        if (@($rows).Count -eq 0) { Write-Host '没有匹配结果' -ForegroundColor DarkGray }
        else {
            $rows | Select-Object Name, Tags, Note, Status | Format-Table -AutoSize -Wrap
            Write-Host ("共 {0} 条" -f @($rows).Count) -ForegroundColor Cyan
        }
    }
    if ($ShowList) {
        $rows = Search-BJIndex
        if (@($rows).Count -eq 0) { Write-Host '索引为空' -ForegroundColor DarkGray }
        else {
            $rows | Select-Object Name, Tags, Note, Status | Format-Table -AutoSize -Wrap
            Write-Host ("共 {0} 条" -f @($rows).Count) -ForegroundColor Cyan
        }
    }
    return
}

# ============================================================ 图形界面
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = 'BJ 文件夹备注工坊  v1.0'
$form.ClientSize = New-Object System.Drawing.Size(1100, 680)
$form.StartPosition = 'CenterScreen'
$form.MinimumSize = New-Object System.Drawing.Size(940, 600)
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$form.AutoScaleMode = 'Dpi'

# ---------- 菜单
$menu = New-Object System.Windows.Forms.MenuStrip
$mFile = New-Object System.Windows.Forms.ToolStripMenuItem('文件(&F)')
$mOp = New-Object System.Windows.Forms.ToolStripMenuItem('操作(&O)')
$mHelp = New-Object System.Windows.Forms.ToolStripMenuItem('帮助(&H)')
$miAdd = New-Object System.Windows.Forms.ToolStripMenuItem('添加文件夹…')
$miScan = New-Object System.Windows.Forms.ToolStripMenuItem('接管目录树里已有的备注…')
$miExport = New-Object System.Windows.Forms.ToolStripMenuItem('导出 CSV…')
$miExit = New-Object System.Windows.Forms.ToolStripMenuItem('退出')
$miRepair = New-Object System.Windows.Forms.ToolStripMenuItem('一键修复全部（属性 / 解封 / 回写）')
$miClean = New-Object System.Windows.Forms.ToolStripMenuItem('清理失效条目')
$miAbout = New-Object System.Windows.Forms.ToolStripMenuItem('关于')
[void]$mFile.DropDownItems.AddRange(@($miAdd, $miScan, $miExport, (New-Object System.Windows.Forms.ToolStripSeparator), $miExit))
[void]$mOp.DropDownItems.AddRange(@($miRepair, $miClean))
[void]$mHelp.DropDownItems.Add($miAbout)
[void]$menu.Items.AddRange(@($mFile, $mOp, $mHelp))
$form.MainMenuStrip = $menu

# ---------- 工具条
$bar = New-Object System.Windows.Forms.ToolStrip
$bar.GripStyle = 'Hidden'
$txtSearch = New-Object System.Windows.Forms.ToolStripTextBox
$txtSearch.Width = 300
$txtSearch.ToolTipText = '搜备注、标签、文件夹名；用 #标签 只搜标签'
$btnSearch = New-Object System.Windows.Forms.ToolStripButton('搜索')
$btnAll = New-Object System.Windows.Forms.ToolStripButton('显示全部')
$lblTip = New-Object System.Windows.Forms.ToolStripLabel('可多选后批量打标签')
$lblTip.ForeColor = [System.Drawing.Color]::Gray
[void]$bar.Items.AddRange(@($txtSearch, $btnSearch, $btnAll, (New-Object System.Windows.Forms.ToolStripSeparator), $lblTip))

$form.Controls.Add($bar)
$form.Controls.Add($menu)

# ---------- 列表
$list = New-Object System.Windows.Forms.ListView
$list.Dock = 'Fill'
$list.View = 'Details'
$list.FullRowSelect = $true
$list.MultiSelect = $true
$list.HideSelection = $false
$list.BorderStyle = 'FixedSingle'
[void]$list.Columns.Add('名称', 200)
[void]$list.Columns.Add('标签', 140)
[void]$list.Columns.Add('备注', 320)
[void]$list.Columns.Add('状态', 76)

$ctx = New-Object System.Windows.Forms.ContextMenuStrip
$ciOpen = New-Object System.Windows.Forms.ToolStripMenuItem('在资源管理器中打开')
$ciCopy = New-Object System.Windows.Forms.ToolStripMenuItem('复制路径')
$ciProp = New-Object System.Windows.Forms.ToolStripMenuItem('在资源管理器中定位')
$ciDrop = New-Object System.Windows.Forms.ToolStripMenuItem('移出索引')
$ciDel = New-Object System.Windows.Forms.ToolStripMenuItem('删除备注')
[void]$ctx.Items.AddRange(@($ciOpen, $ciCopy, $ciProp, (New-Object System.Windows.Forms.ToolStripSeparator), $ciDrop, $ciDel))
$list.ContextMenuStrip = $ctx

# ---------- 右侧编辑区（全部按 Dock 自适应）
$side = New-Object System.Windows.Forms.Panel
$side.Dock = 'Fill'
$side.Padding = New-Object System.Windows.Forms.Padding(10, 8, 10, 8)

$lblTags = New-Object System.Windows.Forms.Label
$lblTags.Text = '标签（逗号分隔，如：设计,常用）'
$lblTags.Dock = 'Top'
$lblTags.Height = 22

$txtTags = New-Object System.Windows.Forms.TextBox
$txtTags.Dock = 'Top'

$lblNote = New-Object System.Windows.Forms.Label
$lblNote.Text = '备注（中文；文件夹真名保持英文不变）'
$lblNote.Dock = 'Top'
$lblNote.Height = 24
$lblNote.Padding = New-Object System.Windows.Forms.Padding(0, 6, 0, 0)

$txtNote = New-Object System.Windows.Forms.TextBox
$txtNote.Multiline = $true
$txtNote.ScrollBars = 'Vertical'
$txtNote.Dock = 'Fill'

$btnBar = New-Object System.Windows.Forms.Panel
$btnBar.Dock = 'Bottom'
$btnBar.Height = 46

$btnSave = New-Object System.Windows.Forms.Button
$btnSave.Text = '保存'
$btnSave.Location = New-Object System.Drawing.Point(0, 8)
$btnSave.Size = New-Object System.Drawing.Size(96, 32)

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = '打开'
$btnOpen.Location = New-Object System.Drawing.Point(104, 8)
$btnOpen.Size = New-Object System.Drawing.Size(82, 32)

$btnDrop = New-Object System.Windows.Forms.Button
$btnDrop.Text = '移出索引'
$btnDrop.Location = New-Object System.Drawing.Point(194, 8)
$btnDrop.Size = New-Object System.Drawing.Size(90, 32)
[void]$btnBar.Controls.AddRange(@($btnSave, $btnOpen, $btnDrop))

$lblSel = New-Object System.Windows.Forms.Label
$lblSel.Text = '当前未选中'
$lblSel.Dock = 'Bottom'
$lblSel.Height = 40
$lblSel.ForeColor = [System.Drawing.Color]::DimGray

# 注意：Dock 顺序 = 后加的先占位，因此先加 Fill，再加 Top/Bottom
[void]$side.Controls.Add($txtNote)
[void]$side.Controls.Add($lblNote)
[void]$side.Controls.Add($txtTags)
[void]$side.Controls.Add($lblTags)
[void]$side.Controls.Add($btnBar)
[void]$side.Controls.Add($lblSel)

# ---------- 分栏
$split = New-Object System.Windows.Forms.SplitContainer
$split.Dock = 'Fill'
$split.Size = New-Object System.Drawing.Size(1080, 600)
$split.Panel1.Padding = New-Object System.Windows.Forms.Padding(8, 4, 4, 8)
$split.Panel2.Padding = New-Object System.Windows.Forms.Padding(4, 4, 8, 8)
$split.SplitterWidth = 6
[void]$split.Panel1.Controls.Add($list)
[void]$split.Panel2.Controls.Add($side)

$form.Controls.Add($split)
$split.BringToFront()

$status = New-Object System.Windows.Forms.StatusStrip
$statusLabel = New-Object System.Windows.Forms.ToolStripStatusLabel
$statusLabel.Text = '就绪'
[void]$status.Items.Add($statusLabel)
$form.Controls.Add($status)

# ---------- 逻辑
$script:CurrentFilter = ''

function Update-Status([string]$msg) {
    $n = (Get-BJIndexMap).Count
    $statusLabel.Text = "$msg    |    索引条目: $n"
}

function Resize-Columns {
    $w = $list.ClientSize.Width - 4
    if ($w -le 200) { return }
    $list.Columns[0].Width = [int]($w * 0.26)
    $list.Columns[1].Width = [int]($w * 0.19)
    $list.Columns[2].Width = [int]($w * 0.47)
    $list.Columns[3].Width = [int]($w * 0.08)
}

function Refresh-List {
    $list.BeginUpdate()
    $list.Items.Clear()
    $rows = Search-BJIndex -Query $script:CurrentFilter
    foreach ($r in $rows) {
        $item = New-Object System.Windows.Forms.ListViewItem($r.Name)
        [void]$item.SubItems.Add($r.Tags)
        [void]$item.SubItems.Add(($r.Note -replace "`r?`n", ' '))
        [void]$item.SubItems.Add($r.Status)
        $item.Tag = $r.Path
        if ($r.Status -ne '正常') { $item.ForeColor = [System.Drawing.Color]::Gray }
        [void]$list.Items.Add($item)
    }
    $list.EndUpdate()
    Resize-Columns
    Update-Status ("显示 {0} 条" -f $list.Items.Count)
}

function Get-SelectedPaths {
    $paths = @()
    foreach ($it in $list.SelectedItems) { $paths += [string]$it.Tag }
    return $paths
}

function Load-Editor {
    $sel = @($list.SelectedItems)
    if ($sel.Count -eq 0) {
        $lblSel.Text = '当前未选中'
        $txtTags.Text = ''
        $txtNote.Text = ''
        return
    }
    if ($sel.Count -eq 1) {
        $p = [string]$sel[0].Tag
        $m = Get-BJMeta -Folder $p
        $txtTags.Text = (@($m.tags) -join ', ')
        $txtNote.Text = [string]$m.note
        $lblSel.Text = "已选中 1 项：$p"
    }
    else {
        $lblSel.Text = "已选中 $($sel.Count) 项（保存会统一写入标签和备注）"
    }
}

# ---------- 事件
$list.add_SelectedIndexChanged({ Load-Editor })
$list.add_Resize({ Resize-Columns })
$list.add_MouseDoubleClick({
        $p = Get-SelectedPaths
        if ($p.Count -ge 1) { Start-Process explorer.exe $p[0] }
    })

$btnSearch.add_Click({
        $script:CurrentFilter = $txtSearch.Text
        Refresh-List
    })
$btnAll.add_Click({
        $script:CurrentFilter = ''
        $txtSearch.Text = ''
        Refresh-List
    })
$txtSearch.add_KeyDown({
        param($s, $e)
        if ($e.KeyCode -eq 'Return') {
            $script:CurrentFilter = $txtSearch.Text
            Refresh-List
        }
    })

$btnSave.add_Click({
        $paths = Get-SelectedPaths
        if ($paths.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show('请先在左侧选中文件夹', '提示'); return }
        $tagArr = Split-Tags $txtTags.Text
        $noteText = $txtNote.Text.Trim()
        $ok = 0
        $errs = @()
        foreach ($p in $paths) {
            try {
                Set-BJFolderNote -Folder $p -Note $noteText -Tags $tagArr | Out-Null
                $ok++
            }
            catch { $errs += "$p -> $($_.Exception.Message)" }
        }
        Refresh-List
        Update-Status ("已保存 $ok 项")
        if ($errs.Count -gt 0) { [void][System.Windows.Forms.MessageBox]::Show(($errs -join "`r`n"), '部分失败') }
    })

$form.KeyPreview = $true
$form.add_KeyDown({
        param($s, $e)
        if ($e.Control -and $e.KeyCode -eq 'S') { $btnSave.PerformClick() }
    })

$btnOpen.add_Click({
        $p = Get-SelectedPaths
        if ($p.Count -ge 1) { Start-Process explorer.exe $p[0] }
    })

$btnDrop.add_Click({
        $p = Get-SelectedPaths
        if ($p.Count -eq 0) { return }
        if ([System.Windows.Forms.MessageBox]::Show("从索引移出 $($p.Count) 项？`r`n（不删除任何文件，备注仍留在文件夹内）", '确认', 'YesNo') -eq 'Yes') {
            foreach ($x in $p) { Remove-BJIndexEntry -Folder $x | Out-Null }
            Refresh-List
        }
    })

$ciOpen.add_Click({ $p = Get-SelectedPaths; if ($p.Count -ge 1) { Start-Process explorer.exe $p[0] } })
$ciCopy.add_Click({
        $p = Get-SelectedPaths
        if ($p.Count -ge 1) { [System.Windows.Forms.Clipboard]::SetText(($p -join "`r`n")) }
    })
$ciProp.add_Click({
        $p = Get-SelectedPaths
        if ($p.Count -ge 1) { Start-Process explorer.exe "/select,`"$($p[0])`"" }
    })
$ciDrop.add_Click({ $btnDrop.PerformClick() })
$ciDel.add_Click({
        $p = Get-SelectedPaths
        if ($p.Count -eq 0) { return }
        if ([System.Windows.Forms.MessageBox]::Show("删除 $($p.Count) 项的备注和标签？", '确认', 'YesNo') -eq 'Yes') {
            foreach ($x in $p) { Remove-BJNote -Folder $x }
            Refresh-List
        }
    })

$miAdd.add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = '选择要加中文备注的文件夹（英文原名不会被改动）'
        if ($dlg.ShowDialog() -eq 'OK') {
            try {
                Set-BJFolderNote -Folder $dlg.SelectedPath -Note '' -Tags @() | Out-Null
                $script:CurrentFilter = ''
                $txtSearch.Text = ''
                Refresh-List
                $target = (Get-Item -LiteralPath $dlg.SelectedPath -Force).FullName.TrimEnd('\')
                $list.SelectedItems.Clear()
                foreach ($it in $list.Items) {
                    if ([string]$it.Tag -eq $target) { $it.Selected = $true; $it.EnsureVisible(); break }
                }
                $list.Select()
                Load-Editor
                Update-Status "已加入索引：$target"
            }
            catch { [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, '添加失败') }
        }
    })

$miScan.add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = '选择要扫描的目录（会把里面已有的 desktop.ini 备注接管进来）'
        if ($dlg.ShowDialog() -eq 'OK') {
            $d = [Microsoft.VisualBasic.Interaction]::InputBox('扫描深度（1 = 只看直接子文件夹）', '接管已有备注', '3')
            $depthVal = 3
            [void][int]::TryParse($d, [ref]$depthVal)
            $r = Import-BJTree -Root $dlg.SelectedPath -Depth $depthVal
            Refresh-List
            [void][System.Windows.Forms.MessageBox]::Show("扫描 $($r.Scanned) 个文件夹，接管 $($r.Imported) 条备注", '完成')
        }
    })

$miRepair.add_Click({
        $r = Repair-BJAll
        Refresh-List
        [void][System.Windows.Forms.MessageBox]::Show("回写 $($r.repaired) 项`r`n接管 $($r.imported) 项`r`n路径失效 $($r.missing) 项`r`n跳过 $($r.skipped) 项", '修复完成')
    })

$miClean.add_Click({
        $rows = Search-BJIndex -OnlyMissing
        if (@($rows).Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show('没有失效条目', '提示'); return }
        if ([System.Windows.Forms.MessageBox]::Show("清理 $(@($rows).Count) 条失效索引？", '确认', 'YesNo') -eq 'Yes') {
            foreach ($r in $rows) { Remove-BJIndexEntry -Folder $r.Path | Out-Null }
            Refresh-List
        }
    })

$miExport.add_Click({
        $dlg = New-Object System.Windows.Forms.SaveFileDialog
        $dlg.Filter = 'CSV 文件|*.csv'
        $dlg.FileName = '文件夹备注_' + (Get-Date -Format 'yyyyMMdd_HHmm') + '.csv'
        if ($dlg.ShowDialog() -eq 'OK') {
            $f = Export-BJCSV -OutFile $dlg.FileName
            Update-Status "已导出 $f"
        }
    })

$miAbout.add_Click({
        $msg = @"
BJ 文件夹备注工坊 v1.0

三个老问题的解法：
1) 原方案只有一个文本字段、没有标签和搜索
   → 这里备注 + 多标签 + 全局搜索（#标签）
2) 移动 / 压缩 / 网盘同步后备注失效
   → 备注同时写进 NTFS 数据流 BJ.meta，随文件夹走；
     一键修复可补回 Hidden+System 属性、解封 MotW 拦截
3) 不能批量
   → 多选批量打标签、整树扫描接管旧备注、CSV 导出

原生显示：desktop.ini 的 InfoTip
→ 资源管理器悬停提示 + “备注”列
文件夹真名不动，软件读到的仍是纯英文路径。
"@
        [void][System.Windows.Forms.MessageBox]::Show($msg, '关于')
    })

$miExit.add_Click({ $form.Close() })

$form.add_Shown({
        try {
            $split.Panel1MinSize = 320
            $split.Panel2MinSize = 330
            $split.SplitterDistance = [int]($split.Width * 0.62)
        }
        catch { }
        Resize-Columns
        Refresh-List
        if ($Set -and (Test-Path -LiteralPath $Set)) {
            $script:CurrentFilter = ''
            $txtSearch.Text = ''
            Refresh-List
            $target = (Get-Item -LiteralPath $Set -Force).FullName.TrimEnd('\')
            $list.SelectedItems.Clear()
            foreach ($it in $list.Items) {
                if ([string]$it.Tag -eq $target) { $it.Selected = $true; $it.EnsureVisible(); break }
            }
            $list.Select()
            Load-Editor
        }
    })

[void]$form.ShowDialog()
