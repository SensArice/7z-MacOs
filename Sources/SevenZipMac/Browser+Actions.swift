import Foundation
import AppKit

// MARK: - 文件操作

extension Browser {

    // MARK: 添加

    func beginAdd() {
        // 压缩包内：先选外部文件，再添加到当前压缩包
        if case .archive(let archive, _) = location {
            let panel = NSOpenPanel()
            panel.canChooseFiles = true
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = true
            panel.prompt = L("添加", "Add")
            panel.message = LF("选择要添加到 “%@” 的文件或文件夹",
                               "Choose files or folders to add to “%@”",
                               archive.lastPathComponent as NSString)
            if panel.runModal() == .OK, !panel.urls.isEmpty {
                beginAdd(into: archive, sources: panel.urls)
            }
            return
        }
        guard let dir = folderURL else { return }
        // 没有选中项时和 Windows 版一样，把当前文件夹里的全部对象打成包
        var sources = selectedEntries.compactMap(\.url)
        if sources.isEmpty {
            sources = entries.compactMap(\.url)
        }
        guard !sources.isEmpty else { return }
        let base = Self.commonDirectory(of: sources) ?? dir
        let baseName: String
        if sources.count == 1 {
            baseName = sources[0].deletingPathExtension().lastPathComponent
        } else {
            baseName = dir.lastPathComponent.isEmpty ? L("压缩包", "Archive") : dir.lastPathComponent
        }
        let target = Self.uniqueURL(dir.appendingPathComponent(baseName + ".7z"))
        sheet = .add(AddSheetModel(sources: sources, baseDir: base, archive: target, addingToExisting: false))
    }

    func beginAdd(into archive: URL, sources: [URL]) {
        guard !sources.isEmpty else { return }
        let base = Self.commonDirectory(of: sources) ?? archive.deletingLastPathComponent()
        sheet = .add(AddSheetModel(sources: sources, baseDir: base, archive: archive, addingToExisting: true))
    }

    func performAdd(_ o: AddOptions) {
        var args: [String] = [o.updateMode == .update ? "u" : "a"]
        args.append("-t\(o.format)")
        args.append("-mx=\(o.level)")
        switch o.format {
        case "7z":
            args.append("-m0=\(o.method)")
            args.append("-md=\(o.dictionary)")
            args.append("-mfb=\(o.wordSize)")
            args.append("-ms=\(o.solid)")
        case "zip", "wim":
            args.append("-mm=\(o.method)")
        default:
            break
        }
        args.append("-mmt=\(o.threads)")
        args.append("-y")
        args.append("-bsp1")
        for pattern in o.excludes {
            args.append("-xr!\(pattern)")
        }
        if !o.password.isEmpty {
            args.append("-p\(o.password)")
            if o.format == "7z" && o.encryptNames { args.append("-mhe=on") }
        }
        args.append("--")
        args.append(o.archive.path)
        for source in o.sources {
            args.append(Self.relativePath(source, from: o.baseDir))
        }

        let title = o.addingToExisting ? L("正在添加文件", "Adding files") : L("正在创建压缩包", "Creating archive")
        runTask(title: title, args: args, cwd: o.baseDir, refresh: true)
    }

    // MARK: 提取

    func beginExtract() {
        switch location {
        case .archive(let archive, _):
            let items = selectedEntries.map(\.path)
            sheet = .extract(ExtractSheetModel(
                archive: archive,
                items: items,
                destination: archive.deletingLastPathComponent(),
                password: passwords[archive.path] ?? ""
            ))
        case .folder:
            guard let archive = selectedArchives.first else { return }
            sheet = .extract(ExtractSheetModel(
                archive: archive,
                items: [],
                destination: archive.deletingLastPathComponent(),
                password: passwords[archive.path] ?? ""
            ))
        }
    }

