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
                Text(LF("已用时间 %@", "Elapsed %@", Fmt.elapsed(task.elapsed) as NSString))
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
                    Text(task.log.isEmpty ? L("（无输出）", "(no output)") : task.log)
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
                Button(showLog ? L("隐藏详细信息", "Hide details") : L("详细信息", "Details")) {
                    showLog.toggle()
                }
                .buttonStyle(.link)

                Spacer()

                if task.state == .running {
                    Button(L("后台", "Background")) { browser.sheet = nil }
                    Button(L("取消", "Cancel")) { task.cancel() }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button(L("关闭", "Close")) {
                        browser.sheet = nil
                        browser.currentTask = nil
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(18)
        .frame(width: 540)
    }
}

// MARK: - 压缩包信息

struct InfoView: View {
    @EnvironmentObject var browser: Browser
    let model: InfoModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DialogHeader(title: L("压缩包信息", "Archive Information"), subtitle: model.archive.path)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    infoRow(L("项目数", "Items"), "\(model.itemCount)")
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
                Button(L("确定", "OK")) { browser.sheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .frame(width: L10n.isEnglish ? 620 : 540)
    }

    /// 7zz 的 -slt 输出是英文字段名，这里按 Windows 版 7-Zip 的用语显示。
    static func label(for key: String) -> String {
        switch key {
        case "Path": return L("路径", "Path")
        case "Type": return L("类型", "Type")
        case "Physical Size": return L("物理大小", "Physical Size")
        case "Headers Size": return L("头部大小", "Headers Size")
        case "Method": return L("方法", "Method")
        case "Solid": return L("固实", "Solid")
        case "Blocks": return L("块", "Blocks")
        case "Size": return L("大小", "Size")
        case "Packed Size": return L("压缩后大小", "Packed Size")
        case "Modified": return L("修改时间", "Modified")
        case "Created": return L("创建时间", "Created")
        case "Accessed": return L("访问时间", "Accessed")
        case "Attributes": return L("属性", "Attributes")
        case "CRC": return "CRC"
        case "Encrypted": return L("加密", "Encrypted")
        case "Comment": return L("注释", "Comment")
        case "Characteristics": return L("特征", "Characteristics")
        case "Version": return L("版本", "Version")
        default: return key
        }
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(key)
                .frame(width: L10n.isEnglish ? 130 : 110, alignment: .trailing)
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
        case .folder: return L("文件夹", "Folder")
        case .archive: return L("压缩包", "Archive")
        case .symlink: return L("符号链接", "Symbolic link")
        case .file: return L("文件", "File")
        }
    }

    private var byteUnit: String { L("字节", "bytes") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DialogHeader(
                title: L("属性", "Properties"),
                subtitle: model.entries.count > 1
                    ? LF("已选择 %d 个项目，显示第一个", "%d items selected, showing the first", model.entries.count)
                    : first?.name
            )

            if let entry = first {
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        row(L("名称", "Name"), entry.name)
                        row(L("位置", "Location"), entry.path)
                        row(L("类型", "Type"), kindText(entry))
                        row(L("大小", "Size"), entry.size.map { "\(Fmt.grouped($0)) \(byteUnit)" } ?? "")
                        row(L("压缩后大小", "Packed size"), entry.packedSize.map { "\(Fmt.grouped($0)) \(byteUnit)" } ?? "")
                        row(L("修改时间", "Modified"), Fmt.date(entry.modified))
                        row(L("创建时间", "Created"), Fmt.date(entry.created))
                        row(L("访问时间", "Accessed"), Fmt.date(entry.accessed))
                        row(L("属性", "Attributes"), entry.attributes)
                        row("CRC", entry.crc ?? "")
                        row(L("方法", "Method"), entry.method ?? "")
                        row(L("块", "Block"), entry.block ?? "")
                        row(L("加密", "Encrypted"), entry.encrypted ? L("是", "Yes") : L("否", "No"))
                        row(L("注释", "Comment"), entry.comment ?? "")
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)
                }
                .frame(height: 300)
            }

            HStack {
                Spacer()
                Button(L("确定", "OK")) { browser.sheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .frame(width: L10n.isEnglish ? 620 : 540)
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(key)
                .frame(width: L10n.isEnglish ? 116 : 92, alignment: .trailing)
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
        VStack(spacing: 0) {
            Text(L("选项", "Options"))
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 8)

            TabView {
                generalTab
                    .tabItem { Text(L("常规", "General")) }
                skipTab
                    .tabItem { Text(L("跳过", "Skip")) }
                columnTab
                    .tabItem { Text(L("列", "Columns")) }
                aboutTab
                    .tabItem { Text(L("关于", "About")) }
            }
            .padding(.horizontal, 14)

            HStack {
                Spacer()
                Button(L("确定", "OK")) { browser.sheet = nil }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: L10n.isEnglish ? 620 : 560, height: 430)
    }

    // MARK: 常规

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.languageSectionTitle)
                .font(.system(size: 12, weight: .semibold))
            VStack(alignment: .leading, spacing: 6) {
                Picker("", selection: $browser.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                Text(L10n.languageSectionNote)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            Text(L("界面", "Interface"))
                .font(.system(size: 12, weight: .semibold))
            VStack(alignment: .leading, spacing: 6) {
                Toggle(L("显示网格线", "Show grid lines"), isOn: $browser.showGrid)
                    .toggleStyle(.checkbox)
                Toggle(L("删除时确认", "Confirm before deleting"), isOn: $browser.confirmDelete)
                    .toggleStyle(.checkbox)
                Text(L("提示：按 Backspace 返回上级，Return 打开选中项，⌘⌫ 删除。",
                       "Tip: Backspace goes up, Return opens the selection, ⌘⌫ deletes."))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 跳过

    private var skipTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("每项单独生效，勾选结果会记住；默认只勾最常见的两项。",
                   "Each item is independent and remembered; only the two most common are on by default."))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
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
            }
        }
        .padding(14)
    }

    // MARK: 列

    private var columnTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("至少保留一列。", "At least one column must stay visible."))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                GridItem(.flexible(), alignment: .leading)],
                      alignment: .leading, spacing: 8) {
                ForEach(Column.allCases) { column in
                    Toggle(column.title, isOn: columnBinding(column))
                        .toggleStyle(.checkbox)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 关于

    private var aboutTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("7-Zip Mac 1.0", "7-Zip Mac 1.0"))
                .font(.system(size: 12, weight: .semibold))
            Text(L("内核：7-Zip 26.06（7zz）\n界面：SwiftUI",
                   "Engine: 7-Zip 26.06 (7zz)\nInterface: SwiftUI"))
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            Divider()

            Text(L("临时文件", "Temporary files"))
                .font(.system(size: 12, weight: .semibold))
            HStack {
                Text(Browser.tempRoot().path)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button(L("打开", "Open")) {
                    NSWorkspace.shared.open(Browser.tempRoot())
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private var canSubmit: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != model.entry.name && !trimmed.contains("/")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("重命名", "Rename"))
                .font(.system(size: 13, weight: .semibold))
            TextField(L("新名称", "New name"), text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { submit() }
            if name.trimmingCharacters(in: .whitespacesAndNewlines).contains("/") {
                Text(L("名称不能包含 “/”。", "The name cannot contain “/”."))
                    .font(.system(size: 11))
                    .foregroundColor(.red)
            }
            HStack {
                Spacer()
                Button(L("取消", "Cancel")) { browser.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button(L("确定", "OK")) { submit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit)
            }
        }
        .padding(18)
        .frame(width: 440)
        .onAppear { focused = true }
    }

    private func submit() {
        guard canSubmit else { return }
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
            Text(model.isMove
                 ? L("移动到压缩包内的文件夹", "Move to a folder inside the archive")
                 : L("复制到压缩包内的文件夹", "Copy to a folder inside the archive"))
                .font(.system(size: 13, weight: .semibold))
            Text(L("目标文件夹（留空表示根目录）：", "Target folder (leave empty for the archive root):"))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            TextField("", text: $destination)
                .textFieldStyle(.roundedBorder)
            Text(L("将把所选项目解包到临时目录，写入新位置后重新打包；大压缩包会较慢。",
                   "The selection is extracted to a temporary folder, written to the new location and re-packed; large archives take longer."))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            HStack {
                Spacer()
                Button(L("取消", "Cancel")) { browser.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                Button(model.isMove ? L("移动", "Move") : L("复制", "Copy")) {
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
        .frame(width: 480)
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
            Text(L("输入密码", "Enter Password"))
                .font(.system(size: 13, weight: .semibold))
            Text(model.archive.lastPathComponent)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            SecureField(L("密码", "Password"), text: $password)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { submit() }
            HStack {
                Spacer()
                Button(L("取消", "Cancel")) { browser.cancelPassword(model) }
                    .keyboardShortcut(.cancelAction)
                Button(L("确定", "OK")) { submit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(password.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 440)
        .onAppear { focused = true }
    }

    private func submit() {
        guard !password.isEmpty else { return }
        browser.setPassword(password, for: model.archive)
        browser.sheet = nil
        model.retry()
    }
}