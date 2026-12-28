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
                menuActions: { browser.menuActions() },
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
            ToolButton(icon: "arrow.up", title: "上移", enabled: browser.canGoUp) { browser.goUp() }
            Divider().frame(height: 28).padding(.horizontal, 6)
            ToolButton(icon: "plus.square", title: "添加", enabled: browser.canAdd) { browser.beginAdd() }
            ToolButton(icon: "arrow.up.doc", title: "提取", enabled: browser.canExtract) { browser.beginExtract() }
            ToolButton(icon: "checkmark.seal", title: "测试", enabled: browser.canTest) { browser.testSelected() }
            ToolButton(icon: "doc.on.doc", title: "复制", enabled: browser.canEditArchive) { browser.beginCopyMove(isMove: false) }
            ToolButton(icon: "arrow.right.square", title: "移动", enabled: browser.canEditArchive) { browser.beginCopyMove(isMove: true) }
            ToolButton(icon: "trash", title: "删除", enabled: browser.canDelete) { browser.deleteSelected() }
            ToolButton(icon: "info.circle", title: "信息", enabled: browser.canInfo) { browser.showInfo() }
            Spacer(minLength: 8)
            if browser.loading {
                ProgressView().controlSize(.small).scaleEffect(0.7)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color(nsColor: .windowBackgroundColor))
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

            TextField("路径", text: $pathText)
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
            .help("上级路径")

            Button {
                browser.reload()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("刷新")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.18)))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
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
                .help("点击查看任务进度")
            }

            Spacer()

            Text(browser.selectionText)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background(Color(nsColor: .windowBackgroundColor))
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
        guard let button else { return .default(Text("确定")) }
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
            }
            .frame(width: 50, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(hovering && enabled ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hovering = $0 }
    }
}

// MARK: - 菜单

struct AppCommands: Commands {
    @ObservedObject var browser: Browser

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("关于 7-Zip Mac") { browser.showAbout() }
        }
        CommandGroup(replacing: .newItem) {
            Button("打开压缩包…") { browser.openArchivePanel() }
                .keyboardShortcut("o", modifiers: .command)
        }
        CommandGroup(after: .pasteboard) {
            Button("反向选择") { browser.invertSelection() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
        }
        CommandMenu("操作") {
            Button("添加…") { browser.beginAdd() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("提取…") { browser.beginExtract() }
                .keyboardShortcut("e", modifiers: .command)
            Button("测试") { browser.testSelected() }
                .keyboardShortcut("t", modifiers: .command)
            Divider()
            Button("复制到…") { browser.beginCopyMove(isMove: false) }
            Button("移动到…") { browser.beginCopyMove(isMove: true) }
            Button("重命名…") { browser.beginRename() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Button("删除") { browser.deleteSelected() }
                .keyboardShortcut(.delete, modifiers: .command)
        }
        CommandMenu("工具") {
            Button("刷新") { browser.reload() }
                .keyboardShortcut("r", modifiers: .command)
            Button("向上") { browser.goUp() }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Divider()
            Button("选项…") { browser.showOptions() }
                .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(replacing: .help) {
            Button("7-Zip 网站") {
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