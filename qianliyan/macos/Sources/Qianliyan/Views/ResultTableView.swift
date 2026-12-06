import SwiftUI
import AppKit

struct ResultTableView: View {
    @Bindable var viewModel: DBViewModel
    @State private var customColumnWidths: [Int: CGFloat] = [:]
    @State private var pendingDeleteRow: Int? = nil
    @FocusState private var isFilterFocused: Bool
    @FocusState private var isTableFocused: Bool

    private func getColumnWidth(index: Int, result: QueryResultData, zoom: CGFloat, extraPerCol: CGFloat) -> CGFloat {
        if let custom = customColumnWidths[index] {
            return custom
        }
        return baseColumnWidth(for: index, in: result) * zoom + extraPerCol
    }

    var body: some View {
        let tab = viewModel.activeTab
        let zoom = CGFloat(viewModel.tableZoomLevel)
        let visibleIndices = tab.filteredAndSortedRowIndices

        VStack(spacing: 0) {
            if let error = tab.errorMessage {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                        .font(.title2)
                    Text("Error")
                        .font(.headline)
                    Text(error)
                        .font(.callout.monospaced())
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.controlBackgroundColor))
            } else if let result = tab.result {
                if result.columns.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "checkmark.circle")
                            .foregroundColor(.green)
                            .font(.title2)
                        Text("Statement executed successfully.")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let colCount = result.columns.count
                    let rowCount = visibleIndices.count
                    let indexColWidth = max(42, 48 * zoom)
                    let isEditable = viewModel.editableTable(for: tab) != nil