    func performExtract(archive: URL, items: [String], destination: URL, overwrite: OverwriteMode, password: String, eliminateDuplicate: Bool) {
        var args = ["x", archive.path, "-o\(destination.path)", "-y", "-bsp1", overwrite.flag]
        if !password.isEmpty {
            args.append("-p\(password)")
            passwords[archive.path] = password
        }
        args.append("--")
        args += items

        runTask(title: L("正在提取", "Extracting"), args: args) { [weak self] task in
            guard task.state == .succeeded || task.state == .warning else { return }
            if eliminateDuplicate {
                Self.eliminateDuplicateRoot(in: destination, extractedItems: items)
            }
            self?.reload()
        }
    }

    private static func eliminateDuplicateRoot(in destination: URL, extractedItems: [String]) {
        guard extractedItems.isEmpty else { return }
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(at: destination, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        guard contents.count == 1, let only = contents.first else { return }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: only.path, isDirectory: &isDir), isDir.boolValue else { return }
        guard let children = try? fm.contentsOfDirectory(at: only, includingPropertiesForKeys: nil) else { return }
        for child in children {
            let target = destination.appendingPathComponent(child.lastPathComponent)
            if !fm.fileExists(atPath: target.path) {
                try? fm.moveItem(at: child, to: target)
            }
        }
        try? fm.removeItem(at: only)
    }

    // MARK: 测试

    func testSelected() {
        let archive: URL?
        if case .archive(let a, _) = location {
            archive = a
        } else {
            archive = selectedArchives.first
        }
        guard let archive else { return }
        var args = ["t", archive.path, "-bsp1"]
        if let pw = passwords[archive.path], !pw.isEmpty { args.append("-p\(pw)") }
        runTask(title: L("正在测试压缩包", "Testing archive"), args: args)
    }

    // MARK: 删除 / 重命名

    func deleteSelected() {
        let items = selectedEntries
        guard !items.isEmpty else { return }
        let message = items.count == 1
            ? LF("确定要删除 “%@” 吗？", "Delete “%@”?", items[0].name as NSString)
            : LF("确定要删除这 %d 个对象吗？", "Delete these %d items?", items.count)
        if confirmDelete {
            dialog = DialogPayload(title: L("删除", "Delete"), message: message, buttons: [
                DialogButton(title: L("删除", "Delete"), role: .destructive, action: { [weak self] in self?.performDelete(items) }),
                .cancel()
            ])
        } else {
            performDelete(items)
        }
    }

    private func performDelete(_ items: [Entry]) {
        switch location {
        case .folder:
            let urls = items.compactMap(\.url)
            guard !urls.isEmpty else { return }
            NSWorkspace.shared.recycle(urls) { [weak self] _, error in
                DispatchQueue.main.async {
                    if let error {
                        self?.dialog = .info(L("删除失败", "Delete failed"), error.localizedDescription)
                    }
                    self?.reload()
                }
            }
        case .archive(let archive, _):
            var args = ["d", archive.path, "-y", "-bsp1"]
            if let pw = passwords[archive.path], !pw.isEmpty { args.append("-p\(pw)") }
            args.append("--")
            args += items.map(\.path)
            runTask(title: L("正在删除", "Deleting"), args: args, refresh: true)
        }
    }

    func beginRename() {
        guard selectedEntries.count == 1, let entry = selectedEntries.first else { return }
        sheet = .rename(RenameModel(entry: entry))
    }

    func performRename(_ entry: Entry, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != entry.name else { return }
        switch location {
        case .folder:
            guard let url = entry.url else { return }
            let target = url.deletingLastPathComponent().appendingPathComponent(trimmed)
            do {
                try FileManager.default.moveItem(at: url, to: target)
                reload()
            } catch {
                dialog = .info(L("重命名失败", "Rename failed"), error.localizedDescription)
            }
        case .archive(let archive, _):
            let parent = (entry.path as NSString).deletingLastPathComponent
            let newPath = parent.isEmpty ? trimmed : parent + "/" + trimmed
            var args = ["rn", archive.path, "-y", "-bsp1"]
            if let pw = passwords[archive.path], !pw.isEmpty { args.append("-p\(pw)") }
            args.append("--")
            args.append(entry.path)
            args.append(newPath)
            runTask(title: L("正在重命名", "Renaming"), args: args, refresh: true)
        }
    }

