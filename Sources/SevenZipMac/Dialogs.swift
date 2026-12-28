import SwiftUI
import AppKit

// MARK: - 表单行

struct DialogRow<Content: View>: View {
    var label: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .frame(width: 92, alignment: .trailing)
            content
                .font(.system(size: 12))
        }
    }
}

struct DialogHeader: View {
    var title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}

struct DialogFooter: View {
    var confirmTitle: String = "确定"
    var confirmDisabled: Bool = false
    var onConfirm: () -> Void
    var onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            Button("取消", action: onCancel)
                .keyboardShortcut(.cancelAction)
            Button(confirmTitle, action: onConfirm)
                .keyboardShortcut(.defaultAction)
                .disabled(confirmDisabled)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

// MARK: - 添加

struct AddDialog: View {
    @EnvironmentObject var browser: Browser
    let model: AddSheetModel

    @State private var archivePath: String
    @State private var format = "7z"
    @State private var level = 5
    @State private var method = "LZMA2"
    @State private var dictionary = "16m"
    @State private var wordSize = 64
    @State private var solid = "on"
    @State private var threads: Int
    @State private var password = ""
    @State private var showPassword = false
    @State private var encryptNames = false
    @State private var updateMode: UpdateMode = .replace

    init(model: AddSheetModel) {
        self.model = model
        _archivePath = State(initialValue: model.archive.path)
        _threads = State(initialValue: max(1, ProcessInfo.processInfo.activeProcessorCount))
    }

