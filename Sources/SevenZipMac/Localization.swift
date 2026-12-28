import Foundation

// MARK: - 语言设置

/// 界面语言。`.system` 为默认值：跟随系统首选语言（中文环境用中文，其余用英文）。
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case chinese
    case english

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L10n.followSystemLabel
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }
}

/// 极简本地化：调用点直接给出中文与英文两份文案，避免额外的字符串表与资源包。
/// 运行期切换语言只需改 `L10n.setting`，配合 `Browser.language` 触发界面重绘。
enum L10n {
    static let defaultsKey = "appLanguage"

    /// 用户设置（持久化在 UserDefaults）
    static var setting: AppLanguage {
        get {
            guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
                  let value = AppLanguage(rawValue: raw) else { return .system }
            return value
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey) }
    }

    /// 系统首选语言是否中文
    static var systemPrefersChinese: Bool {
        let code = Locale.preferredLanguages.first ?? "en"
        return code.hasPrefix("zh")
    }

    static var isEnglish: Bool {
        switch setting {
        case .english: return true
        case .chinese: return false
        case .system: return !systemPrefersChinese
        }
    }

    /// 「跟随系统」选项在菜单里显示的说明文字
    static var followSystemLabel: String {
        systemPrefersChinese ? "跟随系统（简体中文）" : "跟随系统（English）"
    }

    static var languageSectionTitle: String { isEnglish ? "Language" : "语言" }
    static var languageSectionNote: String {
        isEnglish
            ? "The interface switches immediately. The macOS menu bar keeps the system language."
            : "切换后界面立即生效；macOS 菜单栏属于系统文案，仍跟随系统语言。"
    }
}

/// 取当前语言的文案
func L(_ zh: String, _ en: String) -> String {
    L10n.isEnglish ? en : zh
}

/// 带参数的文案，例如 LF("已选择 %d 个对象", "Selected %d objects", count)
func LF(_ zh: String, _ en: String, _ args: CVarArg...) -> String {
    String(format: L10n.isEnglish ? en : zh, arguments: args)
}