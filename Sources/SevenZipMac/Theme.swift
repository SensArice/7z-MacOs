import SwiftUI
import AppKit

/// 界面配色：统一在这里出，深浅色各一套，避免某些区域在深色模式下"糊成一片黑"。
enum Theme {
    /// 工具栏 / 地址栏 / 状态栏这类窗口"外壳"的底色
    static var chrome: Color { Color(nsColor: chromeNS) }
    /// 条目列表的底色
    static var table: Color { Color(nsColor: tableNS) }
    /// 输入框底色
    static var field: Color { Color(nsColor: .textBackgroundColor) }
    /// 分隔线颜色，深色下要比系统默认更明显一点
    static var separator: Color { Color(nsColor: separatorNS) }

    static var chromeNS: NSColor {
        NSColor(name: nil) { appearance in
            appearance.isDark
                ? NSColor(white: 0.20, alpha: 1)
                : NSColor(white: 0.96, alpha: 1)
        }
    }

    static var tableNS: NSColor { .textBackgroundColor }

    static var separatorNS: NSColor {
        NSColor(name: nil) { appearance in
            appearance.isDark
                ? NSColor(white: 1.0, alpha: 0.10)
                : NSColor(white: 0.0, alpha: 0.10)
        }
    }
}

extension NSAppearance {
    var isDark: Bool {
        bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}