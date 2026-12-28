import Foundation

// MARK: - 弹窗模型

struct AddSheetModel: Identifiable {
    let id = UUID()
    var sources: [URL]
    var baseDir: URL
    var archive: URL
    var addingToExisting: Bool
}

struct ExtractSheetModel: Identifiable {
    let id = UUID()
    var archive: URL
    var items: [String]
    var destination: URL
    var password: String
}

struct InfoModel: Identifiable {
    let id = UUID()
    var archive: URL
    var props: [(String, String)]
    var itemCount: Int
}

struct PropertiesModel: Identifiable {
    let id = UUID()
    var entries: [Entry]
}

struct RenameModel: Identifiable {
    let id = UUID()
    var entry: Entry
}

struct CopyMoveModel: Identifiable {
    let id = UUID()
    var entries: [Entry]
    var isMove: Bool
    var archive: URL
    var currentInner: String
}

struct PasswordModel: Identifiable {
    let id = UUID()
    var archive: URL
    var retry: () -> Void
}

enum UpdateMode: String, CaseIterable, Identifiable {
    case replace
    case update

    var id: String { rawValue }
    var title: String {
        switch self {
        case .replace: return L("添加并替换文件", "Add and replace files")
        case .update: return L("更新并添加文件", "Update and add files")
        }
    }
}

enum OverwriteMode: String, CaseIterable, Identifiable {
    case overwrite
    case skip
    case renameNew
    case renameExisting

    var id: String { rawValue }
    var title: String {
        switch self {
        case .overwrite: return L("覆盖现有文件", "Overwrite existing files")
        case .skip: return L("跳过现有文件", "Skip existing files")
        case .renameNew: return L("自动重命名提取的文件", "Auto rename extracted files")
        case .renameExisting: return L("自动重命名现有文件", "Auto rename existing files")
        }
    }
    var flag: String {
        switch self {
        case .overwrite: return "-aoa"
        case .skip: return "-aos"
        case .renameNew: return "-aou"
        case .renameExisting: return "-aot"
        }
    }
}

struct AddOptions {
    var sources: [URL]
    var baseDir: URL
    var archive: URL
    var format: String
    var level: Int
    var method: String
    var dictionary: String
    var wordSize: Int
    var solid: String
    var threads: Int
    var password: String
    var encryptNames: Bool
    var updateMode: UpdateMode
    var addingToExisting: Bool
    /// 要跳过的 macOS 元数据（7-Zip 的 -xr! 模式）
    var excludes: [String] = []
}

enum Sheet: Identifiable {
    case add(AddSheetModel)
    case extract(ExtractSheetModel)
    case info(InfoModel)
    case properties(PropertiesModel)
    case options
    case task(ZipTask)
    case rename(RenameModel)
    case copyMove(CopyMoveModel)
    case password(PasswordModel)

    var id: String {
        switch self {
        case .add(let m): return "add-\(m.id.uuidString)"
        case .extract(let m): return "extract-\(m.id.uuidString)"
        case .info(let m): return "info-\(m.id.uuidString)"
        case .properties(let m): return "props-\(m.id.uuidString)"
        case .options: return "options"
        case .task(let t): return "task-\(t.id.uuidString)"
        case .rename(let m): return "rename-\(m.id.uuidString)"
        case .copyMove(let m): return "copyMove-\(m.id.uuidString)"
        case .password(let m): return "password-\(m.id.uuidString)"
        }
    }
}