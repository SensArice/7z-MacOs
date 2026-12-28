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
        case .name: return "名称"
        case .size: return "大小"
        case .packedSize: return "压缩后大小"
        case .modified: return "修改时间"
        case .created: return "创建时间"
        case .accessed: return "访问时间"
        case .attributes: return "属性"
        case .crc: return "CRC"
        case .method: return "方法"
        case .block: return "块"
        case .comment: return "注释"
        case .encrypted: return "加密"
        }
    }

    var defaultWidth: CGFloat {
        switch self {
        case .name: return 280
        case .size: return 90
        case .packedSize: return 90
        case .modified, .created, .accessed: return 128
        case .attributes: return 120
        case .crc: return 80
        case .method: return 100
        case .block: return 46
        case .comment: return 90
        case .encrypted: return 46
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
        DialogButton(title: "确定", role: nil, action: action)
    }

    static func cancel(_ action: @escaping () -> Void = {}) -> DialogButton {
        DialogButton(title: "取消", role: .cancel, action: action)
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