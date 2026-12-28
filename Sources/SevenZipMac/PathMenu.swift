import AppKit

/// 用 AppKit 的 NSMenu 弹父级路径菜单。
/// SwiftUI 的 Menu 在 macOS 26 上，菜单内容里读 @EnvironmentObject 的数据会触发
/// AttributeGraph 偏好无限递归（HostPreferencesTransform.updateValue），导致 100% CPU，
/// 所以这里绕开 SwiftUI Menu，直接用 NSMenu 弹出。
final class MenuRelay: NSObject {
    static let shared = MenuRelay()
    private var handlers: [() -> Void] = []

    @objc private func fire(_ sender: NSMenuItem) {
        guard sender.tag >= 0, sender.tag < handlers.count else { return }
        handlers[sender.tag]()
    }

    /// 在鼠标当前位置弹出菜单；titles 为显示文本，actions 为同序回调。
    func popUp(titles: [String], actions: [() -> Void]) {
        guard !titles.isEmpty else { return }
        handlers = actions
        let menu = NSMenu()
        menu.autoenablesItems = false
        for (index, title) in titles.enumerated() {
            let item = NSMenuItem(title: title, action: #selector(fire(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.isEnabled = true
            // 路径太长时只显示末尾一段，完整路径放进 tooltip 由菜单项标题承担
            if title.count > 80 {
                item.title = "…" + String(title.suffix(78))
            }
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}