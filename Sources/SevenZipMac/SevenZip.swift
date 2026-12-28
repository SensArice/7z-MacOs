import Foundation
import Combine

struct RunResult {
    var status: Int32
    var output: String
}

struct ArchiveItem {
    var path = ""
    var isFolder = false
    var size: UInt64?
    var packed: UInt64?
    var modified: Date?
    var created: Date?
    var accessed: Date?
    var attributes = ""
    var crc: String?
    var method: String?
    var block: String?
    var comment: String?
    var encrypted = false
}

struct ArchiveListing {
    var props: [(String, String)] = []
    var items: [ArchiveItem] = []
}

// MARK: - -slt 技术列表解析

enum TechnicalListingParser {
    static func date(from value: String) -> Date? {
        guard value.count >= 19 else { return nil }
        let head = String(value.prefix(19))
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: head)
    }

    static func pairs(_ lines: [String]) -> [(String, String)] {
        lines.compactMap { line in
            guard let r = line.range(of: " = ") else { return nil }
            let key = String(line[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
            let value = String(line[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            return key.isEmpty ? nil : (key, value)
        }
    }

    static func parse(_ output: String) -> ArchiveListing {
        var listing = ArchiveListing()
        let lines = output.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        guard let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "--" }) else {
            return listing
        }

        var blocks: [[String]] = []
        var current: [String] = []
        for line in lines[(start + 1)...] {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let isRule = !trimmed.isEmpty && trimmed.allSatisfy { $0 == "-" }
            if trimmed.isEmpty || isRule {
                if !current.isEmpty {
                    blocks.append(current)
                    current = []
                }
                continue
            }
            current.append(line)
        }
        if !current.isEmpty { blocks.append(current) }
        guard !blocks.isEmpty else { return listing }

        listing.props = pairs(blocks[0])

        for block in blocks.dropFirst() {
            let p = Dictionary(pairs(block), uniquingKeysWith: { first, _ in first })
            var item = ArchiveItem()
            item.path = p["Path"] ?? ""
            guard !item.path.isEmpty else { continue }
            item.isFolder = (p["Folder"] == "+")
                || item.path.hasSuffix("/")
                || (p["Attributes"]?.hasPrefix("D") ?? false)
            item.size = p["Size"].flatMap { UInt64($0) }
            item.packed = p["Packed Size"].flatMap { UInt64($0) }
            item.modified = p["Modified"].flatMap(date(from:))
            item.created = p["Created"].flatMap(date(from:))
            item.accessed = p["Accessed"].flatMap(date(from:))
            item.attributes = p["Attributes"] ?? ""
            item.crc = p["CRC"].flatMap { $0.isEmpty ? nil : $0 }
            item.method = p["Method"].flatMap { $0.isEmpty ? nil : $0 }
            item.block = p["Block"].flatMap { $0.isEmpty ? nil : $0 }
            item.comment = p["Comment"].flatMap { $0.isEmpty ? nil : $0 }
            item.encrypted = (p["Encrypted"] == "+")
            listing.items.append(item)
        }
        return listing
    }
}

// MARK: - 7zz 调用

final class SevenZip {
    static let shared = SevenZip()

    let binaryURL: URL

    private init() {
        var candidates: [URL] = []
        if let env = ProcessInfo.processInfo.environment["SEVENZIP_BIN"], !env.isEmpty {
            candidates.append(URL(fileURLWithPath: env))
        }
        if let bundled = Bundle.main.url(forResource: "7zz", withExtension: nil) {
            candidates.append(bundled)
        }
        let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        candidates.append(exeDir.appendingPathComponent("7zz"))
        candidates.append(exeDir.appendingPathComponent("../../../7zip/CPP/7zip/Bundles/Alone2/b/m_arm64/7zz").standardizedFileURL)
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("7zip/CPP/7zip/Bundles/Alone2/b/m_arm64/7zz"))
        binaryURL = candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) } ?? candidates[0]
    }

    /// 同步执行，调用方应在后台线程使用
    func run(_ args: [String], cwd: URL? = nil) -> RunResult {
        let process = Process()
        process.executableURL = binaryURL
        process.arguments = args
        if let cwd { process.currentDirectoryURL = cwd }
        process.standardInput = FileHandle.nullDevice

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
        } catch {
            return RunResult(status: -1, output: LF("无法启动 7zz：%@", "Cannot launch 7zz: %@", error.localizedDescription as NSString))
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return RunResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    func listArchive(_ url: URL, password: String?) -> (status: Int32, output: String, listing: ArchiveListing?) {
        var args = ["l", "-slt"]
        if let pw = password, !pw.isEmpty { args.append("-p\(pw)") }
        args.append("--")
        args.append(url.path)
        let r = run(args)
        if r.status == 0 {
            return (r.status, r.output, TechnicalListingParser.parse(r.output))
        }
        return (r.status, r.output, nil)
    }

    static func isPasswordError(_ text: String) -> Bool {
        let t = text.lowercased()
        if t.contains("wrong password") || t.contains("password is incorrect") { return true }
        if t.contains("cannot open encrypted archive") { return true }
        if t.contains("enter password") { return true }
        return false
    }

    static func tail(_ text: String, lines: Int = 6) -> String {
        let all = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return all.suffix(lines).joined(separator: "\n")
    }
}

// MARK: - 任务

final class ZipTask: ObservableObject, Identifiable {
    enum State {
        case running
        case succeeded
        case warning
        case failed
        case cancelled

        var isFinished: Bool { self != .running }
    }

    let id = UUID()
    @Published var title: String
    @Published var detail: String = ""
    @Published var percent: Double = 0
    @Published var state: State = .running
    @Published var log: String = ""
    @Published var started = Date()
    @Published var finished: Date?
    @Published var exitCode: Int32 = 0
    @Published var lastError: String?

