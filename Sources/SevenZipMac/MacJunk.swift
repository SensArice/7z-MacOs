import Foundation

/// macOS 会往目录里塞的各种元数据垃圾，压缩时可按类型分别跳过。
enum MacJunk: String, CaseIterable, Identifiable {
    case dsStore
    case appleDoubleDir
    case appleDouble
    case spotlight
    case trashes
    case fseventsd
    case temporaryItems
    case apdisk

    var id: String { rawValue }

    /// 7-Zip 的 -xr! 匹配模式
    var pattern: String {
        switch self {
        case .dsStore: return ".DS_Store"
        case .appleDoubleDir: return "__MACOSX"
        case .appleDouble: return "._*"
        case .spotlight: return ".Spotlight-V100"
        case .trashes: return ".Trashes"
        case .fseventsd: return ".fseventsd"
        case .temporaryItems: return ".TemporaryItems"
        case .apdisk: return ".apdisk"
        }
    }

    var title: String {
        switch self {
        case .dsStore: return ".DS_Store"
        case .appleDoubleDir: return "__MACOSX"
        case .appleDouble: return L("._*（AppleDouble）", "._* (AppleDouble)")
        case .spotlight: return ".Spotlight-V100"
        case .trashes: return ".Trashes"
        case .fseventsd: return ".fseventsd"
        case .temporaryItems: return ".TemporaryItems"
        case .apdisk: return ".apdisk"
        }
    }

    var note: String {
        switch self {
        case .dsStore:
            return L("访达的文件夹显示设置，几乎每个目录都有",
                     "Finder folder view settings, present in nearly every folder")
        case .appleDoubleDir:
            return L("压缩包解压时生成的资源分支目录",
                     "Resource-fork folder created when extracting archives")
        case .appleDouble:
            return L("U 盘/网络盘上的资源分支附属文件",
                     "Resource-fork companions written to USB drives and network shares")
        case .spotlight:
            return L("Spotlight 索引数据", "Spotlight index data")
        case .trashes:
            return L("外置卷的废纸篓", "Trash folder on external volumes")
        case .fseventsd:
            return L("文件系统事件日志", "File system event log")
        case .temporaryItems:
            return L("临时交换目录", "Temporary exchange folder")
        case .apdisk:
            return L("磁盘共享缓存", "Disk sharing cache")
        }
    }

    /// 只默认勾选最常见的两项
    var isDefaultOn: Bool {
        self == .dsStore || self == .appleDoubleDir
    }

    static var defaultSelection: Set<MacJunk> {
        Set(allCases.filter(\.isDefaultOn))
    }
}