    private var methods: [String] {
        switch format {
        case "7z": return ["LZMA2", "LZMA", "PPMd", "BZip2", "Deflate", "Copy"]
        case "zip": return ["Deflate", "Deflate64", "BZip2", "LZMA", "PPMd", "Copy"]
        case "tar": return ["Copy"]
        case "wim": return ["LZX", "XPRESS", "Copy"]
        default: return ["Copy"]
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            DialogHeader(
                title: model.addingToExisting ? "添加到压缩包" : "创建压缩包",
                subtitle: "来源：\(model.sources.count) 项 · \(model.baseDir.path)"
            )

            VStack(alignment: .leading, spacing: 10) {
                DialogRow(label: "压缩包:") {
                    HStack(spacing: 6) {
                        TextField("", text: $archivePath)
                            .textFieldStyle(.roundedBorder)
                        Button("…") { chooseArchive() }
                            .frame(width: 26)
                    }
                }

                DialogRow(label: "格式:") {
                    HStack(spacing: 8) {
                        Picker("", selection: $format) {
                            ForEach(["7z", "zip", "tar", "wim"], id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 120)
                        Spacer()
                    }
                }

                DialogRow(label: "压缩等级:") {
                    Picker("", selection: $level) {
                        Text("仅存储").tag(0)
                        Text("最快").tag(1)
                        Text("快速").tag(3)
                        Text("标准").tag(5)
                        Text("最大").tag(7)
                        Text("极限").tag(9)
                    }
                    .labelsHidden()
                    .frame(width: 160)
                }

                DialogRow(label: "压缩方法:") {
                    Picker("", selection: $method) {
                        ForEach(methods, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 160)
                }

                if format == "7z" {
                    DialogRow(label: "字典大小:") {
                        Picker("", selection: $dictionary) {
                            ForEach(["64k", "256k", "1m", "4m", "16m", "64m", "256m", "1g"], id: \.self) {
                                Text($0).tag($0)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 120)
                    }

                    DialogRow(label: "单词大小:") {
                        Picker("", selection: $wordSize) {
                            ForEach([32, 64, 128, 192, 273], id: \.self) { Text("\($0)").tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 120)
                    }

                    DialogRow(label: "固实块:") {
                        Picker("", selection: $solid) {
                            Text("开").tag("on")
                            Text("关").tag("off")
                        }
                        .labelsHidden()
                        .frame(width: 120)
                    }
                }

                DialogRow(label: "线程数:") {
                    HStack(spacing: 6) {
                        TextField("", value: $threads, formatter: NumberFormatter())
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 56)
                        Stepper("", value: $threads, in: 1...128)
                            .labelsHidden()
                        Spacer()
                    }
                }

                if model.addingToExisting {
                    DialogRow(label: "更新模式:") {
                        Picker("", selection: $updateMode) {
                            ForEach(UpdateMode.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                }

                DialogRow(label: "密码:") {
                    HStack(spacing: 10) {
                        Group {
                            if showPassword {
                                TextField("", text: $password)
                            } else {
                                SecureField("", text: $password)
                            }
                        }
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                        Toggle("显示密码", isOn: $showPassword)
                            .toggleStyle(.checkbox)
                    }
                }

                if format == "7z" {
                    DialogRow(label: "") {
                        Toggle("加密文件名", isOn: $encryptNames)
                            .toggleStyle(.checkbox)
                            .disabled(password.isEmpty)
                    }
                }

                HStack(alignment: .top, spacing: 8) {
                    Text("跳过:")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .frame(width: 92, alignment: .trailing)
                        .padding(.top, 2)
                    LazyVGrid(columns: [GridItem(.fixed(160), alignment: .leading),
                                        GridItem(.fixed(160), alignment: .leading)],
                              alignment: .leading, spacing: 5) {
                        ForEach(MacJunk.allCases) { junk in
                            Toggle(junk.title, isOn: Binding(
                                get: { browser.macJunkToSkip.contains(junk) },
                                set: { on in
                                    if on { browser.macJunkToSkip.insert(junk) }
                                    else { browser.macJunkToSkip.remove(junk) }
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .help(junk.note)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 18)

            Spacer(minLength: 14)

            DialogFooter(confirmTitle: model.addingToExisting ? "添加" : "创建") {
                submit()
            } onCancel: {
                browser.sheet = nil
            }
        }
        .frame(width: 580)
        .onChange(of: format) { newFormat in
            if !methods.contains(method) {
                method = methods.first ?? "Copy"
            }
            let ext = (archivePath as NSString).pathExtension
            if !ext.isEmpty {
                archivePath = (archivePath as NSString).deletingPathExtension + "." + newFormat
            }
            if newFormat == "tar" { level = 0 }
            if newFormat != "7z" { encryptNames = false }
        }
    }

    private func chooseArchive() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = (archivePath as NSString).lastPathComponent
        panel.directoryURL = URL(fileURLWithPath: (archivePath as NSString).deletingLastPathComponent)
        panel.canCreateDirectories = true
        panel.message = "选择压缩包保存位置"
        panel.prompt = "选择"
        if panel.runModal() == .OK, let url = panel.url {
            archivePath = url.path
        }
    }

    private func submit() {
        let archive = URL(fileURLWithPath: archivePath)
        let options = AddOptions(
            sources: model.sources,
            baseDir: model.baseDir,
            archive: archive,
            format: format,
            level: level,
            method: method,
            dictionary: dictionary,
            wordSize: wordSize,
            solid: solid,
            threads: max(1, threads),
            password: password,
            encryptNames: encryptNames,
            updateMode: updateMode,
            addingToExisting: model.addingToExisting,
            excludes: MacJunk.allCases.filter { browser.macJunkToSkip.contains($0) }.map(\.pattern)
        )
        browser.sheet = nil
        browser.performAdd(options)
    }
}

// MARK: - 提取

struct ExtractDialog: View {
    @EnvironmentObject var browser: Browser
    let model: ExtractSheetModel

    @State private var destination: String
    @State private var overwrite: OverwriteMode = .overwrite
    @State private var password: String
    @State private var eliminateDuplicate = false
    @State private var showPassword = false

    init(model: ExtractSheetModel) {
        self.model = model
        _destination = State(initialValue: model.destination.path)
        _password = State(initialValue: model.password)
    }

    private var itemDescription: String {
        model.items.isEmpty ? "全部项目" : "已选择 \(model.items.count) 个项目"
    }

    var body: some View {
        VStack(spacing: 0) {
            DialogHeader(title: "提取", subtitle: "\(model.archive.lastPathComponent) · \(itemDescription)")

            VStack(alignment: .leading, spacing: 10) {
                DialogRow(label: "解压到:") {
                    HStack(spacing: 6) {
                        TextField("", text: $destination)
                            .textFieldStyle(.roundedBorder)
                        Button("…") { chooseDestination() }
                            .frame(width: 26)
                    }
                }

                DialogRow(label: "覆盖模式:") {
                    Picker("", selection: $overwrite) {
                        ForEach(OverwriteMode.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                }

                DialogRow(label: "密码:") {
                    HStack(spacing: 10) {
                        Group {
                            if showPassword {
                                TextField("", text: $password)
                            } else {
                                SecureField("", text: $password)
                            }
                        }
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                        Toggle("显示密码", isOn: $showPassword)
                            .toggleStyle(.checkbox)
                    }
                }

                DialogRow(label: "") {
                    Toggle("消除重复的根文件夹", isOn: $eliminateDuplicate)
                        .toggleStyle(.checkbox)
                        .disabled(!model.items.isEmpty)
                }
            }
            .padding(.horizontal, 18)

            Spacer(minLength: 14)

            DialogFooter(confirmTitle: "提取") {
                let url = URL(fileURLWithPath: (destination as NSString).expandingTildeInPath)
                browser.sheet = nil
                browser.performExtract(
                    archive: model.archive,
                    items: model.items,
                    destination: url,
                    overwrite: overwrite,
                    password: password,
                    eliminateDuplicate: eliminateDuplicate
                )
            } onCancel: {
                browser.sheet = nil
            }
        }
        .frame(width: 580)
    }

    private func chooseDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "选择解压目标文件夹"
        panel.prompt = "选择"
        panel.directoryURL = URL(fileURLWithPath: (destination as NSString).expandingTildeInPath)
        if panel.runModal() == .OK, let url = panel.url {
            destination = url.path
        }
    }
}