# BJ Folder Meta

[中文说明](README.md) | English

Attach **Chinese notes and tags to folders that must keep pure-English names** — without renaming them.
Notes show up natively in File Explorer (tooltip + "Comments" column), so the real path stays ASCII while you read Chinese.

- Native display: writes `[.ShellClassInfo] InfoTip` into the folder's `desktop.ini`
- Durable: the authoritative copy (note + tags) lives in the NTFS alternate data stream `BJ.meta`, so it survives moving/copying the folder on NTFS volumes
- Searchable: a central index (`data\index.json`) with boolean queries, wildcards and Pinyin-initial matching
- Self-healing: restores `Hidden+System` attributes, unblocks MotW files, rewrites lost `desktop.ini` from the data stream
- Never renames: `LocalizedResourceName` is deliberately **not** used, because some applications read that localized name instead of the real one

## Requirements

- Windows 10/11, Windows PowerShell 5.1+ (PowerShell 7 also works)
- NTFS volume if you want metadata to travel with the folder

## Install

```powershell
git clone https://github.com/ZJS19981219/bj-folder-meta.git D:\Tools\BJFolderMeta
cd D:\Tools\BJFolderMeta
.\tools\make-pinyin-table.ps1    # one-off: builds lib\pinyin-initials.txt (Pinyin search)
.\BJ.cmd                         # start the GUI
```

Or grab the zip from [Releases](https://github.com/ZJS19981219/bj-folder-meta/releases) (the Pinyin table is already inside).

## Usage

```powershell
$bj = 'D:\Tools\BJFolderMeta\BJFolderMeta.ps1'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Set 'D:\Apps\Photoshop' -Note 'Main editor' -Tags 'design,daily'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Search '#design AND NOT daily'
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Scan 'D:\Apps' -Depth 2
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Validate
powershell -NoProfile -ExecutionPolicy Bypass -File $bj -Repair
```

### Query syntax

| Syntax | Meaning |
|---|---|
| `#tag` | tag contains |
| `a b` | a AND b |
| `a OR b` | a or b |
| `NOT x`, `-x` | exclude |
| `Photo*` | wildcard |
| `is:missing` / `is:untagged` / `has:note` / `has:tag` | special filters |
| `xt` (letters only) | matches Pinyin initials of Chinese text, e.g. 修图主力 → `xtzl` |

## Where the data lives

| Location | Content |
|---|---|
| `<folder>\desktop.ini` | `InfoTip=` — what Explorer displays |
| `<folder>:BJ.meta` (NTFS ADS) | JSON: note, tags, timestamp — the authoritative copy |
| `data\index.json` | search index for the whole library |

FAT32/exFAT USB sticks cannot hold alternate data streams; set `useADS` to `false` in `data\settings.json` to fall back to a hidden `.bj-folder-meta.json` sidecar.

## Tests

```powershell
.\tests\selftest.ps1
```

37 assertions, green on both Windows PowerShell 5.1 and PowerShell 7 (also runs in CI).

## License

MIT. Issues and pull requests are welcome.
