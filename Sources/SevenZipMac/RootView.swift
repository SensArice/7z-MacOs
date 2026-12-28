import SwiftUI
import AppKit

struct RootView: View {
    @EnvironmentObject var browser: Browser
    @State private var pathText = ""

    var body: some View {
        VStack(spacing: 0) {
            toolBar
            Divider()
            addressBar
            Divider()
            EntryTable(
                entries: browser.entries,
                visibleColumns: Column.allCases.filter { browser.visibleColumns.contains($0) },
                sortColumn: browser.sortColumn,
                sortAscending: browser.sortAscending,
                showGrid: browser.showGrid,
                selection: $browser.selection,
                onOpen: { browser.open($0) },
                onSort: { browser.setSort($0, ascending: $1) },
                onMenuActions: { browser.menuActions() },
                onDropFiles: { browser.handleDrop($0) },
                onGoUp: { browser.goUp() },
                onDeleteKey: { browser.deleteSelected() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            statusBar
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 880, minHeight: 480)
        .navigationTitle(browser.windowTitle)
        .onAppear {
            AppDelegate.browser = browser
            AppDelegate.runDemoIfNeeded(browser)
            pathText = browser.displayPath
            NSApp.activate(ignoringOtherApps: true)
        }
        .onChange(of: browser.location) { _ in
            pathText = browser.displayPath
        }
        .sheet(item: $browser.sheet) { sheet in
            sheetContent(sheet)
                .background(Color(nsColor: .windowBackgroundColor))
                // 弹窗内容按语言重建，切换语言时弹窗不会被关掉
                .id(browser.language)
        }
        .alert(item: $browser.dialog) { dialog in
            makeAlert(dialog)
        }
    }

    private func makeAlert(_ dialog: DialogPayload) -> Alert {
        let primary = alertButton(dialog.buttons.first)
        if dialog.buttons.count > 1 {
            return Alert(
                title: Text(dialog.title),
                message: Text(dialog.message),
                primaryButton: primary,
                secondaryButton: alertButton(dialog.buttons[1])
            )
        }
        return Alert(
            title: Text(dialog.title),
            message: Text(dialog.message),
            dismissButton: primary
        )
    }

    // MARK: 工具栏

    private var toolBar: some View {
        HStack(spacing: 2) {
            ToolButton(icon: "arrow.up", title: L("上移", "Up"), enabled: browser.canGoUp) { browser.goUp() }
            Divider().frame(height: 28).padding(.horizontal, 6)
            ToolButton(icon: "plus.square", title: L("添加", "Add"), enabled: browser.canAdd) { browser.beginAdd() }
            ToolButton(icon: "arrow.up.doc", title: L("提取", "Extract"), enabled: browser.canExtract) { browser.beginExtract() }
            ToolButton(icon: "checkmark.seal", title: L("测试", "Test"), enabled: browser.canTest) { browser.testSelected() }
            ToolButton(icon: "doc.on.doc", title: L("复制", "Copy"), enabled: browser.canEditArchive) { browser.beginCopyMove(isMove: false) }
            ToolButton(icon: "arrow.right.square", title: L("移动", "Move"), enabled: browser.canEditArchive) { browser.beginCopyMove(isMove: true) }
            ToolButton(icon: "trash", title: L("删除", "Delete"), enabled: browser.canDelete) { browser.deleteSelected() }
            ToolButton(icon: "info.circle", title: L("信息", "Info"), enabled: browser.canInfo) { browser.showInfo() }
            Spacer(minLength: 8)
            if browser.loading {
                ProgressView().controlSize(.small).scaleEffect(0.7)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Theme.chrome)
    }

    // MARK: 地址栏

    private func popUpPathMenu() {
        let parents = Array(browser.ancestorLocations().dropFirst())
        let titles = parents.map { $0.0 }
        let actions = parents.map { item in { browser.jump(to: item.1) } }
        MenuRelay.shared.popUp(titles: titles, actions: actions)
    }

    private var addressBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "folder.fill")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            TextField(L("输入路径后回车", "Type a path and press Return"), text: $pathText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .onSubmit { browser.navigate(to: pathText) }

            Button {
                popUpPathMenu()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.secondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!browser.canGoUp)
            .help(L("上级路径", "Parent folder"))
            .overlay(alignment: .bottomTrailing) {
                MenuAnchor()
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
            }

            Button {
                browser.reload()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help(L("刷新", "Refresh"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 5).fill(Theme.field))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.separator))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.chrome)
    }

