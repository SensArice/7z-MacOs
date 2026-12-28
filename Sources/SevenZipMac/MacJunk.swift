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
        case .appleDouble: return "._*（AppleDouble）"
        case .spotlight: return ".Spotlight-V100"
        case .trashes: return ".Trashes"
        case .fseventsd: return ".fseventsd"
        case .temporaryItems: return ".TemporaryItems"
        case .apdisk: return ".apdisk"
        }
    }

    var note: String {
        switch self {
        case .dsStore: return "访达的文件夹显示设置，几乎每个目录都有"
        case .appleDoubleDir: return "压缩包解压时生成的资源分支目录"
        case .appleDouble: return "U 盘/网络盘上的资源分支附属文件"
        case .spotlight: return "Spotlight 索引数据"
        case .trashes: return "外置卷的废纸篓"
        case .fseventsd: return "文件系统事件日志"
        case .temporaryItems: return "临时交换目录"
        case .apdisk: return "磁盘共享缓存"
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