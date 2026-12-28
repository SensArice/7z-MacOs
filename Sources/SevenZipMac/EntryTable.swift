import SwiftUI
import AppKit

// MARK: - 右键菜单动作

struct MenuAction {
    var title: String
    var shortcut: String = ""
    var enabled: Bool = true
    var separator: Bool = false
    var handler: () -> Void = {}

    static let sep = MenuAction(title: "", separator: true)
}

// MARK: - 表格

struct EntryTable: NSViewRepresentable {
    var entries: [Entry]
    var visibleColumns: [Column]
    var sortColumn: Column
    var sortAscending: Bool
    var showGrid: Bool
    @Binding var selection: Set<String>
    var onOpen: (Entry) -> Void
    var onSort: (Column, Bool) -> Void
    var onMenuActions: () -> [MenuAction]
    var onDropFiles: ([URL]) -> Void
    var onGoUp: () -> Void
    var onDeleteKey: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let table = BrowserTableView()
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.rowHeight = 20
        table.intercellSpacing = NSSize(width: 4, height: 0)
        table.allowsMultipleSelection = true
        table.allowsEmptySelection = true
        table.allowsColumnReordering = false
        table.allowsColumnResizing = true
        table.allowsTypeSelect = true
        table.style = .fullWidth
        table.columnAutoresizingStyle = .noColumnAutoresizing
        table.headerView = NSTableHeaderView()
        table.backgroundColor = .textBackgroundColor
        table.gridColor = .separatorColor
        table.focusRingType = .none
        table.usesAlternatingRowBackgroundColors = false
        table.target = context.coordinator
        table.doubleAction = #selector(Coordinator.handleDoubleClick(_:))
        table.menu = NSMenu()
        table.menu?.delegate = context.coordinator
        table.registerForDraggedTypes([.fileURL])
        table.setDraggingSourceOperationMask(.copy, forLocal: false)
        table.onGoUp = { [weak coordinator = context.coordinator] in coordinator?.parent.onGoUp() }
        table.onDeleteKey = { [weak coordinator = context.coordinator] in coordinator?.parent.onDeleteKey() }
        table.onOpenKey = { [weak coordinator = context.coordinator] in coordinator?.openSelectedRow() }


        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        // 列宽已按可视宽度铺满，关掉横向滚动条避免 1~2px 溢出时的多余滚动条
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        scroll.scrollerStyle = .overlay

        context.coordinator.tableView = table
        context.coordinator.entries = entries
        // 关键：首次装载必须自己刷一次。目录读取是异步的，如果它在 NSView 建好之前
        // 就返回了，之后再进 updateNSView 时 entries 与 coordinator.entries 相等，
        // 不会触发 reloadData，于是刚打开软件时表格是空的（点一下刷新才出来）。
        table.reloadData()
        scroll.contentView.postsFrameChangedNotifications = true
        context.coordinator.observeClipResize(scroll.contentView)
        context.coordinator.apply(visibleColumns: visibleColumns, showGrid: showGrid)
        context.coordinator.debugDumpWidths("make")
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.applyTitles()
        coordinator.apply(visibleColumns: visibleColumns, showGrid: showGrid)
        if coordinator.entries != entries {
            coordinator.entries = entries
            coordinator.tableView?.reloadData()
            coordinator.fillRemainderWidth()
        }
        coordinator.applySelection(selection)
        coordinator.applySort(column: sortColumn, ascending: sortAscending)
        coordinator.fitWidthsIfNeeded()
        coordinator.fillRemainderWidth()
        coordinator.debugDumpWidths("update")
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
        var parent: EntryTable
        weak var tableView: NSTableView?
        var entries: [Entry] = []

        private var menuHandlers: [Int: () -> Void] = [:]
        private var isApplyingSelection = false
        private var didFitWidths = false
        private var lastLanguageIsEnglish = L10n.isEnglish
        private var isApplyingSort = false
        private var currentSort: (Column, Bool)?

