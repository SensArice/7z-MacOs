import SwiftUI
import AppKit

// MARK: - 任务进度

struct TaskView: View {
    @EnvironmentObject var browser: Browser
    @ObservedObject var task: ZipTask
    @State private var showLog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(task.title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(task.stateText)
                    .font(.system(size: 11))
                    .foregroundColor(task.state == .failed ? .red : .secondary)
            }

            ProgressView(value: min(1, max(0, task.percent)))
                .progressViewStyle(.linear)

            Text(task.detail.isEmpty ? " " : task.detail)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack {
                Text("已用时间 \(Fmt.elapsed(task.elapsed))")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(Int(task.percent * 100))%")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }

            if showLog {
                ScrollView {
                    Text(task.log.isEmpty ? "（无输出）" : task.log)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 140)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
            }

            HStack(spacing: 8) {
                Button(showLog ? "隐藏详细信息" : "详细信息") {
                    showLog.toggle()
                }
                .buttonStyle(.link)

                Spacer()

                if task.state == .running {
                    Button("后台") { browser.sheet = nil }
                    Button("取消") { task.cancel() }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button("关闭") {
                        browser.sheet = nil
                        browser.currentTask = nil
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(18)
        .frame(width: 520)
    }
}

// MARK: - 压缩包信息

struct InfoView: View {
    @EnvironmentObject var browser: Browser
    let model: InfoModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DialogHeader(title: "压缩包信息", subtitle: model.archive.path)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    infoRow("项目数", "\(model.itemCount)")
                    ForEach(Array(model.props.enumerated()), id: \.offset) { item in
                        infoRow(Self.label(for: item.element.0), item.element.1)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 6)
            }
            .frame(height: 280)

            HStack {
                Spacer()
                Button("确定") { browser.sheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .frame(width: 540)
    }

    /// 7zz 的 -slt 输出是英文字段名，这里按 Windows 版 7-Zip 的中文用语显示。
    static func label(for key: String) -> String {
        switch key {
        case "Path": return "路径"
        case "Type": return "类型"
        case "Physical Size": return "物理大小"
        case "Headers Size": return "头部大小"
        case "Method": return "方法"
        case "Solid": return "固实"
        case "Blocks": return "块"
        case "Size": return "大小"
        case "Packed Size": return "压缩后大小"
        case "Modified": return "修改时间"
        case "Created": return "创建时间"
        case "Accessed": return "访问时间"
        case "Attributes": return "属性"
        case "CRC": return "CRC"
        case "Encrypted": return "加密"
        case "Comment": return "注释"
        case "Characteristics": return "特征"
        case "Version": return "版本"
        default: return key
        }
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(key)
                .frame(width: 110, alignment: .trailing)
                .foregroundColor(.secondary)
            Text(value)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11.5))
    }
}

// MARK: - 属性

struct PropertiesView: View {
    @EnvironmentObject var browser: Browser
    let model: PropertiesModel

    private var first: Entry? { model.entries.first }

    private func kindText(_ entry: Entry) -> String {
        switch entry.kind {
        case .folder: return "文件夹"
        case .archive: return "压缩包"
        case .symlink: return "符号链接"
        case .file: return "文件"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DialogHeader(
                title: "属性",
                subtitle: model.entries.count > 1 ? "已选择 \(model.entries.count) 个项目，显示第一个" : first?.name
            )

            if let entry = first {
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        row("名称", entry.name)
                        row("位置", entry.path)
                        row("类型", kindText(entry))
                        row("大小", entry.size.map { "\(Fmt.grouped($0)) 字节" } ?? "")
                        row("压缩后大小", entry.packedSize.map { "\(Fmt.grouped($0)) 字节" } ?? "")
                        row("修改时间", Fmt.date(entry.modified))
                        row("创建时间", Fmt.date(entry.created))
                        row("访问时间", Fmt.date(entry.accessed))
                        row("属性", entry.attributes)
                        row("CRC", entry.crc ?? "")
                        row("方法", entry.method ?? "")
                        row("块", entry.block ?? "")
                        row("加密", entry.encrypted ? "是" : "否")
                        row("注释", entry.comment ?? "")
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)
                }
                .frame(height: 300)
            }

