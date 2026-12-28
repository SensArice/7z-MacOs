import AppKit

/// 让 Finder 双击压缩包、把文件拖到 Dock 图标上、`open -a` 都能打开本程序。
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var browser: Browser?
    private var pending: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        if let browser = AppDelegate.browser {
            browser.navigate(to: first.path)
        } else {
            pending.append(first)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 调试用：SZ_APPEARANCE=dark|light 强制外观，便于截图与检查深色模式
        if let mode = ProcessInfo.processInfo.environment["SZ_APPEARANCE"] {
            NSApp.appearance = NSAppearance(named: mode == "dark" ? .darkAqua : .aqua)
        }
        scheduleSnapshotIfNeeded()
        guard let browser = AppDelegate.browser, let first = pending.first else { return }
        browser.navigate(to: first.path)
        pending = []
    }

    /// 调试用：设了 SZ_SNAPSHOT 就把所有可见窗口内容渲染成 PNG（多窗口加序号）再退出。
    private func scheduleSnapshotIfNeeded() {
        guard let out = ProcessInfo.processInfo.environment["SZ_SNAPSHOT"] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            defer { NSApp.terminate(nil) }
            let windows = NSApp.windows.filter { $0.isVisible && ($0.contentView?.bounds.width ?? 0) > 100 }
            let base = (out as NSString).deletingPathExtension
            let ext = (out as NSString).pathExtension
            for (index, window) in windows.enumerated() {
                guard let view = window.contentView,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                guard let data = rep.representation(using: .png, properties: [:]) else { continue }
                let path = index == 0 ? out : "\(base)_\(index + 1).\(ext)"
                try? data.write(to: URL(fileURLWithPath: path))
            }
        }
    }

    /// 调试用：SZ_DEMO=add|extract|options|info|about|rename|copymove 自动打开对应弹窗，配合 SZ_SNAPSHOT 截图。
    static func runDemoIfNeeded(_ browser: Browser) {
        guard let demo = ProcessInfo.processInfo.environment["SZ_DEMO"] else { return }
        Self.log("demo=\(demo)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if ["rename", "copymove", "properties"].contains(demo), browser.selection.isEmpty {
                let first = browser.entries.first(where: { $0.kind != .folder }) ?? browser.entries.first
                if let first { browser.selection = [first.id] }
            }
            switch demo {
            case "properties": browser.showInfo()
            case "add": browser.beginAdd()
            case "extract": browser.beginExtract()
            case "options": browser.showOptions()
            case "info": browser.showInfo()
            case "about": browser.showAbout()
            case "rename": browser.beginRename()
            case "copymove": browser.beginCopyMove(isMove: false)
            case "testadd":
                // 端到端：对 SZ_SRC 指定的文件/文件夹压缩成 SZ_DST
                let env = ProcessInfo.processInfo.environment
                if let src = env["SZ_SRC"] {
                    let source = URL(fileURLWithPath: src)
                    let archive = URL(fileURLWithPath: env["SZ_DST"] ?? "/tmp/mac_test.7z")
                    let options = AddOptions(
                        sources: [source], baseDir: source.deletingLastPathComponent(),
                        archive: archive, format: "7z", level: 5, method: "LZMA2",
                        dictionary: "16m", wordSize: 64, solid: "on", threads: 4,
                        password: "", encryptNames: false, updateMode: .replace,
                        addingToExisting: false,
                        excludes: MacJunk.allCases.filter { browser.macJunkToSkip.contains($0) }.map(\.pattern))
                    browser.performAdd(options)
                }
            case "testextract":
                let env = ProcessInfo.processInfo.environment
                if let archive = env["SZ_ARCH"], let out = env["SZ_OUT"] {
                    browser.performExtract(
                        archive: URL(fileURLWithPath: archive), items: [],
                        destination: URL(fileURLWithPath: out),
                        overwrite: .overwrite, password: "", eliminateDuplicate: false)
                }
            case "extractrun":
                if case .archive(let archive, _) = browser.location {
                    browser.performExtract(archive: archive, items: [], destination: URL(fileURLWithPath: "/tmp/out_extract"), overwrite: .overwrite, password: "", eliminateDuplicate: false)
                }
            case "addrun":
                // 端到端跑一次压缩，验证任务链与进度界面
                let sources = browser.entries.compactMap(\.url)
                guard let dir = browser.folderURL, !sources.isEmpty else { return }
                let options = AddOptions(
                    sources: sources, baseDir: dir,
                    archive: URL(fileURLWithPath: "/tmp/out_ui.7z"),
                    format: "7z", level: 5, method: "LZMA2", dictionary: "16m",
                    wordSize: 64, solid: "on", threads: 4, password: "",
                    encryptNames: false, updateMode: .replace, addingToExisting: false)
                browser.performAdd(options)
            default: break
            }
        }
    }

    static func log(_ message: String) {
        let line = message + "\n"
        let path = "/tmp/sz_debug.log"
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(line.data(using: .utf8)!)
            try? handle.close()
        } else {
            try? line.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}