    var onFinish: ((ZipTask) -> Void)?
    /// 非 7zz 任务（文件复制/移动）的取消回调：在 cancel() 里转发出去
    var cancelHandler: (() -> Void)?
    fileprivate var process: Process?
    private var didCancel = false

    init(title: String) {
        self.title = title
    }

    var elapsed: TimeInterval {
        (finished ?? Date()).timeIntervalSince(started)
    }

    var stateText: String {
        switch state {
        case .running: return L("正在处理…", "Working…")
        case .succeeded: return L("已完成", "Completed")
        case .warning: return L("已完成（有警告）", "Completed with warnings")
        case .failed: return L("失败", "Failed")
        case .cancelled: return L("已取消", "Cancelled")
        }
    }

    func cancel() {
        guard state == .running else { return }
        didCancel = true
        state = .cancelled
        finished = Date()
        process?.interrupt()
        cancelHandler?()
    }

    fileprivate func receive(_ rawLine: String) {
        let line = rawLine.replacingOccurrences(of: "\u{08}", with: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return }
        if let (pct, item) = Self.parseProgress(line) {
            percent = min(1, max(0, Double(pct) / 100.0))
            if let item, !item.isEmpty { detail = item }
            return
        }
        log.append(line + "\n")
        if log.count > 8000 { log = String(log.suffix(6000)) }
        if detail.isEmpty { detail = line }
        let lower = line.lowercased()
        if lower.contains("error") || line.contains("错误") || lower.contains("cannot") {
            lastError = line
        }
    }

    fileprivate func finish(_ status: Int32) {
        exitCode = status
        if didCancel {
            state = .cancelled
        } else if status == 0 {
            state = .succeeded
            percent = 1
        } else if status == 1 {
            state = .warning
        } else {
            state = .failed
        }
        finished = Date()
        if state == .failed, lastError == nil {
            lastError = SevenZip.tail(log)
        }
    }

    /// 解析 " 45% 12 - name" 这类进度行
    static func parseProgress(_ line: String) -> (Int, String?)? {
        // 只认行首的 " 45%" 形式：文件名里也可能带 %，用 lastIndex 会把它当成进度，
        // 于是名字里含 % 的文件一出现，进度就跳到错误的值、名字也被截断。
        var i = line.startIndex
        while i < line.endIndex, line[i] == " " { i = line.index(after: i) }
        var digits = ""
        while i < line.endIndex, line[i].isNumber, digits.count < 3 {
            digits.append(line[i])
            i = line.index(after: i)
        }
        guard !digits.isEmpty, i < line.endIndex, line[i] == "%",
              let pct = Int(digits), pct >= 0, pct <= 100 else { return nil }
        let pctIndex = i

        var rest = String(line[line.index(after: pctIndex)...]).trimmingCharacters(in: .whitespaces)
        var item: String?
        let parts = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        if parts.count == 2 {
            var tail = String(parts[1]).trimmingCharacters(in: .whitespaces)
            if tail.hasPrefix("- ") { tail = String(tail.dropFirst(2)) }
            else if tail.hasPrefix("+ ") { tail = String(tail.dropFirst(2)) }
            if !tail.isEmpty { item = tail }
        } else {
            rest = ""
        }
        return (pct, item)
    }

    @discardableResult
    static func start(title: String,
                      arguments: [String],
                      cwd: URL? = nil,
                      onFinish: @escaping (ZipTask) -> Void) -> ZipTask {
        let task = ZipTask(title: title)
        task.onFinish = onFinish

        let process = Process()
        process.executableURL = SevenZip.shared.binaryURL
        process.arguments = arguments
        if let cwd { process.currentDirectoryURL = cwd }
        process.standardInput = FileHandle.nullDevice

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        // 按字节缓冲、只在完整行上做 UTF-8 解码：逐块解码会把跨块的多字节汉字
        // 切成替换字符，进度里的中文文件名就变成乱码。
        var pending = Data()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                // 进程结束后管道会一直以空数据回调，不清掉 handler 会把 CPU 跑满
                handle.readabilityHandler = nil
                let rest = String(decoding: pending, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                pending = Data()
                if !rest.isEmpty {
                    DispatchQueue.main.async { task.receive(rest) }
                }
                return
            }
            // 7z 的进度是用退格（0x08）原地刷新的，整段进度里没有换行。
            // 不把退格当分隔符，几十次刷新就会粘成一整行，界面上出现
            // “1 + 名字…99% 1 + 名字” 这种叠字。这里把退格换成换行，
            // 每次刷新单独成行，空格填充行在下面会被丢掉。
            var bytes = [UInt8](data)
            for i in bytes.indices where bytes[i] == 0x08 { bytes[i] = 0x0A }
            pending.append(contentsOf: bytes)
            while let idx = pending.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
                let lineData = pending[pending.startIndex..<idx]
                pending = Data(pending[pending.index(after: idx)...])
                var line = String(decoding: lineData, as: UTF8.self)
                line = line.replacingOccurrences(of: "\u{08}", with: " ")
                if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    DispatchQueue.main.async { task.receive(line) }
                }
            }
            if pending.count > 8192 { pending = Data(pending.suffix(2048)) }
        }

        process.terminationHandler = { proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                task.finish(proc.terminationStatus)
                task.onFinish?(task)
            }
        }

        do {
            try process.run()
        } catch {
            DispatchQueue.main.async {
                task.log += LF("无法启动 7zz：%@\n", "Cannot launch 7zz: %@\n", error.localizedDescription as NSString)
                task.lastError = error.localizedDescription
                task.finish(-1)
                task.onFinish?(task)
            }
            return task
        }

        task.process = process
        return task
    }
}