#requires -Version 5.1
<#
    BJCore.psm1  —  BJ 文件夹备注工坊核心模块
    设计要点：
      1) 面向资源管理器原生显示：写 desktop.ini 的 [.ShellClassInfo] InfoTip（悬停提示 + “备注”列）
      2) 与文件夹同生共死：标签/备注正文写入 NTFS 备用数据流 BJ.meta（移动、复制、改盘符都不丢）
      3) 可全局检索：中央索引 data\index.json（支持中文、标签、路径模糊搜）
      4) 可自愈：一键解封 MotW、补回 Hidden+System 属性、按索引回写丢失的备注
#>

$script:BJRoot     = Split-Path -Parent $PSScriptRoot
$script:BJDataDir  = Join-Path $script:BJRoot 'data'
$script:BJIndex    = Join-Path $script:BJDataDir 'index.json'
$script:BJSettings = Join-Path $script:BJDataDir 'settings.json'
$script:BJStream   = 'BJ.meta'
$script:BJSidecar  = '.bj-folder-meta.json'

function Initialize-BJ {
    if (-not (Test-Path -LiteralPath $script:BJDataDir)) {
        New-Item -ItemType Directory -Path $script:BJDataDir -Force | Out-Null
    }
    if (-not (Test-Path -LiteralPath $script:BJSettings)) {
        $s = [ordered]@{
            version      = 1
            markMode     = 'System'   # System / ReadOnly / None —— 让 desktop.ini 生效所需的文件夹标记
            useADS       = $true      # 优先用 NTFS 数据流存标签
            indexRoots   = @()        # 已登记的扫描根目录
        }
        ($s | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $script:BJSettings -Encoding UTF8
    }
    if (-not (Test-Path -LiteralPath $script:BJIndex)) {
        '{"version":1,"entries":[]}' | Set-Content -LiteralPath $script:BJIndex -Encoding UTF8
    }
}

function Get-BJSettings {
    Initialize-BJ
    $o = Get-Content -LiteralPath $script:BJSettings -Raw -Encoding UTF8 | ConvertFrom-Json
    return $o
}

function Save-BJSettings {
    param($Settings)
    Initialize-BJ
    ($Settings | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $script:BJSettings -Encoding UTF8
}

# ---------------------------------------------------------------- desktop.ini

function Get-BJTextFileLines {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -eq 0) { return @() }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $t = [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $t = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    else {
        $t = [System.Text.Encoding]::UTF8.GetString($bytes)
        if ($t.IndexOf([char]0) -ge 0) { $t = [System.Text.Encoding]::Unicode.GetString($bytes) }
    }
    return @($t -split "\r?\n")
}

function Get-BJIniValue {
    param([string[]]$Lines, [string]$Key)
    foreach ($l in $Lines) {
        if ($l -match ('^\s*' + [regex]::Escape($Key) + '\s*=\s*(.*)$')) { return $Matches[1].Trim() }
    }
    return $null
}

function Set-BJDesktopIni {
    <#  只改 InfoTip，不动 IconResource / LocalizedResourceName 等已有键  #>
    param(
        [Parameter(Mandatory)][string]$Folder,
        [string]$Note = '',
        [switch]$RemoveNote
    )
    $ini = Join-Path $Folder 'desktop.ini'
    $lines = New-Object 'System.Collections.Generic.List[string]'
    foreach ($l in (Get-BJTextFileLines -Path $ini)) { $lines.Add([string]$l) }
    while ($lines.Count -gt 0 -and [string]::IsNullOrWhiteSpace($lines[$lines.Count - 1])) {
        $lines.RemoveAt($lines.Count - 1)
    }

    $sectionIdx = -1
    $infoIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[\s*\.ShellClassInfo\s*\]\s*$') { $sectionIdx = $i }
        elseif ($lines[$i] -match '^\s*InfoTip\s*=') { $infoIdx = $i }
    }

    if ($RemoveNote) {
        if ($infoIdx -ge 0) { $lines.RemoveAt($infoIdx) }
    }    else {
        $newLine = 'InfoTip=' + $Note
        if ($infoIdx -ge 0) { $lines[$infoIdx] = $newLine }
        elseif ($sectionIdx -ge 0) { $lines.Insert($sectionIdx + 1, $newLine) }
        else {
            $lines.Insert(0, '[.ShellClassInfo]')
            $lines.Insert(1, $newLine)
        }
    }

    if ($lines.Count -eq 0) {
        if (Test-Path -LiteralPath $ini) { Remove-Item -LiteralPath $ini -Force -ErrorAction SilentlyContinue }
        return
    }

    $text = ($lines -join "`r`n") + "`r`n"
    $enc = New-Object System.Text.UnicodeEncoding($false, $true)
    # 带 System/Hidden 的文件不允许直接覆盖写，先摘掉属性再写回
    if (Test-Path -LiteralPath $ini) {
        $pre = Get-Item -LiteralPath $ini -Force
        $pre.Attributes = [System.IO.FileAttributes]::Archive
    }
    [System.IO.File]::WriteAllText($ini, $text, $enc)

    $f = Get-Item -LiteralPath $ini -Force
    $f.Attributes = $f.Attributes -bor [System.IO.FileAttributes]::Hidden -bor [System.IO.FileAttributes]::System
    try { Unblock-File -LiteralPath $ini -ErrorAction Stop } catch { }

    # desktop.ini 要被解析，文件夹本身需带 System 或 ReadOnly 标记
    $mode = (Get-BJSettings).markMode
    $d = Get-Item -LiteralPath $Folder -Force
    if ($mode -eq 'System' -and -not ($d.Attributes -band [System.IO.FileAttributes]::System)) {
        $d.Attributes = $d.Attributes -bor [System.IO.FileAttributes]::System
    }
    elseif ($mode -eq 'ReadOnly' -and -not ($d.Attributes -band [System.IO.FileAttributes]::ReadOnly)) {
        $d.Attributes = $d.Attributes -bor [System.IO.FileAttributes]::ReadOnly
    }
}

# ---------------------------------------------------------------- 元数据（ADS）

function Get-BJMetaPath {
    param([string]$Folder)
    return ($Folder.TrimEnd('\') + ':' + $script:BJStream)
}

function Get-BJMeta {
    <#  返回 note / tags / source / updated；没写过则回退读 desktop.ini 的 InfoTip  #>
    param([Parameter(Mandatory)][string]$Folder)
    $result = [pscustomobject]@{
        note    = ''
        tags    = @()
        source  = 'none'
        updated = $null
    }
    $adspath = Get-BJMetaPath -Folder $Folder
    try {
        $raw = Get-Content -LiteralPath $adspath -Raw -Encoding UTF8 -ErrorAction Stop
        if ($raw) {
            $o = $raw | ConvertFrom-Json
            $result.note = [string]$o.note
            if ($o.tags) { $result.tags = @($o.tags) }
            $result.source = 'ads'
            $result.updated = $o.updated
            return $result
        }
    }
    catch { }

    $side = Join-Path $Folder $script:BJSidecar
    if (Test-Path -LiteralPath $side) {
        try {
            $o = Get-Content -LiteralPath $side -Raw -Encoding UTF8 | ConvertFrom-Json
            $result.note = [string]$o.note
            if ($o.tags) { $result.tags = @($o.tags) }
            $result.source = 'sidecar'
            $result.updated = $o.updated
            return $result
        }
        catch { }
    }

    $ini = Join-Path $Folder 'desktop.ini'
    if (Test-Path -LiteralPath $ini) {
        $v = Get-BJIniValue -Lines (Get-BJTextFileLines -Path $ini) -Key 'InfoTip'
        if ($v) { $result.note = $v; $result.source = 'desktop.ini' }
    }
    return $result
}

function Set-BJMeta {
    param(
        [Parameter(Mandatory)][string]$Folder,
        [string]$Note = '',
        [string[]]$Tags = @()
    )
    $payload = [ordered]@{
        v       = 1
        note    = $Note
        tags    = @($Tags | Where-Object { $_ -ne '' })
        updated = (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz')
        tool    = 'BJFolderMeta'
    }
    $json = $payload | ConvertTo-Json -Depth 5 -Compress
    $settings = Get-BJSettings

    if ($settings.useADS) {
        try {
            Set-Content -LiteralPath (Get-BJMetaPath -Folder $Folder) -Value $json -Encoding UTF8 -NoNewline -ErrorAction Stop
            return 'ads'
        }
        catch { }
    }
    $side = Join-Path $Folder $script:BJSidecar
    Set-Content -LiteralPath $side -Value $json -Encoding UTF8 -NoNewline
    $f = Get-Item -LiteralPath $side -Force
    $f.Attributes = $f.Attributes -bor [System.IO.FileAttributes]::Hidden
    return 'sidecar'
}

# ---------------------------------------------------------------- 索引

function Get-BJIndexMap {
    Initialize-BJ
    $map = @{}
    try {
        $o = Get-Content -LiteralPath $script:BJIndex -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($e in @($o.entries)) {
            if ($e -and $e.path) { $map[[string]$e.path] = $e }
        }
    }
    catch { }
    return $map
}

function Save-BJIndexMap {
    param([hashtable]$Map)
    $entries = New-Object 'System.Collections.Generic.List[object]'
    foreach ($k in ($Map.Keys | Sort-Object)) {
        $v = $Map[$k]
        $entries.Add([pscustomobject]@{
                path    = $k
                name    = $v.name
                note    = $v.note
                tags    = @($v.tags)
                updated = $v.updated
                source  = $v.source
            }) | Out-Null
    }
    $obj = [ordered]@{ version = 1; entries = $entries.ToArray() }
    $tmp = $script:BJIndex + '.tmp'
    ($obj | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $tmp -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $script:BJIndex -Force
}

function Update-BJIndexEntry {
    param(
        [Parameter(Mandatory)][string]$Folder,
        [string]$Note,
        [string[]]$Tags,
        [string]$Source
    )
    $map = Get-BJIndexMap
    $key = $Folder.TrimEnd('\')
    $name = Split-Path -Path $key -Leaf
    $map[$key] = [pscustomobject]@{
        path    = $key
        name    = $name
        note    = [string]$Note
        tags    = @($Tags)
        updated = (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz')
        source  = $Source
    }
    Save-BJIndexMap -Map $map
}

function Remove-BJIndexEntry {
    param([Parameter(Mandatory)][string]$Folder)
    $map = Get-BJIndexMap
    $key = $Folder.TrimEnd('\')
    if ($map.ContainsKey($key)) {
        $map.Remove($key)
        Save-BJIndexMap -Map $map
        return $true
    }
    return $false
}

function Search-BJIndex {
    param([string]$Query = '', [switch]$OnlyMissing)
    $map = Get-BJIndexMap
    $list = New-Object 'System.Collections.Generic.List[object]'
    $q = if ($Query) { $Query.Trim() } else { '' }
    $tagQ = $null
    if ($q -match '^(#|tag:)(.+)$') { $tagQ = $Matches[2].Trim(); $q = '' }

    foreach ($k in ($map.Keys | Sort-Object)) {
        $e = $map[$k]
        $hit = $true
        if ($tagQ) {
            $hit = $false
            foreach ($t in @($e.tags)) { if ($t -and $t.ToLower().Contains($tagQ.ToLower())) { $hit = $true; break } }
        }
        elseif ($q) {
            $hay = (@($e.name, $e.note, $e.path) + @($e.tags)) -join ' '
            $hit = $hay.ToLower().Contains($q.ToLower())
        }
        if (-not $hit) { continue }
        $exists = Test-Path -LiteralPath $k
        if ($OnlyMissing -and $exists) { continue }
        $list.Add([pscustomobject]@{
                Path   = $k
                Name   = $e.name
                Tags   = (@($e.tags) -join ',')
                Note   = $e.note
                Status = $(if ($exists) { '正常' } else { '路径已不存在' })
                Source = $e.source
            }) | Out-Null
    }
    return $list.ToArray()
}

# ---------------------------------------------------------------- 主操作

function Set-BJFolderNote {
    param(
        [Parameter(Mandatory)][string]$Folder,
        [string]$Note = '',
        [string[]]$Tags = @(),
        [switch]$MergeTags
    )
    if (-not (Test-Path -LiteralPath $Folder)) { throw "文件夹不存在: $Folder" }
    $item = Get-Item -LiteralPath $Folder -Force
    if (-not $item.PSIsContainer) { throw "这不是文件夹: $Folder" }
    $Folder = $item.FullName

    $old = Get-BJMeta -Folder $Folder
    $finalTags = @($Tags | Where-Object { $_ -ne '' })
    if ($MergeTags -and $old.tags) {
        $finalTags = @(@($old.tags) + $finalTags | Select-Object -Unique)
    }

    $src = Set-BJMeta -Folder $Folder -Note $Note -Tags $finalTags
    Set-BJDesktopIni -Folder $Folder -Note $Note
    Update-BJIndexEntry -Folder $Folder -Note $Note -Tags $finalTags -Source $src
    return [pscustomobject]@{ Path = $Folder; Note = $Note; Tags = $finalTags; Storage = $src }
}

function Repair-BJFolder {
    param([Parameter(Mandatory)][string]$Folder)
    if (-not (Test-Path -LiteralPath $Folder)) { return $null }
    $meta = Get-BJMeta -Folder $Folder
    $ini = Join-Path $Folder 'desktop.ini'

    # 情况 A：只有 desktop.ini 里的备注（例如 piratf / 系统手改的），接管进本工具
    if ($meta.source -eq 'desktop.ini') {
        $src = Set-BJMeta -Folder $Folder -Note $meta.note -Tags @()
        Update-BJIndexEntry -Folder $Folder -Note $meta.note -Tags @() -Source $src
        Set-BJDesktopIni -Folder $Folder -Note $meta.note
        return 'imported'
    }
    if ($meta.source -eq 'none') { return 'skip' }

    # 情况 B：有记录，补齐 desktop.ini + 属性 + 解封
    Set-BJDesktopIni -Folder $Folder -Note $meta.note
    Update-BJIndexEntry -Folder $Folder -Note $meta.note -Tags @($meta.tags) -Source $meta.source
    return 'repaired'
}

function Repair-BJAll {
    $map = Get-BJIndexMap
    $stat = [ordered]@{ repaired = 0; imported = 0; missing = 0; skipped = 0 }
    foreach ($k in @($map.Keys)) {
        if (-not (Test-Path -LiteralPath $k)) { $stat.missing++; continue }
        $r = Repair-BJFolder -Folder $k
        switch ($r) {
            'repaired' { $stat.repaired++ }
            'imported' { $stat.imported++ }
            default { $stat.skipped++ }
        }
    }
    return [pscustomobject]$stat
}

function Import-BJTree {
    <#  扫描目录树：接管已有的 desktop.ini 备注，并把搬过家/改过名的文件夹重新挂回索引  #>
    param(
        [Parameter(Mandatory)][string]$Root,
        [int]$Depth = 3
    )
    if (-not (Test-Path -LiteralPath $Root)) { throw "目录不存在: $Root" }
    $rootItem = Get-Item -LiteralPath $Root -Force
    $imported = 0
    $seen = 0
    $map = Get-BJIndexMap
    $dirty = $false

    $stack = New-Object 'System.Collections.Generic.List[object]'
    $stack.Add([pscustomobject]@{ Path = $rootItem.FullName.TrimEnd('\'); Level = 0 })
    while ($stack.Count -gt 0) {
        $cur = $stack[$stack.Count - 1]
        $stack.RemoveAt($stack.Count - 1)
        $seen++
        $meta = Get-BJMeta -Folder $cur.Path
        if ($meta.note -or @($meta.tags).Count -gt 0) {
            if ($meta.source -eq 'desktop.ini') {
                # 只有 ini 里的老备注，转成本工具格式
                $src = Set-BJMeta -Folder $cur.Path -Note $meta.note -Tags @()
                Set-BJDesktopIni -Folder $cur.Path -Note $meta.note
                $meta = Get-BJMeta -Folder $cur.Path
            }
            if (-not $map.ContainsKey($cur.Path)) {
                $map[$cur.Path] = [pscustomobject]@{
                    path    = $cur.Path
                    name    = (Split-Path -Path $cur.Path -Leaf)
                    note    = [string]$meta.note
                    tags    = @($meta.tags)
                    updated = (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz')
                    source  = $meta.source
                }
                $imported++
                $dirty = $true
            }
        }
        if ($cur.Level -lt $Depth) {
            try {
                foreach ($d in [System.IO.Directory]::EnumerateDirectories($cur.Path)) {
                    $stack.Add([pscustomobject]@{ Path = $d; Level = $cur.Level + 1 })
                }
            }
            catch { }
        }
    }
    if ($dirty) { Save-BJIndexMap -Map $map }
    return [pscustomobject]@{ Scanned = $seen; Imported = $imported }
}

function Export-BJCSV {
    param([string]$OutFile)
    if (-not $OutFile) { $OutFile = Join-Path $script:BJDataDir ('备注导出_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '.csv') }
    Search-BJIndex | Select-Object Path, Name, Tags, Note, Status |
        Export-Csv -LiteralPath $OutFile -NoTypeInformation -Encoding UTF8
    return $OutFile
}

function Remove-BJNote {
    param([Parameter(Mandatory)][string]$Folder)
    if (Test-Path -LiteralPath $Folder) {
        Set-BJDesktopIni -Folder $Folder -RemoveNote
        # 目录上的数据流不能用 Remove-Item 删（会报“语法不正确”），清空即可
        $ads = Get-BJMetaPath -Folder $Folder
        try { Clear-Content -LiteralPath $ads -ErrorAction Stop } catch { }
        $side = Join-Path $Folder $script:BJSidecar
        if (Test-Path -LiteralPath $side) { Remove-Item -LiteralPath $side -Force -ErrorAction SilentlyContinue }
    }
    Remove-BJIndexEntry -Folder $Folder | Out-Null
}

Export-ModuleMember -Function Initialize-BJ, Get-BJSettings, Save-BJSettings,
Set-BJDesktopIni, Set-BJFolderNote, Remove-BJNote, Get-BJMeta, Repair-BJFolder,
Repair-BJAll, Import-BJTree, Search-BJIndex, Export-BJCSV, Get-BJIndexMap,
Remove-BJIndexEntry, Update-BJIndexEntry