    // MARK: 压缩包内复制 / 移动

    func beginCopyMove(isMove: Bool) {
        let items = selectedEntries
        guard !items.isEmpty else { return }
        if case .archive(let archive, let inner) = location {
            sheet = .copyMove(CopyMoveModel(entries: items, isMove: isMove, archive: archive, currentInner: inner))
            return
        }
        // 文件系统视图：Windows 版这两个按钮在磁盘上是灰的（那边复制移动交给资源管理器），
        // macOS 上没有资源管理器可用，这里直接做，跟 Finder 一样先选目标文件夹。
        guard folderURL != nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = isMove ? L("移动到这里", "Move Here") : L("复制到这里", "Copy Here")
        panel.message = isMove
            ? L("选择要把选中项目移动到的文件夹", "Choose the folder to move the selected items into")
            : L("选择要把选中项目复制到的文件夹", "Choose the folder to copy the selected items into")
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        startFileTransfer(items: items, to: dest, isMove: isMove, overwrite: false)
    }

    /// 文件系统视图下的复制/移动。压缩包内部的走 CopyMoveModel，那条路是交给 7zz 干的。
    func startFileTransfer(items: [Entry], to folder: URL, isMove: Bool, overwrite: Bool) {
        let fm = FileManager.default
        let sources: [URL] = items.compactMap(\.url)
        guard !sources.isEmpty else { return }
        if !overwrite {
            let conflicts = sources.filter {
                fm.fileExists(atPath: folder.appendingPathComponent($0.lastPathComponent).path)
            }
            if !conflicts.isEmpty {
                let names = conflicts.prefix(3).map(\.lastPathComponent).joined(separator: "、")
                let extra = conflicts.count > 3 ? LF("…等 %d 个", "…and %d more", conflicts.count) : ""
                dialog = DialogPayload(
                    title: L("目标位置已有同名项目", "Items with the same name already exist"),
                    message: LF("“%@%@” 已经存在于目标文件夹。\n\n替换：覆盖目标位置的同名项目；跳过：保留目标位置的内容，不复制也不移动这些冲突项。",
                                "“%@%@” already exists in the destination folder.\n\nReplace overwrites them; Skip keeps what is already there and leaves those items alone.",
                                names as NSString, extra as NSString),
                    buttons: [
                        DialogButton(title: L("替换", "Replace"), role: nil, action: { [weak self] in
                            self?.startFileTransfer(items: items, to: folder, isMove: isMove, overwrite: true)
                        }),
                        DialogButton.cancel()
                    ])
                return
            }
        }
        runFileTransfer(sources: sources, to: folder, isMove: isMove)
    }

