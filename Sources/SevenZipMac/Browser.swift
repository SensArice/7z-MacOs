import Foundation
import AppKit
import Combine

// MARK: - 浏览模型

final class Browser: ObservableObject {

    enum Location: Equatable {
        case folder(URL)
        case archive(URL, String)
    }

    @Published var location: Location
    @Published var entries: [Entry] = []
    @Published var selection: Set<String> = []
    @Published var sortColumn: Column = .name
    @Published var sortAscending: Bool = true
    @Published var loading = false
    @Published var currentTask: ZipTask?
    @Published var sheet: Sheet?
    @Published var dialog: DialogPayload?
    @Published var archiveProps: [(String, String)] = []
    @Published var archiveItemCount = 0

    @Published var showGrid: Bool { didSet { defaults.set(showGrid, forKey: "showGrid") } }
    @Published var showIcons: Bool { didSet { defaults.set(showIcons, forKey: "showIcons") } }
    @Published var confirmDelete: Bool { didSet { defaults.set(confirmDelete, forKey: "confirmDelete") } }
    /// 压缩时要跳过的 macOS 元数据类型，默认只勾最常见的 .DS_Store 与 __MACOSX
    @Published var macJunkToSkip: Set<MacJunk> {
        didSet { defaults.set(macJunkToSkip.map(\.rawValue), forKey: "macJunkToSkip") }
    }
    @Published var visibleColumns: Set<Column> {
        didSet {
            defaults.set(visibleColumns.map(\.rawValue), forKey: "visibleColumns")
        }
    }
    /// 界面语言；改动后立即持久化，并由 SwiftUI 重新渲染整棵树
    @Published var language: AppLanguage {
        didSet { L10n.setting = language }
    }

    /// 默认显示的列，对齐 Windows 版 7-Zip 的初始视图（不含创建/访问时间、加密）
    static let defaultColumns: Set<Column> = [
        .name, .size, .packedSize, .modified, .attributes, .crc, .method, .block, .comment
    ]

    var passwords: [String: String] = [:]
    private var loadToken = UUID()
    private let defaults = UserDefaults.standard

    static let resourceKeys: Set<URLResourceKey> = [
        .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey,
        .contentModificationDateKey, .creationDateKey, .contentAccessDateKey,
        .isHiddenKey, .isWritableKey
    ]

    // MARK: 初始化

    init() {
        location = .folder(FileManager.default.homeDirectoryForCurrentUser)
        language = L10n.setting
        showGrid = UserDefaults.standard.object(forKey: "showGrid") as? Bool ?? false
        showIcons = UserDefaults.standard.object(forKey: "showIcons") as? Bool ?? true
        confirmDelete = UserDefaults.standard.object(forKey: "confirmDelete") as? Bool ?? true
        if let stored = UserDefaults.standard.array(forKey: "macJunkToSkip") as? [String] {
            macJunkToSkip = Set(stored.compactMap(MacJunk.init(rawValue:)))
        } else if UserDefaults.standard.object(forKey: "skipMacMetadata") as? Bool == false {
            macJunkToSkip = []            // 老版本关过就用关的状态
        } else {
            macJunkToSkip = MacJunk.defaultSelection
        }
        if let stored = UserDefaults.standard.array(forKey: "visibleColumns") as? [String] {
            let cols = Set(stored.compactMap { Column(rawValue: $0) })
            visibleColumns = cols.isEmpty ? Browser.defaultColumns : cols
        } else {
            visibleColumns = Browser.defaultColumns
        }
        reload()
        cleanTemp()
    }

    // MARK: 状态

    var isArchive: Bool {
        if case .archive = location { return true }
        return false
    }

    var folderURL: URL? {
        if case .folder(let url) = location { return url }
        return nil
    }

    var archiveURL: URL? {
        if case .archive(let url, _) = location { return url }
        return nil
    }

    var innerPath: String {
        if case .archive(_, let inner) = location { return inner }
        return ""
    }

    var displayPath: String {
        switch location {
        case .folder(let url):
            return url.path
        case .archive(let url, let inner):
            return inner.isEmpty ? url.path : url.path + "/" + inner
        }
    }

    /// 标题栏模仿 Windows 版：显示完整路径，末尾带程序名
    var windowTitle: String {
        let path = displayPath
        return path.isEmpty ? "7-Zip Mac" : path + " - 7-Zip Mac"
    }

    var canGoUp: Bool {
        switch location {
        case .folder(let url): return url.path != "/"
        case .archive: return true
        }
    }

