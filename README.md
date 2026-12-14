# BJ 文件夹备注工坊 v1.1

[English](README.en.md) | 中文

[![CI](https://github.com/ZJS19981219/bj-folder-meta/actions/workflows/ci.yml/badge.svg)](https://github.com/ZJS19981219/bj-folder-meta/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE.svg)](#环境要求)

给 **英文文件夹** 挂 **中文备注 + 标签**，文件夹真名一个字都不改。
原生显示（资源管理器里可见），可批量、可搜索、布尔检索、拼音首字母、搬家不丢、坏了能自愈。

建议放在任意**纯英文路径**下（示例用 `D:\Tools\BJFolderMeta`），避免路径本身带中文。

> 界面预览：把 `tests\界面_v2.png` 拖到仓库的 `docs/preview.png`，然后删掉下面两行的注释符号即可。
> `<!-- ![界面](docs/preview.png) -->`

---

## 一、它到底解决什么

| 老方案的问题 | 这里的做法 |
|---|---|
| 只有一个文本字段，没有标签、不能搜 | 备注 + 多标签 + 全局搜索（支持 `#标签`、中文片段、英文名） |
| 移动 / 压缩 / 网盘同步后备注失效 | 备注同时写进 NTFS 数据流 `BJ.meta`，跟着文件夹本体走；一键修复能补回 `Hidden+System` 属性、解封 MotW 拦截 |
| 不能批量 | 列表多选批量打标签；整树扫描接管旧备注；CSV 导出 |
| 想直接看到 | 写 `desktop.ini` 的 `InfoTip` → 资源管理器 **悬停提示** 和 **“备注”列** 都能看到 |

**关键点：不改名。** `LocalizedResourceName`（把显示名变成中文那个）本工具**故意不用**，因为它会在 2026 年 6 月 Windows 安全更新（KB5103160）后对带 MOTW 的文件被忽略，而且部分软件会读到中文别名。我们只写 `InfoTip`，真实路径始终是纯英文。

---

## 二、怎么用

> 首次使用先跑一次 `.\tools\make-pinyin-table.ps1`，生成拼音首字母表（约 21 KB，之后完全离线；从 Releases 下的 zip 里已经打包好）。

### 1. 图形界面（推荐）
双击 **`BJ.cmd`**。

- 左上角搜框：中文片段、英文名、`#标签`、布尔表达式、拼音首字母都行（语法见下）
- 左侧列表：多选后右侧改标签/备注 → 点 **保存**（Ctrl+S）；标签框带**自动补全**
- 菜单「文件」：添加文件夹 / 接管目录树里已有的备注 / 导出 CSV
- 菜单「操作」：一键修复全部 / 清理失效条目 / **校验索引** / **标签管理器**
- 标签管理器：全局重命名、合并（填已有名字即合并）、删除标签、给标签配色
- 双击某行：在资源管理器打开；右键：复制路径、定位、移出索引、删除备注
- 从资源管理器切回窗口会自动刷新列表（文件夹可能刚被改名/移动）

### 2. 命令行
```powershell
$bj = 'D:\Tools\BJFolderMeta\BJFolderMeta.ps1'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Set 'D:\Apps\Photoshop' -Note '修图主力' -Tags '设计,常用'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Search '修图'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Search '#设计'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Scan 'D:\Apps' -Depth 2    # 接管已有备注 + 重连搬家的文件夹
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Repair                    # 全部自愈
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -ShowList
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Export 'D:\notes.csv'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Set 'D:\Apps\X' -Remove   # 删除备注
```

### 3. 检索语法

| 写法 | 含义 |
|---|---|
| `#设计` | 标签包含「设计」 |
| `#设计 #常用` | 同时具备（空格＝AND） |
| `#设计 OR #三维` | 任一命中 |
| `#设计 -三维`、`NOT 三维` | 排除 |
| `Photo*` | 通配符 |
| `"修图 主力"` | 整段短语 |
| `is:missing` | 路径已失效 |
| `is:untagged` / `has:note` / `has:tag` | 没标签 / 有备注 / 有标签 |
| `xt` | 纯字母时自动匹配中文拼音首字母（修图主力 → `xtzl`） |

### 4. 右键菜单（可选）
双击 **`安装右键菜单.cmd`**（只写 HKCU，无需管理员）。
之后在任意文件夹右键：
- **BJ 备注…** → 弹小框，直接改中文备注
- **BJ 备注工坊** → 打开主界面并定位到该文件夹

Win11 需先点「显示更多选项」。卸载用 `卸载右键菜单.cmd`。

---

## 三、数据存在哪（重要）

一个文件夹被打过备注后，会产生两份数据：

| 位置 | 内容 | 作用 |
|---|---|---|
| 文件夹内 `desktop.ini` | `[.ShellClassInfo]` 的 `InfoTip=中文备注` | 让资源管理器显示（悬停 + 备注列） |
| 文件夹的 NTFS 数据流 `BJ.meta` | JSON：备注、全部标签、时间戳 | 权威数据，随文件夹移动/复制 |
| `data\index.json` | 所有条目的索引 | 全局搜索、批量操作 |

- 数据流**不是文件**，资源管理器里看不到、不占目录位置；用 `Get-Item 'xxx' -Stream *` 可查。
- 复制到 **NTFS 盘**：数据流跟着走。复制到 **exFAT / FAT32 U 盘**：数据流会丢（这是文件系统限制，不是工具问题）；这种场景可在 `data\settings.json` 里把 `useADS` 改成 `false`，改用隐藏旁挂文件 `.bj-folder-meta.json`。
- 文件夹被标记了 `System` 属性——这是 Windows 解析 `desktop.ini` 的硬性要求（`System` 或 `ReadOnly` 二者之一）。**不会隐藏文件夹，也不影响读写**。想换成 `ReadOnly`，把 `settings.json` 的 `markMode` 改成 `ReadOnly`。

---

## 四、和 piratf / FileMeta 什么关系

- **piratf/windows-folder-remark（170★）**：同类里最正的一个 CLI 工具，只会写 `InfoTip`，没有标签、没有索引、没有自愈。本工具**能接管它写过的备注**（菜单「接管目录树里已有的备注」），可以两个换着用。
- **Dijji/FileMeta（885★）**：它是 Shell 属性处理器 DLL，用 NTFS 数据流给**文件**加标签/评分，让资源管理器列可编辑、能被 Windows 搜索索引。
  **没有直接复用它的 DLL**，原因有三：① 它处理的是文件，不是文件夹；② 需要 COM 注册 + 按扩展名逐个开启，还得签名，否则新版 Windows 会拒；③ 2021 年后停更。
  **复用的是思路**：都用 NTFS 数据流保证“元数据跟着文件走”，只是本工具把标签和检索能力放在自己的索引里，不依赖即将失效的未签名壳扩展。两者可以共存：文件级标签交给 FileMeta，文件夹级备注交给本工具。

---

## 五、自检

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File '.\tests\selftest.ps1'
```
覆盖：写入 / UTF-16 编码 / 属性标记 / 数据流读写 / 中文与标签搜索 / 属性损坏后自愈 / 接管旧备注 / CSV / 删除 / 布尔检索 / 通配 / 拼音首字母 / 健康校验 / 标签重命名与配色。当前 **37 项全通过**（PS 5.1 与 PS 7 各跑一遍，CI 同样跑）。
自检通过 `BJ_DATA_DIR` 把索引指向 `tests\_data`，**不会碰你真实的索引**。

---

## 六、常见问题

**备注写了但资源管理器没显示？**
按 F5 刷新；或菜单「操作 → 一键修复全部」（会补 `Hidden+System` 并解封 MotW）。

**文件夹属性里多出“系统”标记，会不会有影响？**
不会。`System` 是为了让 `desktop.ini` 生效，Windows 自带的“自定义文件夹”也会这么干。

**网盘同步后备注没了？**
同步工具覆盖了 `desktop.ini`。跑一次「一键修复全部」即可从 `BJ.meta` 回写。

**索引里出现“路径已不存在”？**
文件夹被移走/改名了。对该目录跑一次 `-Scan`（或菜单「接管目录树里已有的备注」）重新挂回来，旧条目用「清理失效条目」删掉。

**别人电脑上能看吗？**
能看到资源管理器里的备注（`desktop.ini` 随文件夹走），但要有本工具才能编辑标签和搜索。

---

## 七、卸载

1. 双击 `卸载右键菜单.cmd`
2. 删掉本工具整个目录
3. 想连文件夹上的备注一起清：菜单里「删除备注」，或删掉目标文件夹里的 `desktop.ini` 和 `BJ.meta` 数据流

---

## 八、目录结构

```
BJFolderMeta\
├─ BJ.cmd                    双击启动界面
├─ BJFolderMeta.ps1          主程序（界面 + 命令行）
├─ lib\BJCore.psm1           核心：备注/标签/索引/检索/自愈/锁
├─ lib\pinyin-initials.txt   拼音首字母表（本地生成，不入库）
├─ tools\make-pinyin-table.ps1  生成上面那张表（一次性）
├─ data\index.json           索引（运行时生成，不入库）
├─ data\settings.json        设置 + 标签配色（运行时生成）
├─ .github\workflows\        CI（双 shell 自检）与 Release（打 tag 出 zip）
├─ 安装右键菜单.cmd / 卸载右键菜单.cmd / 设置右键菜单.ps1
└─ tests\selftest.ps1        自检脚本（37 项）
```

---

## 九、开源协议

MIT，见 `LICENSE`。欢迎提 Issue / PR。