    private func runFileTransfer(sources: [URL], to folder: URL, isMove: Bool) {
        let fm = FileManager.default
        let task = ZipTask(title: isMove ? L("正在移动文件", "Moving files") : L("正在复制文件", "Copying files"))
        let flag = CancelFlag()
        task.cancelHandler = { flag.cancel() }
        task.detail = sources.first?.lastPathComponent ?? ""
        currentTask = task
        sheet = .task(task)
        let total = max(1, sources.count)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var failures: [String] = []
            for (index, src) in sources.enumerated() {
                if flag.isCancelled { break }
                DispatchQueue.main.async {
                    task.detail = src.lastPathComponent
                    task.percent = Double(index) / Double(total)
                }
                let dst = folder.appendingPathComponent(src.lastPathComponent)
                do {
                    if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
                    if isMove {
                        try fm.moveItem(at: src, to: dst)
                    } else {
                        try fm.copyItem(at: src, to: dst)
                    }
                } catch {
                    failures.append("\(src.lastPathComponent): \(error.localizedDescription)")
                }
            }
            let cancelled = flag.isCancelled
            DispatchQueue.main.async {
                guard let self else { return }
                task.percent = 1
                task.finished = Date()
                if cancelled {
                    task.state = .cancelled
                } else if failures.isEmpty {
                    task.state = .succeeded
                } else {
                    task.state = .failed
                    task.lastError = failures.prefix(6).joined(separator: "\n")
                }
                self.selection = []
                self.reload()
            }
        }
    }

    func performCopyMove(_ model: CopyMoveModel, destination: String) {
        let archive = model.archive
        let pw = passwords[archive.path]
        let temp = Self.newTempDir(prefix: "cm-extract")
        var xArgs = ["x", archive.path, "-o\(temp.path)", "-y", "-bsp1"]
        if let pw, !pw.isEmpty { xArgs.append("-p\(pw)") }
        xArgs.append("--")
        xArgs += model.entries.map(\.path)

        runTask(title: L("正在提取到临时目录", "Extracting to temporary folder"), args: xArgs) { [weak self] task in
            guard let self else { return }
            guard task.state == .succeeded || task.state == .warning else { return }
            let stage = Self.newTempDir(prefix: "cm-stage")
            let fm = FileManager.default
            do {
                for entry in model.entries {
                    let src = temp.appendingPathComponent(entry.path)
                    let rel = destination.isEmpty ? entry.name : destination + "/" + entry.name
                    let dst = stage.appendingPathComponent(rel)
                    try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fm.moveItem(at: src, to: dst)
                }
            } catch {
                self.dialog = .info(L("无法准备临时文件", "Cannot prepare temporary files"), error.localizedDescription)
                return
            }

            let addStaged: () -> Void = { [weak self] in
                guard let self else { return }
                let names = (try? fm.contentsOfDirectory(atPath: stage.path)) ?? []
                guard !names.isEmpty else { return }
                var aArgs = ["a", archive.path, "-y", "-bsp1"]
                if let pw, !pw.isEmpty { aArgs.append("-p\(pw)") }
                aArgs.append("--")
                aArgs += names
                self.runTask(title: model.isMove ? L("正在移动到新位置", "Moving to new location") : L("正在复制到新位置", "Copying to new location"), args: aArgs, cwd: stage, refresh: true) { _ in
                    try? fm.removeItem(at: stage)
                    try? fm.removeItem(at: temp)
                    self.selection = []
                }
            }

            if model.isMove {
                var dArgs = ["d", archive.path, "-y", "-bsp1"]
                if let pw, !pw.isEmpty { dArgs.append("-p\(pw)") }
                dArgs.append("--")
                dArgs += model.entries.map(\.path)
                self.runTask(title: L("正在移除原项目", "Removing original items"), args: dArgs) { [weak self] t in
                    guard t.state == .succeeded || t.state == .warning else { return }
                    addStaged()
                    self?.reload()
                }
            } else {
                addStaged()
            }
        }
    }

    // MARK: 信息 / 选项

    func showInfo() {
        if case .archive(let archive, _) = location {
            sheet = .info(InfoModel(archive: archive, props: archiveProps, itemCount: archiveItemCount))
        } else {
            let items = selectedEntries
            guard !items.isEmpty else { return }
            sheet = .properties(PropertiesModel(entries: items))
        }
    }

    func showOptions() {
        sheet = .options
    }

    func showAbout() {
        dialog = .info(
            L("关于 7-Zip Mac", "About 7-Zip Mac"),
            L("7-Zip Mac 1.0\n内核：7-Zip 26.06（7zz，LGPL / BSD 3-Clause）\n界面：SwiftUI\n\n7-Zip 由 Igor Pavlov 开发，源码取自官方仓库 tag 26.06。",
              "7-Zip Mac 1.0\nEngine: 7-Zip 26.06 (7zz, LGPL / BSD 3-Clause)\nUI: SwiftUI\n\n7-Zip is written by Igor Pavlov; sources come from the official tag 26.06."))
    }

    // MARK: 拖放

    func handleDrop(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if case .archive(let archive, _) = location {
            beginAdd(into: archive, sources: urls)
        } else if let dir = folderURL {
            let base = Self.commonDirectory(of: urls) ?? dir
            let baseName = urls.count == 1
                ? urls[0].deletingPathExtension().lastPathComponent
                : (dir.lastPathComponent.isEmpty ? L("压缩包", "Archive") : dir.lastPathComponent)
            let target = Self.uniqueURL(dir.appendingPathComponent(baseName + ".7z"))
            sheet = .add(AddSheetModel(sources: urls, baseDir: base, archive: target, addingToExisting: false))
        }
    }

    // MARK: 右键菜单

    func menuActions() -> [MenuAction] {
        var items: [MenuAction] = []
        let hasSelection = !selection.isEmpty
        let single = selection.count == 1
        let openFirst = { [weak self] in
            guard let self, let entry = self.selectedEntries.first else { return }
            self.open(entry)
        }

        if isArchive {
            items.append(MenuAction(title: L("打开", "Open"), enabled: hasSelection, handler: openFirst))
            items.append(.sep)
            items.append(MenuAction(title: L("提取…", "Extract…"), enabled: true, handler: { [weak self] in self?.beginExtract() }))
            items.append(MenuAction(title: L("测试", "Test"), enabled: true, handler: { [weak self] in self?.testSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: L("复制到…", "Copy to…"), enabled: hasSelection, handler: { [weak self] in self?.beginCopyMove(isMove: false) }))
            items.append(MenuAction(title: L("移动到…", "Move to…"), enabled: hasSelection, handler: { [weak self] in self?.beginCopyMove(isMove: true) }))
            items.append(MenuAction(title: L("重命名…", "Rename…"), enabled: single, handler: { [weak self] in self?.beginRename() }))
            items.append(MenuAction(title: L("删除", "Delete"), enabled: hasSelection, handler: { [weak self] in self?.deleteSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: L("属性", "Properties"), enabled: hasSelection, handler: { [weak self] in self?.showInfo() }))
        } else {
            items.append(MenuAction(title: L("打开", "Open"), enabled: hasSelection, handler: openFirst))
            items.append(.sep)
            items.append(MenuAction(title: L("添加到压缩包…", "Add to archive…"), enabled: true, handler: { [weak self] in self?.beginAdd() }))
            items.append(MenuAction(title: L("提取…", "Extract…"), enabled: selectedArchives.count == 1, handler: { [weak self] in self?.beginExtract() }))
            items.append(MenuAction(title: L("测试", "Test"), enabled: selectedArchives.count == 1, handler: { [weak self] in self?.testSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: L("复制到…", "Copy to…"), enabled: hasSelection, handler: { [weak self] in self?.beginCopyMove(isMove: false) }))
            items.append(MenuAction(title: L("移动到…", "Move to…"), enabled: hasSelection, handler: { [weak self] in self?.beginCopyMove(isMove: true) }))
            items.append(.sep)
            items.append(MenuAction(title: L("重命名…", "Rename…"), enabled: single, handler: { [weak self] in self?.beginRename() }))
            items.append(MenuAction(title: L("删除", "Delete"), enabled: hasSelection, handler: { [weak self] in self?.deleteSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: L("属性", "Properties"), enabled: hasSelection, handler: { [weak self] in self?.showInfo() }))
            items.append(.sep)
            items.append(MenuAction(title: L("在访达中显示", "Reveal in Finder"), enabled: hasSelection, handler: { [weak self] in
                guard let self else { return }
                let urls = self.selectedEntries.compactMap(\.url)
                if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
            }))
        }
        return items
    }
}