# 更新日志

## v1.1 — 2026-12-14

### 新增
- **索引文件锁**：`data\index.lock` 独占锁，多开窗口/多进程同时写不再互相覆盖。
- **索引健康校验**：`操作 → 校验索引`、命令行 `-Validate`，分别统计路径失效、`desktop.ini` 丢失、属性被清、元数据流丢失，并可一键修复。
- **布尔检索**：`空格`(AND)、`OR`、`NOT` / `-` 排除、`*` 通配、`is:missing` / `is:untagged` / `has:note` / `has:tag`。
- **拼音首字母搜索**：`xt` 命中「修图主力」，`xtzl` 同理（需一次性生成 `lib\pinyin-initials.txt`）。
- **标签管理器**：全局重命名/合并/删除标签、给标签配色；标签输入框带自动补全。
- **扫描进度**：扫描大目录时状态栏实时显示已扫数量，窗口不再假死。
- **切回窗口自动刷新**：从资源管理器回来时自动同步列表（3 秒防抖）。
- **自检隔离**：`tests\selftest.ps1` 用 `BJ_DATA_DIR` 指向 `tests\_data`，不再污染真实索引。
- **CI / 发布**：GitHub Actions 在 `powershell`(5.1) 与 `pwsh`(7) 两个 shell 上跑 37 项自检；打 tag 自动生成便携 zip。

### 变更
- 索引格式版本号 1 → 2（旧文件可直接读，写入时自动升级）。
- `Import-BJTree` 会记录扫描根到 `settings.json` 的 `indexRoots`。
- 自检项 23 → 37。

## v1.0 — 2026-12-13

- 首个版本：`desktop.ini` + `InfoTip` 原生备注、NTFS 数据流 `BJ.meta` 存标签、中央索引、批量打标签、CSV 导出、右键菜单、一键自愈。