    // MARK: 状态栏

    private var statusBar: some View {
        HStack(spacing: 10) {
            Text(browser.statusText)
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            if let task = browser.currentTask, task.state == .running {
                Divider().frame(height: 12)
                Button {
                    browser.showCurrentTask()
                } label: {
                    HStack(spacing: 6) {
                        ProgressView(value: task.percent)
                            .progressViewStyle(.linear)
                            .frame(width: 90)
                        Text("\(Int(task.percent * 100))%")
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .help(L("点击查看任务进度", "Click to show task progress"))
            }

            Spacer()

            Text(browser.selectionText)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background(Theme.chrome)
    }

    // MARK: 弹窗

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .add(let model):
            AddDialog(model: model)
        case .extract(let model):
            ExtractDialog(model: model)
        case .info(let model):
            InfoView(model: model)
        case .properties(let model):
            PropertiesView(model: model)
        case .options:
            OptionsView()
        case .task(let task):
            TaskView(task: task)
        case .rename(let model):
            RenameView(model: model)
        case .copyMove(let model):
            CopyMoveView(model: model)
        case .password(let model):
            PasswordView(model: model)
        }
    }

    private func alertButton(_ button: DialogButton?) -> Alert.Button {
        guard let button else { return .default(Text(L("确定", "OK"))) }
        if button.role == .destructive {
            return .destructive(Text(button.title), action: button.action)
        }
        if button.role == .cancel {
            return .cancel(Text(button.title), action: button.action)
        }
        return .default(Text(button.title), action: button.action)
    }
}

// MARK: - 工具按钮

struct ToolButton: View {
    var icon: String
    var title: String
    var enabled: Bool
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .regular))
                    .frame(height: 18)
                Text(title)
                    .font(.system(size: 10))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(width: 52, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(hovering && enabled ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .help(title)
    }
}

// MARK: - 菜单

struct AppCommands: Commands {
    @ObservedObject var browser: Browser

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(L("关于 7-Zip Mac", "About 7-Zip Mac")) { browser.showAbout() }
        }
        CommandGroup(replacing: .newItem) {
            Button(L("打开压缩包…", "Open Archive…")) { browser.openArchivePanel() }
                .keyboardShortcut("o", modifiers: .command)
        }
        CommandGroup(after: .pasteboard) {
            Button(L("反向选择", "Invert Selection")) { browser.invertSelection() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
        }
        CommandMenu(L("操作", "Actions")) {
            Button(L("添加…", "Add…")) { browser.beginAdd() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button(L("提取…", "Extract…")) { browser.beginExtract() }
                .keyboardShortcut("e", modifiers: .command)
            Button(L("测试", "Test")) { browser.testSelected() }
                .keyboardShortcut("t", modifiers: .command)
            Divider()
            Button(L("复制到…", "Copy to…")) { browser.beginCopyMove(isMove: false) }
            Button(L("移动到…", "Move to…")) { browser.beginCopyMove(isMove: true) }
            Button(L("重命名…", "Rename…")) { browser.beginRename() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Button(L("删除", "Delete")) { browser.deleteSelected() }
                .keyboardShortcut(.delete, modifiers: .command)
        }
        CommandMenu(L("工具", "Tools")) {
            Button(L("刷新", "Refresh")) { browser.reload() }
                .keyboardShortcut("r", modifiers: .command)
            Button(L("向上", "Up One Level")) { browser.goUp() }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Divider()
            Button(L("选项…", "Options…")) { browser.showOptions() }
                .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(replacing: .help) {
            Button(L("7-Zip 网站", "7-Zip Website")) {
                if let url = URL(string: "https://www.7-zip.org") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}

// MARK: - 入口

@main
struct SevenZipMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var browser = Browser()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        Window("7-Zip", id: "main") {
            RootView()
                .environmentObject(browser)
        }
        .defaultSize(width: 1180, height: 700)
        .commands { AppCommands(browser: browser) }
    }
}