    var canAdd: Bool { folderURL != nil || isArchive }
    var canExtract: Bool { isArchive || selectedArchives.count == 1 }
    var canTest: Bool { canExtract }
    var canDelete: Bool { !selection.isEmpty }
    var canInfo: Bool { isArchive || !selection.isEmpty }
    var canEditArchive: Bool { isArchive && !selection.isEmpty }
    /// 复制/移动：压缩包内是 7zz 的活，磁盘上是真正的文件操作，两边都要亮
    var canCopyMove: Bool { (isArchive || folderURL != nil) && !selection.isEmpty }
    var canRename: Bool { selection.count == 1 }

    var selectedEntries: [Entry] {
        entries.filter { selection.contains($0.id) }
    }

    var selectedArchives: [URL] {
        selectedEntries.compactMap { $0.isArchive ? $0.url : nil }
    }

    var statusText: String {
        let count = entries.count
        let total = entries.reduce(UInt64(0)) { $0 + ($1.size ?? 0) }
        return LF("%d 个对象, %@ 字节", "%d objects, %@ bytes",
                  count, Fmt.grouped(total) as NSString)
    }

    var selectionText: String {
        let sel = selectedEntries
        guard !sel.isEmpty else { return "" }
        let total = sel.reduce(UInt64(0)) { $0 + ($1.size ?? 0) }
        return LF("已选择 %d 个对象, %@ 字节", "Selected %d objects, %@ bytes",
                  sel.count, Fmt.grouped(total) as NSString)
    }

    // MARK: 读取目录

