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
            panel.prompt = "添加"
            panel.message = "选择要添加到 “\(archive.lastPathComponent)” 的文件或文件夹"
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
            baseName = dir.lastPathComponent.isEmpty ? "压缩包" : dir.lastPathComponent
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
        if o.skipMacMetadata {
            // macOS 上到处是这些元数据，默认不进包
            args.append("-xr!.DS_Store")
            args.append("-xr!__MACOSX")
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

        let title = o.addingToExisting ? "正在添加文件" : "正在创建压缩包"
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

        runTask(title: "正在提取", args: args) { [weak self] task in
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
        runTask(title: "正在测试压缩包", args: args)
    }

    // MARK: 删除 / 重命名

    func deleteSelected() {
        let items = selectedEntries
        guard !items.isEmpty else { return }
        let message = items.count == 1
            ? "确定要删除 “\(items[0].name)” 吗？"
            : "确定要删除这 \(items.count) 个对象吗？"
        if confirmDelete {
            dialog = DialogPayload(title: "删除", message: message, buttons: [
                DialogButton(title: "删除", role: .destructive, action: { [weak self] in self?.performDelete(items) }),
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
                        self?.dialog = .info("删除失败", error.localizedDescription)
                    }
                    self?.reload()
                }
            }
        case .archive(let archive, _):
            var args = ["d", archive.path, "-y", "-bsp1"]
            if let pw = passwords[archive.path], !pw.isEmpty { args.append("-p\(pw)") }
            args.append("--")
            args += items.map(\.path)
            runTask(title: "正在删除", args: args, refresh: true)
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
                dialog = .info("重命名失败", error.localizedDescription)
            }
        case .archive(let archive, _):
            let parent = (entry.path as NSString).deletingLastPathComponent
            let newPath = parent.isEmpty ? trimmed : parent + "/" + trimmed
            var args = ["rn", archive.path, "-y", "-bsp1"]
            if let pw = passwords[archive.path], !pw.isEmpty { args.append("-p\(pw)") }
            args.append("--")
            args.append(entry.path)
            args.append(newPath)
            runTask(title: "正在重命名", args: args, refresh: true)
        }
    }

    // MARK: 压缩包内复制 / 移动

    func beginCopyMove(isMove: Bool) {
        guard case .archive(let archive, let inner) = location else { return }
        let items = selectedEntries
        guard !items.isEmpty else { return }
        sheet = .copyMove(CopyMoveModel(entries: items, isMove: isMove, archive: archive, currentInner: inner))
    }

    func performCopyMove(_ model: CopyMoveModel, destination: String) {
        let archive = model.archive
        let pw = passwords[archive.path]
        let temp = Self.newTempDir(prefix: "cm-extract")
        var xArgs = ["x", archive.path, "-o\(temp.path)", "-y", "-bsp1"]
        if let pw, !pw.isEmpty { xArgs.append("-p\(pw)") }
        xArgs.append("--")
        xArgs += model.entries.map(\.path)

        runTask(title: "正在提取到临时目录", args: xArgs) { [weak self] task in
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
                self.dialog = .info("无法准备临时文件", error.localizedDescription)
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
                self.runTask(title: model.isMove ? "正在移动到新位置" : "正在复制到新位置", args: aArgs, cwd: stage, refresh: true) { _ in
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
                self.runTask(title: "正在移除原项目", args: dArgs) { [weak self] t in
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
        dialog = .info("关于 7-Zip Mac",
                       "7-Zip Mac 1.0\n内核：7-Zip 26.06（7zz，LGPL / BSD 3-Clause）\n界面：SwiftUI\n\n7-Zip 由 Igor Pavlov 开发，源码取自官方仓库 tag 26.06。")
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
                : (dir.lastPathComponent.isEmpty ? "压缩包" : dir.lastPathComponent)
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
            items.append(MenuAction(title: "打开", enabled: hasSelection, handler: openFirst))
            items.append(.sep)
            items.append(MenuAction(title: "提取…", enabled: true, handler: { [weak self] in self?.beginExtract() }))
            items.append(MenuAction(title: "测试", enabled: true, handler: { [weak self] in self?.testSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: "复制到…", enabled: hasSelection, handler: { [weak self] in self?.beginCopyMove(isMove: false) }))
            items.append(MenuAction(title: "移动到…", enabled: hasSelection, handler: { [weak self] in self?.beginCopyMove(isMove: true) }))
            items.append(MenuAction(title: "重命名…", enabled: single, handler: { [weak self] in self?.beginRename() }))
            items.append(MenuAction(title: "删除", enabled: hasSelection, handler: { [weak self] in self?.deleteSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: "属性", enabled: hasSelection, handler: { [weak self] in self?.showInfo() }))
        } else {
            items.append(MenuAction(title: "打开", enabled: hasSelection, handler: openFirst))
            items.append(.sep)
            items.append(MenuAction(title: "添加到压缩包…", enabled: hasSelection, handler: { [weak self] in self?.beginAdd() }))
            items.append(MenuAction(title: "提取…", enabled: selectedArchives.count == 1, handler: { [weak self] in self?.beginExtract() }))
            items.append(MenuAction(title: "测试", enabled: selectedArchives.count == 1, handler: { [weak self] in self?.testSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: "重命名…", enabled: single, handler: { [weak self] in self?.beginRename() }))
            items.append(MenuAction(title: "删除", enabled: hasSelection, handler: { [weak self] in self?.deleteSelected() }))
            items.append(.sep)
            items.append(MenuAction(title: "属性", enabled: hasSelection, handler: { [weak self] in self?.showInfo() }))
            items.append(.sep)
            items.append(MenuAction(title: "在访达中显示", enabled: hasSelection, handler: { [weak self] in
                guard let self else { return }
                let urls = self.selectedEntries.compactMap(\.url)
                if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
            }))
        }
        return items
    }
}