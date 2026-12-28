import AppKit
import SwiftUI

/// 用 AppKit 的 NSMenu 弹父级路径菜单。
/// SwiftUI 的 Menu 在 macOS 26 上，菜单内容里读 @EnvironmentObject 的数据会触发
/// AttributeGraph 偏好无限递归（HostPreferencesTransform.updateValue），导致 100% CPU，
/// 所以这里绕开 SwiftUI Menu，直接用 NSMenu 弹出。
final class MenuRelay: NSObject {
    static let shared = MenuRelay()
    private var handlers: [() -> Void] = []
    /// 防止菜单还开着时被再次弹出（例如连点下拉三角），造成嵌套的模态循环。
    private var isPopping = false
    /// 菜单的锚点视图：菜单左上角贴着它出现，而不是跟着鼠标跑到别的显示器上去。
    weak var anchor: NSView?

    @objc private func fire(_ sender: NSMenuItem) {
        guard sender.tag >= 0, sender.tag < handlers.count else { return }
        handlers[sender.tag]()
    }

    /// 在锚点（没有锚点则鼠标位置）弹出菜单；titles 为显示文本，actions 为同序回调。
    func popUp(titles: [String], actions: [() -> Void]) {
        guard !titles.isEmpty, !isPopping else { return }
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
        isPopping = true
        defer {
            isPopping = false
            handlers.removeAll()
        }
        // 非活跃状态下 popUp 会把菜单吞掉且不报错，先激活自己。
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        if let view = anchor, view.window != nil {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: view)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }
}

/// 1×1 的零干扰锚点，只是为了让菜单知道该贴在哪个位置弹出。
struct MenuAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        MenuRelay.shared.anchor = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        MenuRelay.shared.anchor = nsView
    }
}