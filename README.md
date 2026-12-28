# 7-Zip Mac

**English** | [简体中文](#简体中文)

A native SwiftUI front end for 7-Zip on macOS. All packing and unpacking is done by `7zz`, built from the official 7-Zip sources; the interface reproduces the Windows 7-Zip File Manager.

Compression core: 7-Zip official source in the `7zip` submodule (tag `26.06`). No compression algorithm is reimplemented, and there are no third-party dependencies. The UI language can be Simplified Chinese or English, or follow the system setting.

## Screenshots

![Main window](docs/screenshots/主界面.png)

![Browsing an archive](docs/screenshots/压缩包浏览.png)

| Add to archive | Extract |
| --- | --- |
| ![Add](docs/screenshots/添加压缩包.png) | ![Extract](docs/screenshots/提取.png) |

![Options](docs/screenshots/选项.png)

![Dark mode](docs/screenshots/深色模式.png)

## Features

**Browsing**

- One list for both local folders and archive contents; double-click to descend, archives expand like folders.
- Editable address bar (press Return to jump); the dropdown arrow lists every parent path for one-click navigation.
- 12 detail columns: Name, Size, Packed Size, Modified, Created, Accessed, Attributes, CRC, Method, Block, Comment, Encrypted. Click a header to sort, drag to resize. The default view matches Windows (9 columns).
- `Backspace` goes up, `Return` opens, ⌘A selects all, arrow keys move the selection.
- Archive entries containing `/` are folded into a directory hierarchy, matching the Windows version.

**Archive operations**

- Add / update: `a` / `u`, with format (7z, zip, tar, gz, bz2, xz, wim, tar.gz …), level, method (LZMA2 / LZMA / PPMd / BZip2 / Deflate / Deflate64 / Copy), dictionary, word size, solid block, threads, and encryption (`-p` plus `-mhe=on` for encrypted names).
- **Per-type macOS junk switches**: `.DS_Store`, `__MACOSX`, `._*` (AppleDouble), `.Spotlight-V100`, `.Trashes`, `.fseventsd`, `.TemporaryItems`, `.apdisk` each get their own checkbox (in the Add dialog and in Options); the choice is remembered. Only `.DS_Store` and `__MACOSX` are on by default. Each checked item is passed to 7zz as `-xr!<pattern>`.
- Extract: `x`, with output folder, overwrite policy (overwrite / skip / rename / auto-rename), password, and "selected items only".
- Test: `t`, listing bad entries.
- Delete (`d`), rename (`rn`), copy / move (unpack to a temp dir, repack; move also removes the source entries).
- Info: archive properties, entry properties, CRC, method, block, encryption state.
- Every long task runs in the background; progress is parsed from `-bsp1` percentages and shown in the status bar.

**Interaction details**

- Large-icon toolbar: Up, Add, Extract, Test, Copy, Move, Delete, Info.
- Context menu adapts to the current location; files and folders can be dropped into the window (dropping into an archive adds them).
- Password memory: entered once per session, reused afterwards.
- Options: language (follow system / 简体中文 / English), grid lines, confirm before deleting, the 8 macOS junk switches, visible columns, temp folder.
- Full dark-mode support: the toolbar, address bar, list and status bar use semantic colors and adapt automatically.

## Download

[Releases](https://github.com/SensArice/7z-MacOs/releases) hosts the packaged `SevenZipMac-*.dmg` (arm64, ad-hoc signed). Open the DMG, drag `7-Zip Mac` into Applications, and on first launch use right-click → Open.

Or install it with Homebrew:

```sh
brew tap sensarice/sevenzipmac
brew install --cask sevenzipmac
xattr -dr com.apple.quarantine "/Applications/7-Zip Mac.app"   # the build is ad-hoc signed
```

This is a beta: browsing, packing, unpacking, testing, in-archive rename/delete/copy/move, and Finder-side copy/move all work. There is no notarization and no auto-update yet.

## Build

Requires macOS 13+, Xcode command line tools (Swift 5.9+). The 7-Zip sources live in `7zip/` as a submodule:

```bash
git submodule update --init --recursive      # first time only
bash Scripts/build_7zz.sh                    # build 7zz (picks arm64 / x86_64)
bash Scripts/build_app.sh                    # swift build -c release + bundle + ad-hoc sign
open "build/7-Zip Mac.app"
```

`Scripts/build_app.sh` copies `7zz` and `Resources/AppIcon.icns` into `Contents/Resources/`, writes `Info.plist`, and signs ad-hoc (`codesign --sign -`). On another Mac the first launch needs right-click → Open.

Debug environment variables:

- `SEVENZIP_BIN=/path/to/7zz`: override the 7zz binary.
- `SZ_APPEARANCE=dark|light`: force an appearance.
- `SZ_DEMO=add|extract|options|info|about`: open a dialog automatically at launch.
- `SZ_OPEN=/path/to/archive`: open an archive at launch (useful together with `SZ_DEMO`).
- `SZ_DEBUG_COLUMNS=1`: dump column widths and row counts to `/tmp/sz_debug.log`.

## Layout

```
Package.swift                  SwiftPM manifest (executable target SevenZipMac)
Sources/SevenZipMac/
  Models.swift                 Entry / Column / archive formats / dialog payloads
  SevenZip.swift               7zz lookup and invocation, `l -slt` parsing, tasks and progress
  SheetModels.swift            Dialog models and AddOptions
  Browser.swift                Browsing state machine (folders/archives, sorting, navigation, selection)
  Browser+Actions.swift        Add/extract/test/delete/rename/copy-move/info, context menu, drag & drop
  EntryTable.swift             NSTableView wrapper (columns, sorting, context menu, keyboard, drag & drop)
  RootView.swift               Toolbar, address bar, status bar, sheet/alert routing, menu bar
  PathMenu.swift               Parent-path dropdown implemented with NSMenu
  Dialogs.swift                Add / Extract dialogs
  Sheets.swift                 Task progress, info, properties, options, rename, copy-move, password
  Localization.swift           App language (follow system / zh / en) and L()/LF() helpers
  Theme.swift                  Chrome / table / field colors that adapt to dark mode
Resources/Info.plist           App metadata
Resources/AppIcon.icns         App icon
Scripts/build_7zz.sh           Build 7zz
Scripts/build_app.sh           Build + bundle + sign
7zip/                          Official 7-Zip sources (submodule, tag 26.06)
```

## Differences from the Windows version

- Windows 7-Zip has a two-pane layout (tree above, list below). This app follows the Windows **File Manager** single-list layout, with the address bar handling navigation.
- Copy / move inside an archive is implemented by unpacking to a temp folder and repacking, because the command line has no in-archive `cp` / `mv`; large archives take longer and the progress shows both phases.
- GUI-only state (such as "open the archive after adding") is stored in this app's own settings.

## License

The UI code belongs to this project; the `7zip/` submodule is Igor Pavlov's 7-Zip source, licensed under the GNU LGPL, and its unRAR code is covered by the separate unRAR license — please comply with both when redistributing.

---

# 简体中文

macOS 上的 7-Zip 图形界面：用 SwiftUI 复刻 Windows 版 7-Zip 文件管理器的操作方式与布局，压缩与解压内核直接使用 7-Zip 官方源码编译出的 `7zz`（子仓库 `7zip`，当前 tag `26.06`），不重写压缩算法，也不依赖任何第三方库。界面支持简体中文与英文，默认跟随系统语言。

## 界面

![主界面](docs/screenshots/主界面.png)

![压缩包浏览](docs/screenshots/压缩包浏览.png)

| 添加 | 提取 |
| --- | --- |
| ![添加](docs/screenshots/添加压缩包.png) | ![提取](docs/screenshots/提取.png) |

![选项](docs/screenshots/选项.png)

![深色模式](docs/screenshots/深色模式.png)

## 功能

**浏览**

- 本地目录与压缩包内部共用一套文件列表：双击即进入，压缩包直接以目录方式展开。
- 地址栏可手输路径回车跳转；右侧下拉箭头列出所有上级路径，点选任意一级直接跳过去。
- 12 列详细信息：名称、大小、压缩后大小、修改时间、创建时间、访问时间、属性、CRC、方法、块、注释、加密；点表头排序，可拖动列宽。默认视图对齐 Windows（9 列），其余列在「选项 → 列」里开启。
- 上一级（`Backspace`）、刷新、Return 打开，⌘A 全选，方向键移动选择，⌘⌫ 删除。
- 压缩包内条目带 `/` 的路径会按目录层级折叠显示，与 Windows 版一致。

**压缩包操作**

- 添加 / 更新：`a` / `u`，格式（7z、zip、tar、gz、bz2、xz、wim、tar.gz 等）、压缩级别、方法（LZMA2/LZMA/PPMd/BZip2/Deflate/Deflate64/Copy）、字典大小、单词大小、固实块、线程数、加密（`-p` + `-mhe=on` 加密文件名）。
- **macOS 垃圾按类型单独开关**：`.DS_Store`、`__MACOSX`、`._*`（AppleDouble）、`.Spotlight-V100`、`.Trashes`、`.fseventsd`、`.TemporaryItems`、`.apdisk` 各自一个勾选框（压缩对话框与选项里都能勾），勾选结果会记住；默认只勾最常见的 `.DS_Store` 与 `__MACOSX`。勾选后按 `-xr!<模式>` 逐条传给 7zz。
- 提取：`x`，输出目录、覆盖策略（覆盖/跳过/重命名/自动重命名）、密码、仅提取所选条目。
- 测试：`t`，列出错误条目。
- 删除（包内 `d`）、重命名（`rn`）、复制/移动（解包到临时目录 → 重新打包，移动时删除原条目）。
- 信息：压缩包属性、条目属性、CRC、方法、块、加密状态。
- 所有长任务在后台线程跑，进度按 `-bsp1` 的百分比解析，状态栏显示当前任务与百分比。

**交互细节**

- 上排大图标工具栏：上移、添加、提取、测试、复制、移动、删除、信息。
- 右键菜单按当前上下文给出可用操作；支持把文件/文件夹拖进窗口（在压缩包内拖入即添加）。
- 密码记忆：一次输入后本次会话内复用。
- 选项：语言（跟随系统 / 简体中文 / English）、显示网格线、删除时确认、8 项 macOS 垃圾跳过、可见列、临时目录位置。
- 完整深色模式：工具栏、地址栏、列表、状态栏都用语义色，随系统外观自动切换。

## 下载

[Releases](https://github.com/SensArice/7z-MacOs/releases) 里放着打包好的 `SevenZipMac-*.dmg`（arm64，ad-hoc 签名）。打开 DMG，把 `7-Zip Mac` 拖进「应用程序」，首次打开右键 →「打开」。

也可以用 Homebrew 安装：

```sh
brew tap sensarice/sevenzipmac
brew install --cask sevenzipmac
xattr -dr com.apple.quarantine "/Applications/7-Zip Mac.app"   # 这个包是 ad-hoc 签名
```

这是测试版：核心的浏览、压缩、解压、测试、包内重命名/删除/复制移动，以及磁盘上的复制/移动都已可用，尚未做公证（notarization），也没有自动更新。

## 构建

需要 macOS 13+、Xcode 命令行工具（Swift 5.9+）。7-Zip 源码已作为子仓库放在 `7zip/`：

```bash
git submodule update --init --recursive      # 首次
bash Scripts/build_7zz.sh                    # 编译 7zz（自动选 arm64 / x86_64）
bash Scripts/build_app.sh                    # swift build -c release + 打包 + ad-hoc 签名
open "build/7-Zip Mac.app"
```

`Scripts/build_app.sh` 会把 `7zz` 复制进 `Contents/Resources/`，把 `Resources/AppIcon.icns` 复制进 `Contents/Resources/`，写入 `Info.plist`，然后做 ad-hoc 签名（`codesign --sign -`）。分发给他人的机器上首次打开需右键 → 打开。

调试时可以用这些环境变量：

- `SEVENZIP_BIN=/path/to/7zz`：指定 7zz 内核路径。
- `SZ_APPEARANCE=dark|light`：强制外观。
- `SZ_DEMO=add|extract|options|info|about`：启动后自动打开对应对话框。
- `SZ_OPEN=/path/to/archive`：启动后直接打开某个压缩包（常与 `SZ_DEMO` 配合）。
- `SZ_DEBUG_COLUMNS=1`：把列宽与行数打印到 `/tmp/sz_debug.log`。

## 目录结构

```
Package.swift                  SwiftPM 清单（可执行 target SevenZipMac）
Sources/SevenZipMac/
  Models.swift                 Entry / Column / 压缩格式 / 对话框载荷
  SevenZip.swift               7zz 定位与调用、`l -slt` 解析、后台任务与进度
  SheetModels.swift            各弹窗的数据模型与 AddOptions
  Browser.swift                浏览状态机（目录/压缩包、排序、导航、选择）
  Browser+Actions.swift        添加/提取/测试/删除/重命名/复制移动/信息、右键菜单、拖放
  EntryTable.swift             NSTableView 封装（多列、排序、右键、键盘、拖放）
  RootView.swift               工具栏、地址栏、状态栏、sheet/alert 分发、菜单栏
  PathMenu.swift               用 NSMenu 实现父级路径下拉
  Dialogs.swift                添加 / 提取对话框
  Sheets.swift                 任务进度、信息、属性、选项、重命名、复制移动、密码
  Localization.swift           界面语言（跟随系统 / 中文 / 英文）与 L()/LF() 辅助
  Theme.swift                  工具栏 / 列表 / 输入框配色，随深色模式自动适配
Resources/Info.plist           应用信息
Resources/AppIcon.icns         应用图标
Scripts/build_7zz.sh           编译 7zz
Scripts/build_app.sh           编译 + 打包 + 签名
7zip/                          7-Zip 官方源码（子仓库，tag 26.06）
```

## 与 Windows 版的差异

- 7-Zip 在 Windows 上是资源管理器式的两栏（上栏目录树、下栏文件列表）；这里沿用 Windows 版 7-Zip **文件管理器**的单列表布局，地址栏承担目录定位。
- 压缩包内的复制/移动通过临时目录重新打包实现（7-Zip 命令行没有包内 `cp`/`mv`），大压缩包会慢一些，进度条会显示两个阶段。
- 命令行版没有「添加后自动打开」之类的 GUI 状态，选项里的行为按本程序自身设置保存。

## 许可

界面代码为本项目所有；`7zip/` 子仓库是 Igor Pavlov 的 7-Zip 源码，遵循 GNU LGPL，其中 unRAR 代码受单独的 unRAR 许可限制，分发时请一并遵守。