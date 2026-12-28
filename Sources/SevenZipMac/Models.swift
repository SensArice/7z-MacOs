import Foundation
import AppKit
import SwiftUI

// MARK: - 条目

enum EntryKind: String {
    case folder
    case archive
    case file
    case symlink
}

struct Entry: Identifiable, Hashable {
    let id: String
    var name: String
    var path: String
    var kind: EntryKind = .file
    var size: UInt64?
    var packedSize: UInt64?
    var modified: Date?
    var created: Date?
    var accessed: Date?
    var attributes: String = ""
    var crc: String?
    var method: String?
    var block: String?
    var comment: String?
    var encrypted: Bool = false
    var url: URL?

    var isDirectory: Bool { kind == .folder }
    var isArchive: Bool { kind == .archive }
}

// MARK: - 列

enum Column: String, CaseIterable, Identifiable {
    case name
    case size
    case packedSize
    case modified
    case created
    case accessed
    case attributes
    case crc
    case method
    case block
    case comment
    case encrypted

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return L("名称", "Name")
        case .size: return L("大小", "Size")
        case .packedSize: return L("压缩后大小", "Packed")
        case .modified: return L("修改时间", "Modified")
        case .created: return L("创建时间", "Created")
        case .accessed: return L("访问时间", "Accessed")
        case .attributes: return L("属性", "Attributes")
        case .crc: return "CRC"
        case .method: return L("方法", "Method")
        case .block: return L("块", "Block")
        case .comment: return L("注释", "Comment")
        case .encrypted: return L("加密", "Encrypted")
        }
    }

    /// 表格列宽：英文表头比中文长，默认宽度按语言微调，避免表头被截断。
    var defaultWidthForLanguage: CGFloat {
        let english = L10n.isEnglish
        switch self {
        case .name: return 280
        case .size: return english ? 100 : 90
        case .packedSize: return english ? 110 : 104
        case .modified, .created, .accessed: return english ? 140 : 130
        case .attributes: return english ? 130 : 120
        case .crc: return 80
        case .method: return english ? 110 : 100
        case .block: return 58
        case .comment: return english ? 110 : 90
        case .encrypted: return english ? 90 : 46
        }
    }

    var alignment: NSTextAlignment {
        switch self {
        case .size, .packedSize, .block: return .right
        case .encrypted: return .center
        default: return .left
        }
    }
}

// MARK: - 压缩包格式识别

enum ArchiveTypes {
    static let extensions: Set<String> = [
        "7z", "zip", "zipx", "rar", "tar", "gz", "tgz", "bz2", "tbz", "tbz2",
        "xz", "txz", "zst", "lzma", "lz", "cab", "iso", "wim", "swm", "dmg",
        "apfs", "hfs", "arj", "lzh", "lha", "cpio", "rpm", "deb", "xar", "pkg",
        "001", "z", "br", "lz4", "chm", "msi", "ntfs", "img", "vhd", "vhdx",
        "vmdk", "vdi", "qcow", "qcow2", "squashfs", "cramfs", "ext", "ext2",
        "ext3", "ext4", "uefi", "fat", "mbr", "gpt", "flv", "swf", "udf"
    ]

    static func isArchiveName(_ name: String) -> Bool {
        let lower = name.lowercased()
        if lower.hasSuffix(".001") { return true }
        let ext = (lower as NSString).pathExtension
        if extensions.contains(ext) { return true }
        // 形如 archive.tar.gz 的双扩展名，取最后一段已覆盖
        return false
    }

    static func isArchive(_ url: URL) -> Bool {
        isArchiveName(url.lastPathComponent)
    }
}

// MARK: - 格式化

enum Fmt {
    static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static func date(_ d: Date?) -> String {
        guard let d else { return "" }
        return dateFormatter.string(from: d)
    }

    /// 与 7-Zip 状态栏一致：每三位一个空格
    static func grouped(_ value: UInt64) -> String {
        let s = String(value)
        var out = ""
        for (i, ch) in s.reversed().enumerated() {
            if i > 0 && i % 3 == 0 { out.append(" ") }
            out.append(ch)
        }
        return String(out.reversed())
    }

    static func elapsed(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - 提示框

struct DialogButton: Identifiable {
    let id = UUID()
    var title: String
    var role: ButtonRole?
    var action: () -> Void = {}

    static func ok(_ action: @escaping () -> Void = {}) -> DialogButton {
        DialogButton(title: L("确定", "OK"), role: nil, action: action)
    }

    static func cancel(_ action: @escaping () -> Void = {}) -> DialogButton {
        DialogButton(title: L("取消", "Cancel"), role: .cancel, action: action)
    }
}

struct DialogPayload: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var buttons: [DialogButton]

    static func info(_ title: String, _ message: String) -> DialogPayload {
        DialogPayload(title: title, message: message, buttons: [.ok()])
    }
}
/// 跨线程的取消标记：主线程 cancel，后台循环读，用锁保证可见性
final class CancelFlag {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock(); defer { lock.unlock() }
        cancelled = true
    }
}