                    if tab.showFilterBar {
                        HStack(spacing: 8) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .foregroundColor(.secondary)
                                .font(.caption)

                            TextField("Filter loaded rows...", text: Binding(
                                get: { tab.filterText },
                                set: { tab.filterText = $0 }
                            ))
                            .textFieldStyle(.plain)
                            .font(.caption)
                            .focused($isFilterFocused)
                            .onExitCommand {
                                if !tab.filterText.isEmpty {
                                    tab.filterText = ""
                                } else {
                                    tab.showFilterBar = false
                                }
                            }

                            if !tab.filterText.isEmpty {
                                Text("\(rowCount) / \(result.rowCount)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(.secondary)

                                Button(action: { tab.filterText = "" }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }

                            Button(action: {
                                tab.filterText = ""
                                tab.showFilterBar = false
                            }) {
                                Text("Done")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(NSColor.controlBackgroundColor))
                        .onAppear { isFilterFocused = true }

                        Divider()
                    }

                    GeometryReader { geo in
                        // Available width for data columns
                        let availableWidth = max(0, geo.size.width - indexColWidth - 16)
                        let totalBaseWidth = (0..<colCount).reduce(CGFloat(0)) {
                            $0 + baseColumnWidth(for: $1, in: result) * zoom
                        }
                        // Auto-fill extra space across all columns if window is wider than content
                        let extraPerCol: CGFloat = (colCount > 0 && availableWidth > totalBaseWidth)
                            ? (availableWidth - totalBaseWidth) / CGFloat(colCount)
                            : 0

                        ScrollView([.horizontal, .vertical]) {
                            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                                Section {
                                    ForEach(0..<rowCount, id: \.self) { r in
                                        let sortedIdx = visibleIndices[r]
                                        let isSelectedRow = tab.selectedOriginalRow == sortedIdx
                                        HStack(spacing: 0) {
                                            // Row Index
                                            Text("\(r + 1)")
                                                .font(.system(size: 11 * zoom, design: .monospaced))
                                                .foregroundColor(isSelectedRow ? .accentColor : .secondary)
                                                .frame(width: indexColWidth, alignment: .trailing)
                                                .padding(.trailing, 8)

                                            Divider().frame(height: 24 * zoom)

                                            // Row Cells (single click select, double click copy, Space to inspect)
                                            ForEach(0..<colCount, id: \.self) { c in
                                                let cell = result[sortedIdx, c]
                                                let cellW = getColumnWidth(index: c, result: result, zoom: zoom, extraPerCol: extraPerCol)
                                                let isSelectedCell = isSelectedRow && tab.selectedColIndex == c

                                                cellView(for: cell, zoom: zoom)
                                                    .frame(width: cellW, alignment: .leading)
                                                    .padding(.horizontal, 8 * zoom)
                                                    .padding(.vertical, 2)
                                                    .background(
                                                        isSelectedCell
                                                            ? RoundedRectangle(cornerRadius: 3).stroke(Color.accentColor, lineWidth: 1.5)
                                                            : nil
                                                    )
                                                    .contentShape(Rectangle())
                                                    .onTapGesture(count: 2) {
                                                        tab.selectedOriginalRow = sortedIdx
                                                        tab.selectedColIndex = c
                                                        isTableFocused = true
                                                        let text = cell.copyText
                                                        copyToClipboard(text)
                                                        tab.statusMessage = "Copied '\(text.prefix(30))' to clipboard"
                                                    }
                                                    .onTapGesture(count: 1) {
                                                        tab.selectedOriginalRow = sortedIdx
                                                        tab.selectedColIndex = c
                                                        isTableFocused = true
                                                    }
                                                    .help("Click to select (Space to inspect) · Double-click to copy")

                                                Divider().frame(height: 24 * zoom)
                                            }
                                        }
                                        .padding(.vertical, 4 * zoom)
                                        .background(
                                            isSelectedRow
                                                ? Color.accentColor.opacity(0.08)
                                                : (r % 2 == 1 ? Color.secondary.opacity(0.04) : Color.clear)
                                        )
                                        .contextMenu {
                                            let targetCol = (isSelectedRow ? tab.selectedColIndex : nil) ?? 0
                                            if targetCol < colCount {
                                                Button("Inspect '\(result.columns[targetCol].name)'...") {
                                                    tab.selectedOriginalRow = sortedIdx
                                                    tab.selectedColIndex = targetCol
                                                    viewModel.inspectCell(tab: tab, originalRow: sortedIdx, columnIndex: targetCol)
                                                }
                                                if isEditable {
                                                    Button("Edit '\(result.columns[targetCol].name)'...") {
                                                        tab.selectedOriginalRow = sortedIdx
                                                        tab.selectedColIndex = targetCol
                                                        viewModel.inspectCell(tab: tab, originalRow: sortedIdx, columnIndex: targetCol, startInEditMode: true)
                                                    }
                                                }
                                                Divider()
                                            }
                                            Button("Copy Row as JSON") {
                                                copyRowAsJSON(Array(result.row(at: sortedIdx)), columns: result.columns)
                                                tab.statusMessage = "Copied row as JSON"
                                            }
                                            Button("Copy Row as CSV") {
                                                copyRowAsCSV(Array(result.row(at: sortedIdx)))
                                                tab.statusMessage = "Copied row as CSV"
                                            }
                                            Button("Copy Row as INSERT SQL") {
                                                copyRowAsInsertSQL(Array(result.row(at: sortedIdx)), columns: result.columns, tableName: tab.tableName)
                                                tab.statusMessage = "Copied row as INSERT SQL"
                                            }
                                            if isEditable {
                                                Divider()
                                                Button("Delete Row...", role: .destructive) {
                                                    pendingDeleteRow = sortedIdx
                                                }
                                            }
                                        }

                                        Divider()
                                    }
                                } header: {
                                    // Pinned Header
                                    HStack(spacing: 0) {
                                        Text("#")
                                            .font(.system(size: 12 * zoom, weight: .bold))
                                            .foregroundColor(.secondary)
                                            .frame(width: indexColWidth, alignment: .trailing)
                                            .padding(.trailing, 8)

                                        Divider().frame(height: 28 * zoom)

                                        ForEach(0..<colCount, id: \.self) { c in
                                            let col = result.columns[c]
                                            let colW = getColumnWidth(index: c, result: result, zoom: zoom, extraPerCol: extraPerCol)

                                            HStack(spacing: 4) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(col.name)
                                                        .font(.system(size: 12 * zoom, weight: .bold))
                                                        .lineLimit(1)
                                                    Text(col.type.isEmpty ? "ANY" : col.type)
                                                        .font(.system(size: max(8, 9 * zoom), weight: .regular, design: .monospaced))
                                                        .foregroundColor(.secondary)
                                                }
                                                Spacer()
                                                if tab.sortColumnIndex == c {
                                                    Image(systemName: tab.sortAscending ? "chevron.up" : "chevron.down")
                                                        .font(.system(size: 10 * zoom, weight: .bold))
                                                        .foregroundColor(.accentColor)
                                                }
                                            }
                                            .frame(width: colW, alignment: .leading)
                                            .padding(.horizontal, 8 * zoom)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                tab.toggleSort(column: c)
                                            }
                                            .contextMenu {
                                                Button("Copy Column Name") {
                                                    copyToClipboard(col.name)
                                                }
                                                Button(tab.sortColumnIndex == c && tab.sortAscending ? "Sort Descending" : "Sort Ascending") {
                                                    tab.toggleSort(column: c)
                                                }
                                                if tab.sortColumnIndex == c {
                                                    Button("Clear Sort") {
                                                        tab.sortColumnIndex = nil
                                                    }
                                                }
                                                Divider()
                                                Button("Reset Column Width") {
                                                    customColumnWidths.removeValue(forKey: c)
                                                }
                                            }

                                            // Drag handle for column width resizing (double-click to auto-fit)
                                            Rectangle()
                                                .fill(Color.secondary.opacity(0.2))
                                                .frame(width: 4, height: 28 * zoom)
                                                .contentShape(Rectangle())
                                                .onTapGesture(count: 2) {
                                                    autoFitColumn(index: c, result: result, zoom: zoom)
                                                }
                                                .gesture(
                                                    DragGesture()
                                                        .onChanged { value in
                                                            let currentW = getColumnWidth(index: c, result: result, zoom: zoom, extraPerCol: extraPerCol)
                                                            customColumnWidths[c] = max(50, currentW + value.translation.width)
                                                        }
                                                )
                                                .help("Drag to resize · Double-click to auto-fit")
                                        }
                                    }
                                    .padding(.vertical, 4 * zoom)
                                    .background(Color(NSColor.windowBackgroundColor))
                                    .overlay(Divider(), alignment: .bottom)
                                }
                            }
                            .frame(minWidth: geo.size.width, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .focusable()
                    .focused($isTableFocused)
                    .focusEffectDisabled()
                    .onKeyPress(.upArrow) {
                        moveSelection(rowDelta: -1, colDelta: 0, visibleIndices: visibleIndices, colCount: colCount)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        moveSelection(rowDelta: 1, colDelta: 0, visibleIndices: visibleIndices, colCount: colCount)
                        return .handled
                    }
                    .onKeyPress(.leftArrow) {
                        moveSelection(rowDelta: 0, colDelta: -1, visibleIndices: visibleIndices, colCount: colCount)
                        return .handled
                    }
                    .onKeyPress(.rightArrow) {
                        moveSelection(rowDelta: 0, colDelta: 1, visibleIndices: visibleIndices, colCount: colCount)
                        return .handled
                    }
                    .onKeyPress(.space) {
                        if tab.selectedOriginalRow != nil, tab.selectedColIndex != nil {
                            viewModel.inspectSelectedCell()
                            return .handled
                        }
                        return .ignored
                    }
                    .onKeyPress(characters: CharacterSet(charactersIn: "cC")) { press in
                        if press.modifiers.contains(.command),
                           let r = tab.selectedOriginalRow,
                           let c = tab.selectedColIndex,
                           r < result.rowCount, c < result.columnCount {
                            let text = result[r, c].copyText
                            copyToClipboard(text)
                            tab.statusMessage = "Copied '\(text.prefix(30))' to clipboard"
                            return .handled
                        }
                        return .ignored
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "tablecells.badge.ellipsis")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text("No Query Results")
                        .font(.title3)
                        .foregroundColor(.secondary)
                    Text("Select a table on the left or write a custom SQL query and click Run.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.controlBackgroundColor))
            }

            Divider()

            // Bottom Pagination & Status Bar
            HStack(spacing: 12) {
                if viewModel.isReadOnly {
                    HStack(spacing: 3) {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                        Text("RO")
                            .font(.caption2.bold())
                    }
                    .foregroundColor(.orange)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.15))
                    .cornerRadius(4)
                    .help("Read-Only Mode is active")
                }