    func reload() {
        let token = UUID()
        loadToken = token
        switch location {
        case .folder(let url):
            loading = true
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let list = Self.readFolder(url)
                DispatchQueue.main.async {
                    guard let self, self.loadToken == token else { return }
                    self.entries = self.sorted(list)
                    self.loading = false
                    self.selection = self.selection.intersection(Set(self.entries.map(\.id)))
                }
            }
        case .archive(let url, let inner):
            loadArchive(url, inner: inner, token: token)
        }
    }

    private static func readFolder(_ url: URL) -> [Entry] {
        let fm = FileManager.default
        // 注意：Foundation 的目录枚举（contentsOfDirectory 两种重载）在 macOS 上会
        // 跳过 AppleDouble（._*）文件，而 Windows 版 7-Zip 会把它们列出来，
        // 所以这里直接用 POSIX readdir 枚举。
        let names = Self.posixDirectoryNames(url.path)
        var result: [Entry] = []
        result.reserveCapacity(names.count)
        for name in names {
            let u = url.appendingPathComponent(name)
            guard let values = try? u.resourceValues(forKeys: resourceKeys) else { continue }
            let isDir = values.isDirectory ?? false
            let isLink = values.isSymbolicLink ?? false
            var kind: EntryKind = isDir ? .folder : .file
            if isLink { kind = .symlink }
            if !isDir && ArchiveTypes.isArchive(u) { kind = .archive }

            var chars = Array(".....")
            if isDir { chars[0] = "D" } else { chars[4] = "A" }
            if values.isHidden == true { chars[3] = "H" }
            if values.isWritable == false && !isDir { chars[2] = "R" }

            result.append(Entry(
                id: u.path,
                name: u.lastPathComponent,
                path: u.path,
                kind: kind,
                size: isDir ? nil : UInt64(values.fileSize ?? 0),
                packedSize: nil,
                modified: values.contentModificationDate,
                created: values.creationDate,
                accessed: values.contentAccessDate,
                attributes: String(chars),
                crc: nil, method: nil, block: nil, comment: nil,
                encrypted: false,
                url: u
            ))
        }
        return result
    }

    /// 用 POSIX readdir 读目录，绕开 Foundation 对 ._*（AppleDouble）的隐藏。
    private static func posixDirectoryNames(_ path: String) -> [String] {
        guard let dir = opendir(path) else { return [] }
        defer { closedir(dir) }
        var names: [String] = []
        while let ent = readdir(dir) {
            let name = withUnsafePointer(to: ent.pointee.d_name) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) {
                    String(cString: $0)
                }
            }
            if name == "." || name == ".." || name.isEmpty { continue }
            names.append(name)
        }
        return names
    }

    private func loadArchive(_ url: URL, inner: String, token: UUID) {
        loading = true
        let pw = passwords[url.path]
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = SevenZip.shared.listArchive(url, password: pw)
            DispatchQueue.main.async {
                guard let self, self.loadToken == token else { return }
                self.loading = false
                if let listing = result.listing, result.status == 0 || result.status == 1 {
                    self.archiveProps = listing.props
                    self.archiveItemCount = listing.items.count
                    self.entries = self.sorted(Self.children(of: listing.items, in: inner, archive: url))
                    self.selection = self.selection.intersection(Set(self.entries.map(\.id)))
                } else if SevenZip.isPasswordError(result.output), pw == nil {
                    self.entries = []
                    self.sheet = .password(PasswordModel(archive: url, retry: { [weak self] in
                        self?.location = .archive(url, inner)
                        self?.reload()
                    }))
                } else {
                    self.entries = []
                    self.dialog = .info(
                        L("无法打开压缩包", "Cannot open archive"),
                        LF("“%@” 不是压缩包，或者文件已损坏。\n\n%@",
                           "“%@” is not an archive, or the file is damaged.\n\n%@",
                           url.lastPathComponent as NSString, SevenZip.tail(result.output) as NSString))
                }
            }
        }
    }

    private static func children(of items: [ArchiveItem], in inner: String, archive: URL) -> [Entry] {
        let prefix: String
        if inner.isEmpty {
            prefix = ""
        } else {
            prefix = inner.hasSuffix("/") ? inner : inner + "/"
        }

        var result: [Entry] = []
        var directNames: Set<String> = []
        var synthesized: Set<String> = []

        for item in items {
            var p = item.path
            if p.hasSuffix("/") { p.removeLast() }
            guard p.hasPrefix(prefix), p.count > prefix.count else { continue }
            let rest = String(p.dropFirst(prefix.count))
            let comps = rest.split(separator: "/").map(String.init)
            guard let first = comps.first else { continue }
            if comps.count == 1 {
                directNames.insert(first)
                let childPath = prefix + first
                result.append(makeEntry(item, name: first, path: childPath, archive: archive))
            }
        }

        for item in items {
            var p = item.path
            if p.hasSuffix("/") { p.removeLast() }
            guard p.hasPrefix(prefix), p.count > prefix.count else { continue }
            let rest = String(p.dropFirst(prefix.count))
            let comps = rest.split(separator: "/").map(String.init)
            guard let first = comps.first, comps.count > 1 else { continue }
            if directNames.contains(first) || synthesized.contains(first) { continue }
            synthesized.insert(first)
            var entry = Entry(id: prefix + first + "/", name: first, path: prefix + first, kind: .folder)
            entry.attributes = "D...."
            result.append(entry)
        }

        return result
    }

    private static func makeEntry(_ item: ArchiveItem, name: String, path: String, archive: URL) -> Entry {
        var kind: EntryKind = item.isFolder ? .folder : .file
        if !item.isFolder && ArchiveTypes.isArchiveName(name) { kind = .archive }
        return Entry(
            id: path + (item.isFolder ? "/" : ""),
            name: name,
            path: path,
            kind: kind,
            size: item.size,
            packedSize: item.packed,
            modified: item.modified,
            created: item.created,
            accessed: item.accessed,
            attributes: item.attributes,
            crc: item.crc,
            method: item.method,
            block: item.block,
            comment: item.comment,
            encrypted: item.encrypted,
            url: archive
        )
    }

    // MARK: 排序

    private func cmp<T: Comparable>(_ a: T?, _ b: T?) -> ComparisonResult {
        switch (a, b) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedAscending
        case (_, nil): return .orderedDescending
        case let (x?, y?):
            if x < y { return .orderedAscending }
            if x > y { return .orderedDescending }
            return .orderedSame
        }
    }

    private func compare(_ a: Entry, _ b: Entry) -> ComparisonResult {
        var r: ComparisonResult = .orderedSame
        switch sortColumn {
        case .name: r = a.name.localizedStandardCompare(b.name)
        case .size: r = cmp(a.size, b.size)
        case .packedSize: r = cmp(a.packedSize, b.packedSize)
        case .modified: r = cmp(a.modified, b.modified)
        case .created: r = cmp(a.created, b.created)
        case .accessed: r = cmp(a.accessed, b.accessed)
        case .attributes: r = a.attributes.localizedStandardCompare(b.attributes)
        case .crc: r = (a.crc ?? "").localizedStandardCompare(b.crc ?? "")
        case .method: r = (a.method ?? "").localizedStandardCompare(b.method ?? "")
        case .block: r = (a.block ?? "").localizedStandardCompare(b.block ?? "")
        case .comment: r = (a.comment ?? "").localizedStandardCompare(b.comment ?? "")
        case .encrypted:
            if a.encrypted == b.encrypted { r = .orderedSame }
            else { r = a.encrypted ? .orderedDescending : .orderedAscending }
        }
        if r == .orderedSame {
            r = a.name.localizedStandardCompare(b.name)
        }
        if sortAscending { return r }
        switch r {
        case .orderedAscending: return .orderedDescending
        case .orderedDescending: return .orderedAscending
        default: return .orderedSame
        }
    }

    func sorted(_ list: [Entry]) -> [Entry] {
        list.sorted { compare($0, $1) == .orderedAscending }
    }

    func setSort(_ column: Column, ascending: Bool) {
        if sortColumn == column && sortAscending == ascending { return }
        sortColumn = column
        sortAscending = ascending
        entries = sorted(entries)
    }

    func selectAll() {
        selection = Set(entries.map(\.id))
    }

    func invertSelection() {
        selection = Set(entries.map(\.id)).subtracting(selection)
    }

    // MARK: 导航

    func goUp() {
        switch location {
        case .folder(let url):
            let parent = url.deletingLastPathComponent()
            guard parent.path != url.path else { return }
            location = .folder(parent)
            selection = []
            reload()
        case .archive(let archive, let inner):
            if inner.isEmpty {
                location = .folder(archive.deletingLastPathComponent())
            } else {
                var comps = inner.split(separator: "/").map(String.init)
                comps.removeLast()
                location = .archive(archive, comps.joined(separator: "/"))
            }
            selection = []
            reload()
        }
    }

    func jump(to newLocation: Location) {
        location = newLocation
        selection = []
        reload()
    }

    func openArchive(at url: URL) {
        selection = []
        location = .archive(url, "")
        reload()
    }

    func openArchivePanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = L("选择压缩包", "Choose an archive")
        panel.prompt = L("打开", "Open")
        if panel.runModal() == .OK, let url = panel.url {
            openArchive(at: url)
        }
    }

    func navigate(to raw: String) {
        let path = (raw as NSString).expandingTildeInPath
        guard !path.isEmpty else { return }
        let fm = FileManager.default
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: path, isDirectory: &isDir) {
            if isDir.boolValue {
                location = .folder(URL(fileURLWithPath: path))
                selection = []
                reload()
                return
            }
            let url = URL(fileURLWithPath: path)
            if ArchiveTypes.isArchive(url) {
                openArchive(at: url)
                return
            }
            NSWorkspace.shared.open(url)
            return
        }

        let comps = (path as NSString).pathComponents
        if comps.count > 1 {
            for i in stride(from: comps.count, through: 1, by: -1) {
                let candidate = NSString.path(withComponents: Array(comps.prefix(i)))
                var dirFlag: ObjCBool = false
                if fm.fileExists(atPath: candidate, isDirectory: &dirFlag), !dirFlag.boolValue {
                    let url = URL(fileURLWithPath: candidate)
                    if ArchiveTypes.isArchive(url) {
                        let inner = comps.dropFirst(i).joined(separator: "/")
                        location = .archive(url, inner)
                        selection = []
                        reload()
                        return
                    }
                }
            }
        }
        dialog = .info(L("路径不存在", "Path not found"), path)
    }

    func ancestorLocations() -> [(String, Location)] {
        var result: [(String, Location)] = []
        switch location {
        case .folder(let url):
            // 只按字符串上溯，并且一到 "/" 就停。
            // 原因：URL.deletingLastPathComponent() 对目录形式的 URL（绝对路径带结尾斜杠，
            // 例如 FileManager.homeDirectoryForCurrentUser 给出的 file:///Users/xxx/）在
            // 上溯到根之后不会停在 "/"，而是继续返回 "/.."、"/../.."、"/../../.."……
            // 于是 "parent == current" 永远不成立，地址栏下拉三角一点就死循环，
            // CPU 打满、内存一路涨到几个 GB，整个软件卡死。
            var path = url.path
            if path.isEmpty { path = "/" }
            var steps = 0
            while steps < 4096 {
                steps += 1
                result.append((path, .folder(URL(fileURLWithPath: path))))
                if path == "/" { break }
                let parent = (path as NSString).deletingLastPathComponent
                if parent.isEmpty || parent == path { break }
                path = parent
            }
        case .archive(let archive, let inner):
            let comps = inner.split(separator: "/").map(String.init)
            result.append((inner.isEmpty ? archive.path : archive.path + "/" + inner, .archive(archive, inner)))
            if !comps.isEmpty {
                for i in stride(from: comps.count - 1, through: 0, by: -1) {
                    let p = comps.prefix(i).joined(separator: "/")
                    result.append((p.isEmpty ? archive.path : archive.path + "/" + p, .archive(archive, p)))
                }
            }
            let parent = archive.deletingLastPathComponent()
            result.append((parent.path, .folder(parent)))
        }
        return result
    }

    // MARK: 打开条目

    func open(_ entry: Entry) {
        switch location {
        case .folder:
            guard let url = entry.url else { return }
            switch entry.kind {
            case .folder:
                location = .folder(url)
                selection = []
                reload()
            case .archive:
                openArchive(at: url)
            default:
                NSWorkspace.shared.open(url)
            }
        case .archive(let archive, _):
            if entry.isDirectory {
                location = .archive(archive, entry.path)
                selection = []
                reload()
            } else {
                extractAndOpen(archive: archive, innerPath: entry.path, password: passwords[archive.path])
            }
        }
    }

    private func extractAndOpen(archive: URL, innerPath: String, password: String?) {
        let temp = Self.newTempDir(prefix: "open")
        var args = ["x", archive.path, "-o\(temp.path)", "-y", "-bsp1"]
        if let password, !password.isEmpty { args.append("-p\(password)") }
        args.append("--")
        args.append(innerPath)

        let task = ZipTask.start(title: L("正在打开", "Opening"), arguments: args) { [weak self] t in
            guard t.state == .succeeded || t.state == .warning else {
                self?.dialog = .info(L("打开失败", "Open failed"),
                                     t.lastError ?? LF("7-Zip 退出代码 %d", "7-Zip exit code %d", t.exitCode))
                return
            }
            let target = temp.appendingPathComponent(innerPath)
            NSWorkspace.shared.open(target)
        }
        currentTask = task
        sheet = .task(task)
    }

    // MARK: 密码

    func password(for archive: URL) -> String? {
        passwords[archive.path]
    }

    func setPassword(_ password: String, for archive: URL) {
        passwords[archive.path] = password
    }

    func cancelPassword(_ model: PasswordModel) {
        sheet = nil
        if case .archive(let archive, _) = location, archive == model.archive, entries.isEmpty {
            location = .folder(archive.deletingLastPathComponent())
            reload()
        }
    }

    // MARK: 任务

    func runTask(title: String, args: [String], cwd: URL? = nil, refresh: Bool = false, completion: ((ZipTask) -> Void)? = nil) {
        let task = ZipTask.start(title: title, arguments: args, cwd: cwd) { [weak self] t in
            guard let self else { return }
            self.currentTask = t
            if refresh { self.reload() }
            completion?(t)
            if t.state == .failed {
                self.dialog = .info(L("操作失败", "Operation failed"),
                                    t.lastError ?? LF("7-Zip 退出代码 %d", "7-Zip exit code %d", t.exitCode))
            }
        }
        currentTask = task
        sheet = .task(task)
    }

    func showCurrentTask() {
        if let task = currentTask {
            sheet = .task(task)
        }
    }

    // MARK: 工具

    static func relativePath(_ url: URL, from base: URL) -> String {
        let b = base.standardizedFileURL.path
        let p = url.standardizedFileURL.path
        if p == b { return url.lastPathComponent }
        if p.hasPrefix(b + "/") { return String(p.dropFirst(b.count + 1)) }
        return url.lastPathComponent
    }

    static func commonDirectory(of urls: [URL]) -> URL? {
        guard let first = urls.first else { return nil }
        var comps = first.deletingLastPathComponent().pathComponents
        for url in urls.dropFirst() {
            let other = url.deletingLastPathComponent().pathComponents
            var i = 0
            while i < comps.count, i < other.count, comps[i] == other[i] { i += 1 }
            comps = Array(comps.prefix(i))
        }
        guard !comps.isEmpty else { return nil }
        return URL(fileURLWithPath: NSString.path(withComponents: comps))
    }

    static func uniqueURL(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        let dir = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        var index = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            let candidate = dir.appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            index += 1
        }
    }

    static func tempRoot() -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("SevenZipMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func newTempDir(prefix: String) -> URL {
        let dir = tempRoot().appendingPathComponent(prefix + "-" + UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func cleanTemp() {
        let root = Self.tempRoot()
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default
            guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
            let cutoff = Date().addingTimeInterval(-24 * 3600)
            for item in items {
                if let date = try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                   date < cutoff {
                    try? fm.removeItem(at: item)
                }
            }
        }
    }
}