            HStack {
                Spacer()
                Button("确定") { browser.sheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .frame(width: 540)
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(key)
                .frame(width: 92, alignment: .trailing)
                .foregroundColor(.secondary)
            Text(value.isEmpty ? "—" : value)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11.5))
    }
}

// MARK: - 选项

struct OptionsView: View {
    @EnvironmentObject var browser: Browser

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("选项")
                .font(.system(size: 13, weight: .semibold))

            GroupBox("界面") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("显示网格线", isOn: $browser.showGrid)
                        .toggleStyle(.checkbox)
                    Toggle("删除时确认", isOn: $browser.confirmDelete)
                        .toggleStyle(.checkbox)
                    Text("提示：按 Backspace 返回上级，按 Return 打开选中项。")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }

            GroupBox("压缩时默认跳过") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("每项单独生效，勾选结果会记住；默认只勾最常见的两项。")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    ForEach(MacJunk.allCases) { junk in
                        Toggle(isOn: Binding(
                            get: { browser.macJunkToSkip.contains(junk) },
                            set: { on in
                                if on { browser.macJunkToSkip.insert(junk) }
                                else { browser.macJunkToSkip.remove(junk) }
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(junk.title)
                                Text(junk.note)
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }

            GroupBox("显示的列") {
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) {
                    ForEach(Column.allCases) { column in
                        Toggle(column.title, isOn: columnBinding(column))
                            .toggleStyle(.checkbox)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }

            GroupBox("临时文件") {
                HStack {
                    Text(Browser.tempRoot().path)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("打开") {
                        NSWorkspace.shared.open(Browser.tempRoot())
                    }
                }
                .padding(6)
            }

            HStack {
                Text("7-Zip 26.06 内核 · SwiftUI 界面")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Button("确定") { browser.sheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 540)
    }

    private func columnBinding(_ column: Column) -> Binding<Bool> {
        Binding(
            get: { browser.visibleColumns.contains(column) },
            set: { isOn in
                if isOn {
                    browser.visibleColumns.insert(column)
                } else if browser.visibleColumns.count > 1 {
                    browser.visibleColumns.remove(column)
                }
            }
        )
    }
}

// MARK: - 重命名

struct RenameView: View {
    @EnvironmentObject var browser: Browser
    let model: RenameModel

    @State private var name: String
    @FocusState private var focused: Bool

    init(model: RenameModel) {
        self.model = model
        _name = State(initialValue: model.entry.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("重命名")
                .font(.system(size: 13, weight: .semibold))
            TextField("新名称", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { submit() }
            HStack {
                Spacer()
                Button("取消") { browser.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button("确定") { submit() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 420)
        .onAppear { focused = true }
    }

    private func submit() {
        let entry = model.entry
        browser.sheet = nil
        browser.performRename(entry, to: name)
    }
}

// MARK: - 压缩包内复制 / 移动

struct CopyMoveView: View {
    @EnvironmentObject var browser: Browser
    let model: CopyMoveModel

    @State private var destination: String

    init(model: CopyMoveModel) {
        self.model = model
        _destination = State(initialValue: model.currentInner)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.isMove ? "移动到压缩包内的文件夹" : "复制到压缩包内的文件夹")
                .font(.system(size: 13, weight: .semibold))
            Text("目标文件夹（留空表示根目录）：")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            TextField("", text: $destination)
                .textFieldStyle(.roundedBorder)
            Text("将把所选项目解包到临时目录，写入新位置后重新打包；大压缩包会较慢。")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            HStack {
                Spacer()
                Button("取消") { browser.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button(model.isMove ? "移动" : "复制") {
                    let model = self.model
                    let target = destination.trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    browser.sheet = nil
                    browser.performCopyMove(model, destination: target)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 460)
    }
}

// MARK: - 密码

struct PasswordView: View {
    @EnvironmentObject var browser: Browser
    let model: PasswordModel

    @State private var password = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("输入密码")
                .font(.system(size: 13, weight: .semibold))
            Text(model.archive.lastPathComponent)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            SecureField("密码", text: $password)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { submit() }
            HStack {
                Spacer()
                Button("取消") { browser.cancelPassword(model) }
                    .keyboardShortcut(.cancelAction)
                Button("确定") { submit() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 420)
        .onAppear { focused = true }
    }

    private func submit() {
        guard !password.isEmpty else { return }
        browser.setPassword(password, for: model.archive)
        browser.sheet = nil
        model.retry()
    }
}