                // Status message
                if let status = tab.statusMessage {
                    let isExpired = status.contains("Cursor expired")
                    let isError = status.contains("error") || status.contains("Failed") || status.contains("Error")
                    HStack(spacing: 6) {
                        if isExpired || isError {
                            Image(systemName: isExpired ? "exclamationmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(.red)
                                .font(.caption)
                        }
                        Text(status)
                            .font(.caption.monospaced())
                            .foregroundColor((isExpired || isError) ? .red : .secondary)

                        if isExpired {
                            Button("Re-run") {
                                viewModel.executeQuery()
                            }
                            .buttonStyle(.link)
                            .font(.caption.bold())
                        }
                    }
                }

                Spacer()

                // Result Stream & Fetch More Controls
                if let res = tab.result, !res.columns.isEmpty {
                    HStack(spacing: 8) {
                        let visibleCount = visibleIndices.count
                        let isFiltered = !tab.filterText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        Text(isFiltered ? "\(visibleCount) / \(res.rowCount) row(s)" : "\(res.rowCount) row(s)")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)

                        Button(action: {
                            tab.showFilterBar.toggle()
                            if !tab.showFilterBar {
                                tab.filterText = ""
                            }
                        }) {
                            Image(systemName: tab.showFilterBar ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                                .font(.caption)
                                .foregroundColor(tab.showFilterBar ? .accentColor : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Filter Results (⌘F)")

                        if tab.selectedOriginalRow != nil && tab.selectedColIndex != nil {
                            Button(action: { viewModel.inspectSelectedCell() }) {
                                Image(systemName: "eye")
                                    .font(.caption)
                                    .foregroundColor(.accentColor)
                            }
                            .buttonStyle(.plain)
                            .help("Inspect Selected Cell (Space)")
                        }

                        if res.hasMore {
                            Button(action: { viewModel.fetchMore() }) {
                                HStack(spacing: 4) {
                                    if tab.isFetchingMore {
                                        ProgressView()
                                            .controlSize(.mini)
                                    } else {
                                        Image(systemName: "arrow.down.circle")
                                    }
                                    Text("Fetch Next \(tab.pageSize)")
                                }
                            }
                            .disabled(tab.isFetchingMore || tab.isExecuting)
                            .controlSize(.small)
                        }

                        Menu {
                            ForEach([100, 200, 500, 1000], id: \.self) { size in
                                Button(action: { viewModel.updateBatchSize(size) }) {
                                    HStack {
                                        Text("\(size) per batch")
                                        if tab.pageSize == size {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Text("\(tab.pageSize)/batch")
                                .font(.caption2)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }

                    Divider().frame(height: 16)

                    // Zoom Controls ([-] 100% [+])
                    HStack(spacing: 3) {
                        Button(action: { viewModel.zoomOut() }) {
                            Image(systemName: "minus")
                                .font(.caption2)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.tableZoomLevel <= 0.8)

                        Button(action: { viewModel.resetZoom() }) {
                            Text("\(Int((viewModel.tableZoomLevel * 100).rounded()))%")
                                .font(.caption2.monospacedDigit())
                        }
                        .buttonStyle(.plain)
                        .help("Click to reset zoom to 100%")

                        Button(action: { viewModel.zoomIn() }) {
                            Image(systemName: "plus")
                                .font(.caption2)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.tableZoomLevel >= 1.6)
                    }
                    .padding(.horizontal, 4)

                    Divider().frame(height: 16)

                    // Export Menu
                    Menu {
                        Button(action: exportCSV) {
                            Label("Export to CSV...", systemImage: "tablecells")
                        }
                        Button(action: exportJSON) {
                            Label("Export to JSON...", systemImage: "curlybraces")
                        }
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                            .font(.caption)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    Divider().frame(height: 16)

                    // Maximize / Restore Button
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.isTableMaximized.toggle()
                        }
                    }) {
                        Image(systemName: viewModel.isTableMaximized ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .help(viewModel.isTableMaximized ? "Restore Layout" : "Maximize Table")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert("Delete Row?", isPresented: Binding(
            get: { pendingDeleteRow != nil },
            set: { if !$0 { pendingDeleteRow = nil } }
        )) {
            Button("Cancel", role: .cancel) {
                pendingDeleteRow = nil
            }
            Button("Delete", role: .destructive) {
                if let row = pendingDeleteRow {
                    viewModel.deleteRow(tab: viewModel.activeTab, originalRow: row)
                    pendingDeleteRow = nil
                }
            }
        } message: {
            Text("This will permanently execute a DELETE statement on '\(viewModel.activeTab.tableName ?? "table")' using its primary key.")
        }
    }

    private func moveSelection(rowDelta: Int, colDelta: Int, visibleIndices: [Int], colCount: Int) {
        let tab = viewModel.activeTab
        guard !visibleIndices.isEmpty, colCount > 0 else { return }

        let currentPos: Int
        if let origRow = tab.selectedOriginalRow, let idx = visibleIndices.firstIndex(of: origRow) {
            currentPos = idx
        } else {
            currentPos = 0
        }
        let currentCol = tab.selectedColIndex ?? 0

        let nextPos = max(0, min(visibleIndices.count - 1, currentPos + rowDelta))
        let nextCol = max(0, min(colCount - 1, currentCol + colDelta))

        tab.selectedOriginalRow = visibleIndices[nextPos]
        tab.selectedColIndex = nextCol
    }

    private func autoFitColumn(index colIndex: Int, result: QueryResultData, zoom: CGFloat) {
        let headerChars = max(result.columns[colIndex].name.count, result.columns[colIndex].type.count)
        var maxChars = headerChars
        let sampleRows = min(result.rowCount, 100)
        for r in 0..<sampleRows {
            let cell = result[r, colIndex]
            let len: Int
            switch cell {
            case .null: len = 4
            case .integer(let v): len = String(v).count
            case .real(let v): len = String(format: "%.4f", v).count
            case .text(let t): len = min(60, t.prefix(60).count)
            case .blob(let d): len = "\(d.count) B".count + 3
            }
            if len > maxChars { maxChars = len }
        }
        let estimated = CGFloat(maxChars) * 8.2 * zoom + 28
        customColumnWidths[colIndex] = max(70, min(420, estimated))
    }

    private func baseColumnWidth(for colIndex: Int, in result: QueryResultData) -> CGFloat {
        let nameLen = result.columns[colIndex].name.count
        return max(110, min(350, CGFloat(nameLen * 12 + 40)))
    }

    @ViewBuilder
    private func cellView(for value: CellValue, zoom: CGFloat) -> some View {
        let fontSize = max(10, 13 * zoom)
        switch value {
        case .null:
            Text("NULL")
                .font(.system(size: fontSize, design: .monospaced))
                .foregroundColor(.secondary.opacity(0.4))
                .italic()
        case .integer(let v):
            Text("\(v)")
                .font(.system(size: fontSize, design: .monospaced))
        case .real(let v):
            Text(String(format: "%.4f", v))
                .font(.system(size: fontSize, design: .monospaced))
        case .text(let t):
            Text(t)
                .font(.system(size: fontSize))
                .lineLimit(1)
        case .blob(let data):
            HStack(spacing: 4) {
                Image(systemName: "doc.zipper")
                    .foregroundColor(.secondary)
                    .font(.caption2)
                Text("\(data.count) B")
                    .font(.system(size: fontSize, design: .monospaced))
                    .foregroundColor(.secondary)
            }
        }
    }

    private func copyToClipboard(_ str: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(str, forType: .string)
    }

    private func copyRowAsJSON(_ row: [CellValue], columns: [ColumnInfo]) {
        var dict: [String: Any] = [:]
        for (i, col) in columns.enumerated() {
            if i < row.count {
                switch row[i] {
                case .null: dict[col.name] = NSNull()
                case .integer(let v): dict[col.name] = v
                case .real(let v): dict[col.name] = v
                case .text(let t): dict[col.name] = t
                case .blob(let data): dict[col.name] = CellValue.formatBlob(data)
                }
            }
        }
        if let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted]),
           let str = String(data: data, encoding: .utf8) {
            copyToClipboard(str)
        }
    }

    private func copyRowAsCSV(_ row: [CellValue]) {
        let line = row.map { cell in
            switch cell {
            case .null: return ""
            case .integer(let v): return "\(v)"
            case .real(let v): return "\(v)"
            case .text(let t): return "\"\((t).replacingOccurrences(of: "\"", with: "\"\""))\""
            case .blob(let data): return "\"\(CellValue.formatBlob(data).replacingOccurrences(of: "\"", with: "\"\""))\""
            }
        }.joined(separator: ",")
        copyToClipboard(line)
    }

    private func copyRowAsInsertSQL(_ row: [CellValue], columns: [ColumnInfo], tableName: String?) {
        let tbl = DBViewModel.quoteIdentifier(tableName ?? "table_name")
        let colList = columns.map { DBViewModel.quoteIdentifier($0.name) }.joined(separator: ", ")
        let valList = row.map(\.sqlLiteral).joined(separator: ", ")
        let sql = "INSERT INTO \(tbl) (\(colList)) VALUES (\(valList));"
        copyToClipboard(sql)
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "\(viewModel.activeTab.title).csv"
        if panel.runModal() == .OK, let url = panel.url {
            try? viewModel.exportCSV(for: viewModel.activeTab, to: url)
        }
    }

    private func exportJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(viewModel.activeTab.title).json"
        if panel.runModal() == .OK, let url = panel.url {
            try? viewModel.exportJSON(for: viewModel.activeTab, to: url)
        }
    }
}