        init(_ parent: EntryTable) {
            self.parent = parent
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            entries.count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let raw = tableColumn?.identifier.rawValue,
                  let column = Column(rawValue: raw),
                  row >= 0, row < entries.count else { return nil }
            let entry = entries[row]
            let cellID = NSUserInterfaceItemIdentifier("cell-" + raw)
            let cell: NSTableCellView
            if let reused = tableView.makeView(withIdentifier: cellID, owner: self) as? NSTableCellView {
                cell = reused
            } else {
                cell = makeCell(column: column, id: cellID)
            }
            guard let textField = cell.textField else { return cell }
            textField.stringValue = text(for: entry, column: column)
            textField.alignment = column.alignment
            cell.toolTip = entry.path

            if column == .name {
                let symbol: String
                let color: NSColor
                switch entry.kind {
                case .folder: symbol = "folder.fill"; color = .systemBlue
                case .archive: symbol = "archivebox.fill"; color = .systemOrange
                case .symlink: symbol = "link"; color = .systemTeal
                case .file: symbol = "doc.fill"; color = .secondaryLabelColor
                }
                let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                image?.isTemplate = true
                cell.imageView?.image = image
                cell.imageView?.contentTintColor = color
            }
            return cell
        }

        private func makeCell(column: Column, id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = id

            let textField = NSTextField(labelWithString: "")
            textField.translatesAutoresizingMaskIntoConstraints = false
            textField.lineBreakMode = .byTruncatingMiddle
            textField.font = (column == .size || column == .packedSize)
                ? .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
                : .systemFont(ofSize: 11.5)
            textField.alignment = column.alignment
            textField.textColor = .labelColor
            cell.addSubview(textField)
            cell.textField = textField

            if column == .name {
                let imageView = NSImageView()
                imageView.translatesAutoresizingMaskIntoConstraints = false
                imageView.imageScaling = .scaleProportionallyDown
                cell.addSubview(imageView)
                cell.imageView = imageView
                NSLayoutConstraint.activate([
                    imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                    imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                    imageView.widthAnchor.constraint(equalToConstant: 16),
                    imageView.heightAnchor.constraint(equalToConstant: 16),
                    textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 4),
                    textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
                    textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
                ])
            } else {
                NSLayoutConstraint.activate([
                    textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                    textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
                    textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
                ])
            }
            return cell
        }

        private func text(for entry: Entry, column: Column) -> String {
            switch column {
            case .name: return entry.name
            case .size: return entry.size.map(String.init) ?? ""
            case .packedSize: return entry.packedSize.map(String.init) ?? ""
            case .modified: return Fmt.date(entry.modified)
            case .created: return Fmt.date(entry.created)
            case .accessed: return Fmt.date(entry.accessed)
            case .attributes: return entry.attributes
            case .crc: return entry.crc ?? ""
            case .method: return entry.method ?? ""
            case .block: return entry.block ?? ""
            case .comment: return entry.comment ?? ""
            case .encrypted: return entry.encrypted ? "+" : ""
            }
        }

        // MARK: 选择

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isApplyingSelection, let tableView else { return }
            var ids = Set<String>()
            for row in tableView.selectedRowIndexes where row >= 0 && row < entries.count {
                ids.insert(entries[row].id)
            }
            if ids != parent.selection {
                parent.selection = ids
            }
        }

        func applySelection(_ selection: Set<String>) {
            guard let tableView else { return }
            var indexes = IndexSet()
            for (row, entry) in entries.enumerated() where selection.contains(entry.id) {
                indexes.insert(row)
            }
            if tableView.selectedRowIndexes != indexes {
                isApplyingSelection = true
                tableView.selectRowIndexes(indexes, byExtendingSelection: false)
                isApplyingSelection = false
            }
        }

        // MARK: 排序

        func applySort(column: Column, ascending: Bool) {
            guard let tableView else { return }
            if let current = currentSort, current.0 == column, current.1 == ascending { return }
            currentSort = (column, ascending)
            isApplyingSort = true
            tableView.sortDescriptors = [NSSortDescriptor(key: column.rawValue, ascending: ascending)]
            isApplyingSort = false
        }

        func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
            guard !isApplyingSort,
                  let descriptor = tableView.sortDescriptors.first,
                  let key = descriptor.key,
                  let column = Column(rawValue: key) else { return }
            currentSort = (column, descriptor.ascending)
            parent.onSort(column, descriptor.ascending)
        }

        // MARK: 显示项

        /// 语言切换后同步列头文字与默认列宽（用户手动拖过的列宽保留）
        func debugDumpWidths(_ tag: String) {
            guard ProcessInfo.processInfo.environment["SZ_DEBUG_COLUMNS"] != nil,
                  let table = tableView else { return }
            let cols = table.tableColumns.map { "\($0.identifier.rawValue)=\(Int($0.width))/\($0.isHidden ? "H" : "V")" }.joined(separator: " ")
            AppDelegate.log("[\(tag)] bounds=\(Int(table.bounds.width)) rows=\(table.numberOfRows) entries=\(entries.count) frame=\(Int(table.frame.height)) \(cols)")
        }

        /// 语言切换后同步列头文字；语言变了就按新语言的默认宽度重排一次
        func applyTitles() {
            guard let tableView else { return }
            for column in tableView.tableColumns {
                guard let model = Column(rawValue: column.identifier.rawValue) else { continue }
                if column.title != model.title {
                    column.title = model.title
                }
            }
            if didFitWidths && lastLanguageIsEnglish != L10n.isEnglish {
                resetWidths()
            }
            lastLanguageIsEnglish = L10n.isEnglish
        }

        /// 按当前语言的默认宽度重排各列，并把剩余宽度补给“名称”列，避免右侧留白
        func resetWidths() {
            guard let table = tableView, table.bounds.width > 300 else { return }
            var total: CGFloat = 0
            for column in table.tableColumns {
                guard let model = Column(rawValue: column.identifier.rawValue) else { continue }
                column.width = model.defaultWidthForLanguage
                total += column.width
            }
            if let name = table.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(Column.name.rawValue)),
               table.bounds.width > total {
                name.width += table.bounds.width - total - 2
            }
            didFitWidths = true
            lastLanguageIsEnglish = L10n.isEnglish
        }

        func fitWidthsIfNeeded() {
            guard !didFitWidths else { return }
            resetWidths()
        }

        private var clipObserver: NSObjectProtocol?

        func observeClipResize(_ clip: NSClipView) {
            clipObserver = NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: clip,
                queue: .main
            ) { [weak self] _ in
                self?.fillRemainderWidth()
            }
        }

        deinit {
            if let clipObserver { NotificationCenter.default.removeObserver(clipObserver) }
        }

        /// 窗口宽度变化后把剩余宽度补到“名称”列，让表格宽度正好等于可视宽度，
        /// 避免右侧空白与多余的横向滚动条。
        func fillRemainderWidth() {
            guard let tableView, let scroll = tableView.enclosingScrollView else { return }
            let visibleWidth = scroll.contentView.bounds.width
            guard visibleWidth > 40,
                  let name = tableView.tableColumns.first(where: { $0.identifier.rawValue == Column.name.rawValue })
            else { return }
            var spacing: CGFloat = 0
            for column in tableView.tableColumns { spacing += column.width }
            spacing = tableView.intercellSpacing.width * CGFloat(tableView.tableColumns.count)
            let others = tableView.tableColumns.reduce(CGFloat(0)) { $0 + ($1 === name ? 0 : $1.width) }
            name.width = max(160, visibleWidth - spacing - others)
            // 表格自身宽度随可视宽度收敛，避免 1~2px 溢出引发的横向滚动条
            if abs(tableView.frame.width - visibleWidth) > 0.5 {
                var frame = tableView.frame
                frame.size.width = visibleWidth
                tableView.frame = frame
            }
            tableView.needsDisplay = true
            tableView.headerView?.needsDisplay = true
        }

        func apply(visibleColumns: [Column], showGrid: Bool) {
            guard let tableView else { return }
            let desired = Column.allCases.filter { visibleColumns.contains($0) }
            let existing = tableView.tableColumns.compactMap { Column(rawValue: $0.identifier.rawValue) }
            if existing != desired {
                for column in tableView.tableColumns {
                    tableView.removeTableColumn(column)
                }
                for col in desired {
                    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(col.rawValue))
                    column.title = col.title
                    column.width = col.defaultWidthForLanguage
                    column.minWidth = 36
                    column.maxWidth = 1200
                    // 列头统一左对齐（与 Windows 资源管理器一致），单元格内容仍按列类型对齐
                    column.headerCell.alignment = .left
                    column.headerCell.lineBreakMode = .byTruncatingTail
                    column.sortDescriptorPrototype = NSSortDescriptor(key: col.rawValue, ascending: true)
                    tableView.addTableColumn(column)
                }
                didFitWidths = false
                fitWidthsIfNeeded()
            }
            let mask: NSTableView.GridLineStyle = showGrid ? [.solidHorizontalGridLineMask] : []
            if tableView.gridStyleMask != mask {
                tableView.gridStyleMask = mask
            }
        }

        // MARK: 双击 / 键盘

        @objc func handleDoubleClick(_ sender: Any?) {
            guard let tableView else { return }
            openRow(tableView.clickedRow)
        }

        func openSelectedRow() {
            guard let tableView else { return }
            openRow(tableView.selectedRow)
        }

        private func openRow(_ row: Int) {
            guard row >= 0, row < entries.count else { return }
            parent.onOpen(entries[row])
        }

        // MARK: 菜单

        func menuNeedsUpdate(_ menu: NSMenu) {
            menu.removeAllItems()
            menuHandlers.removeAll()
            var tag = 0
            for action in parent.onMenuActions() {
                if action.separator {
                    menu.addItem(.separator())
                    continue
                }
                let item = NSMenuItem(title: action.title, action: #selector(handleMenu(_:)), keyEquivalent: action.shortcut)
                item.target = self
                item.isEnabled = action.enabled
                item.tag = tag
                menuHandlers[tag] = action.handler
                menu.addItem(item)
                tag += 1
            }
        }

        @objc private func handleMenu(_ sender: NSMenuItem) {
            menuHandlers[sender.tag]?()
        }

        // MARK: 拖放

        func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
            let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
            guard info.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: options) else { return [] }
            return .copy
        }

        func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
            let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
            let objects = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) ?? []
            let urls: [URL] = objects.compactMap { object in
                if let url = object as? URL { return url }
                if let url = object as? NSURL { return url as URL }
                return nil
            }
            guard !urls.isEmpty else { return false }
            parent.onDropFiles(urls)
            return true
        }
    }
}

// MARK: - 自定义 NSTableView

final class BrowserTableView: NSTableView {
    var onGoUp: (() -> Void)?
    var onDeleteKey: (() -> Void)?
    var onOpenKey: (() -> Void)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let clicked = row(at: point)
        if clicked >= 0 {
            if !selectedRowIndexes.contains(clicked) {
                selectRowIndexes(IndexSet(integer: clicked), byExtendingSelection: false)
            }
        } else {
            deselectAll(nil)
        }
        return super.menu(for: event)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 51:          // delete / backspace
            // ⌘⌫ 删除，裸 ⌫ 与 Windows 版一致地回到上级
            if event.modifierFlags.contains(.command) {
                onDeleteKey?()
            } else {
                onGoUp?()
            }
        case 117:         // forward delete：删除
            onDeleteKey?()
        case 36, 76:      // return / enter：打开
            onOpenKey?()
        default:
            super.keyDown(with: event)
        }
    }
}