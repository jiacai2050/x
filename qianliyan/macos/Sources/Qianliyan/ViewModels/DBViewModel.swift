import Foundation
import Observation
import SwiftUI
import AppKit

public struct RecentDB: Identifiable, Codable, Hashable {
    public var id: UUID
    public let name: String
    public let path: String
    public var lastOpened: Date
    public var readOnly: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, path, lastOpened, readOnly
    }

    public init(name: String, path: String, lastOpened: Date = Date(), readOnly: Bool = false, id: UUID = UUID()) {
        self.id = id
        self.name = name
        self.path = path
        self.lastOpened = lastOpened
        self.readOnly = readOnly
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try container.decode(String.self, forKey: .name)
        self.path = try container.decode(String.self, forKey: .path)
        self.lastOpened = try container.decodeIfPresent(Date.self, forKey: .lastOpened) ?? Date()
        self.readOnly = try container.decodeIfPresent(Bool.self, forKey: .readOnly) ?? false
    }
}

public enum ViewMode {
    case home
    case workspace
}

@Observable
public final class QueryTab: Identifiable {
    public let id = UUID()
    public var title: String
    public var sql: String
    public var selectedSQL: String? = nil
    public var result: QueryResultData? = nil
    public var isExecuting: Bool = false
    public var isFetchingMore: Bool = false
    public var errorMessage: String? = nil
    public var statusMessage: String? = nil
    public var pageSize: Int = 100
    public var tableName: String? = nil
    public var sortColumnIndex: Int? = nil
    public var sortAscending: Bool = true
    public var filterText: String = ""
    public var showFilterBar: Bool = false
    public var selectedOriginalRow: Int? = nil
    public var selectedColIndex: Int? = nil

    public init(title: String, sql: String, tableName: String? = nil, pageSize: Int = 100) {
        self.title = title
        self.sql = sql
        self.tableName = tableName
        self.pageSize = pageSize
    }

    public var sortedRowIndices: [Int] {
        guard let res = result else { return [] }
        let count = res.rowCount
        guard count > 0 else { return [] }
        let initial = Array(0..<count)
        guard let col = sortColumnIndex, col < res.columnCount else {
            return initial
        }
        return initial.sorted { r1, r2 in
            let valA = res[r1, col]
            let valB = res[r2, col]
            let isLess = compareCellValue(valA, valB)
            return sortAscending ? isLess : !isLess
        }
    }

    private func compareCellValue(_ a: CellValue, _ b: CellValue) -> Bool {
        switch (a, b) {
        case (.null, .null): return false
        case (.null, _): return true
        case (_, .null): return false
        case (.integer(let v1), .integer(let v2)): return v1 < v2
        case (.real(let v1), .real(let v2)): return v1 < v2
        case (.integer(let v1), .real(let v2)): return Double(v1) < v2
        case (.real(let v1), .integer(let v2)): return v1 < Double(v2)
        case (.text(let v1), .text(let v2)): return v1.localizedStandardCompare(v2) == .orderedAscending
        case (.blob(let v1), .blob(let v2)): return v1.count < v2.count
        default:
            return a.description < b.description
        }
    }

    public var filteredAndSortedRowIndices: [Int] {
        let sorted = sortedRowIndices
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let res = result else {
            return sorted
        }
        return sorted.filter { rowIdx in
            let row = res.row(at: rowIdx)
            for cell in row {
                switch cell {
                case .null:
                    if "NULL".localizedCaseInsensitiveContains(query) { return true }
                case .integer(let v):
                    if String(v).localizedCaseInsensitiveContains(query) { return true }
                case .real(let v):
                    if String(format: "%.4f", v).localizedCaseInsensitiveContains(query) { return true }
                case .text(let t):
                    if t.localizedCaseInsensitiveContains(query) { return true }
                case .blob(let data):
                    if "\(data.count) B".localizedCaseInsensitiveContains(query) { return true }
                    if data.count <= 4096, let str = String(data: data, encoding: .utf8),
                       str.localizedCaseInsensitiveContains(query) {
                        return true
                    }
                }
            }
            return false
        }
    }

    public func toggleSort(column: Int) {
        if sortColumnIndex == column {
            if sortAscending {
                sortAscending = false
            } else {
                sortColumnIndex = nil
                sortAscending = true
            }
        } else {
            sortColumnIndex = column
            sortAscending = true
        }
    }
}

public struct HistoryItem: Identifiable, Hashable, Codable {
    public var id: UUID
    public let sql: String
    public let timestamp: Date
    public let durationMs: Double
    public let rowCount: Int

    public init(id: UUID = UUID(), sql: String, timestamp: Date = Date(), durationMs: Double, rowCount: Int) {
        self.id = id
        self.sql = sql
        self.timestamp = timestamp
        self.durationMs = durationMs
        self.rowCount = rowCount
    }
}

public struct InspectedCell: Identifiable {
    public let id = UUID()
    public let tabId: UUID
    public let originalRow: Int
    public let columnIndex: Int
    public let column: ColumnInfo
    public let value: CellValue
    public let canEdit: Bool
    public let startInEditMode: Bool
}

@Observable
@MainActor
public final class DBViewModel {
    public var viewMode: ViewMode = .home
    public var currentRecent: RecentDB? = nil
    public var recentDatabases: [RecentDB] = []

    public var dbPath: String? = nil
    public var dbName: String = ""
    public var tables: [TableInfo] = []
    public var views: [SchemaObject] = []
    public var triggers: [SchemaObject] = []
    public var selectedTable: TableInfo? = nil
    public var selectedTableForDDL: TableInfo? = nil
    public var selectedSchemaObjectForDDL: SchemaObject? = nil
    public var inspectedCell: InspectedCell? = nil
    public var isReadOnly: Bool = false
    public var showHistory: Bool = false
    public var showNewDBSheet: Bool = false
    public var showAbout: Bool = false
    public var isTableMaximized: Bool = false
    public var tableZoomLevel: Double = 1.0

    // Multi-tabs
    public var tabs: [QueryTab]
    public var activeTabId: UUID

    // History
    public var history: [HistoryItem] = []

    public let client: DBClient = DBClient()

    private let recentKey = "qianliyan_recent_databases_v1"
    private let historyKey = "qianliyan_query_history_v1"
    private let batchSizeKey = "qianliyan_default_batch_size_v1"

    public var defaultBatchSize: Int {
        didSet {
            UserDefaults.standard.set(defaultBatchSize, forKey: batchSizeKey)
        }
    }

    public init() {
        let savedBatchSize = UserDefaults.standard.integer(forKey: batchSizeKey)
        let initialBatchSize = [100, 200, 500, 1000].contains(savedBatchSize) ? savedBatchSize : 100
        self.defaultBatchSize = initialBatchSize
        let defaultTab = QueryTab(title: "Query 1", sql: "", pageSize: initialBatchSize)
        self.tabs = [defaultTab]
        self.activeTabId = defaultTab.id
        loadRecentDatabases()
        loadHistory()
    }

    public var activeTab: QueryTab {
        if let tab = tabs.first(where: { $0.id == activeTabId }) {
            return tab
        }
        return tabs[0]
    }

    public func backToHome() {
        client.close()
        self.dbPath = nil
        self.dbName = ""
        self.isReadOnly = false
        self.tables = []
        self.views = []
        self.triggers = []
        self.selectedTable = nil
        self.selectedTableForDDL = nil
        self.selectedSchemaObjectForDDL = nil
        self.inspectedCell = nil
        self.viewMode = .home
    }

    public func openRecent(_ recent: RecentDB, readOnlyOverride: Bool? = nil) {
        openDatabase(
            path: recent.path,
            name: recent.name,
            readOnly: readOnlyOverride ?? recent.readOnly,
            create: false
        )
    }

    public func openFromPicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.canChooseFiles = true
        panel.showsTagField = false
        panel.allowedContentTypes = [] // Allow any sqlite / db file
        panel.prompt = "Open Database"

        if panel.runModal() == .OK, let url = panel.url {
            let existingEntry = recentDatabases.first(where: { $0.path == url.path })
            let defaultName = existingEntry?.name ?? url.deletingPathExtension().lastPathComponent
            openDatabase(path: url.path, name: defaultName, readOnly: existingEntry?.readOnly ?? false, create: false)
        }
    }

    public func createNewDatabase() {
        showNewDBSheet = true
    }

    public func removeRecent(_ recent: RecentDB) {
        recentDatabases.removeAll(where: { $0.path == recent.path })
        saveRecentDatabases()
    }

    public struct ExportPayload: Codable {
        public let version: Int
        public let exportedAt: Date
        public let connections: [RecentDB]
    }

    public func exportConnections() {
        let panel = NSSavePanel()
        panel.showsTagField = false
        panel.allowedContentTypes = []
        panel.nameFieldStringValue = "qianliyan_connections.json"
        panel.prompt = "Export"

        if panel.runModal() == .OK, let url = panel.url {
            do {
                let payload = ExportPayload(
                    version: 1,
                    exportedAt: Date(),
                    connections: recentDatabases
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                encoder.dateEncodingStrategy = .iso8601
                let data = try encoder.encode(payload)
                try data.write(to: url)
            } catch {
                activeTab.errorMessage = "Failed to export connections: \(error.localizedDescription)"
            }
        }
    }

    public func importConnections() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.canChooseFiles = true
        panel.showsTagField = false
        panel.allowedContentTypes = []
        panel.prompt = "Import"

        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                var importedList: [RecentDB] = []

                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                if let payload = try? decoder.decode(ExportPayload.self, from: data) {
                    importedList = payload.connections
                } else if let rawList = try? decoder.decode([RecentDB].self, from: data) {
                    importedList = rawList
                } else if let fallbackList = try? JSONDecoder().decode([RecentDB].self, from: data) {
                    importedList = fallbackList
                } else {
                    return
                }

                // Merge into recentDatabases (update existing or prepend new)
                for item in importedList.reversed() {
                    recentDatabases.removeAll(where: { $0.path == item.path })
                    recentDatabases.insert(item, at: 0)
                }
                saveRecentDatabases()
            } catch {
                activeTab.errorMessage = "Failed to import connections: \(error.localizedDescription)"
            }
        }
    }

    public func openDatabase(path: String?, name: String? = nil, readOnly: Bool? = nil, create: Bool = true) {
        let existingEntry = path != nil ? recentDatabases.first(where: { $0.path == path }) : nil
        let requestedReadOnly = readOnly ?? existingEntry?.readOnly ?? false
        var actualReadOnly = requestedReadOnly
        var fallbackNote: String? = nil

        do {
            do {
                try client.open(path: path, readOnly: requestedReadOnly, create: create)
            } catch {
                // If opening an existing file read-write fails (e.g. OS-level read-only file), retry read-only
                if !requestedReadOnly, let filePath = path, FileManager.default.fileExists(atPath: filePath) {
                    try client.open(path: filePath, readOnly: true, create: false)
                    actualReadOnly = true
                    fallbackNote = "file is not writable"
                } else {
                    throw error
                }
            }

            self.dbPath = path ?? "In-Memory Database"
            self.isReadOnly = actualReadOnly
            let resolvedName = name ?? existingEntry?.name ?? (path != nil ? URL(fileURLWithPath: path!).lastPathComponent : "In-Memory")
            self.dbName = resolvedName

            // Update recent list (preserve existing readOnly config unless explicitly changed)
            if let path = path {
                let savedReadOnly = readOnly ?? existingEntry?.readOnly ?? actualReadOnly
                recordRecent(name: resolvedName, path: path, readOnly: savedReadOnly)
            }

            self.viewMode = .workspace
            // Reset tabs
            self.tabs = [QueryTab(title: "Query 1", sql: "SELECT * FROM sqlite_master;")]
            self.activeTabId = tabs[0].id
            if let note = fallbackNote {
                activeTab.statusMessage = "Connected to \(resolvedName) (Read-Only: \(note))"
            } else {
                activeTab.statusMessage = actualReadOnly ? "Connected to \(resolvedName) (Read-Only)" : "Connected to \(resolvedName)"
            }
            refreshSchema()
        } catch {
            activeTab.errorMessage = error.localizedDescription
            activeTab.statusMessage = "Failed to open database"
        }
    }

    public func updateDatabaseConfig(name: String, readOnly: Bool) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            self.dbName = trimmed
        }
        if readOnly != self.isReadOnly {
            setReadOnly(readOnly)
        }
        if let path = self.dbPath, path != ":memory:", path != "In-Memory Database" {
            recordRecent(name: self.dbName, path: path, readOnly: self.isReadOnly)
        }
    }

    public func updateDatabaseName(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        self.dbName = trimmed
        if let path = self.dbPath {
            recordRecent(name: trimmed, path: path, readOnly: self.isReadOnly)
        }
        activeTab.statusMessage = "Database renamed to '\(trimmed)'"
    }

    public func updateRecentDatabase(path: String, newName: String, readOnly: Bool) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let idx = recentDatabases.firstIndex(where: { $0.path == path }) {
            let item = recentDatabases[idx]
            let updated = RecentDB(name: trimmed, path: item.path, lastOpened: item.lastOpened, readOnly: readOnly, id: item.id)
            recentDatabases[idx] = updated
            saveRecentDatabases()
            if dbPath == path {
                self.dbName = trimmed
                if readOnly != self.isReadOnly {
                    setReadOnly(readOnly)
                }
            }
        }
    }

    public func renameRecentDatabase(path: String, newName: String) {
        let existingReadOnly = recentDatabases.first(where: { $0.path == path })?.readOnly ?? false
        updateRecentDatabase(path: path, newName: newName, readOnly: existingReadOnly)
    }

    private func recordRecent(name: String, path: String, readOnly: Bool = false) {
        let existingId = recentDatabases.first(where: { $0.path == path })?.id ?? UUID()
        recentDatabases.removeAll(where: { $0.path == path })
        let newEntry = RecentDB(name: name, path: path, lastOpened: Date(), readOnly: readOnly, id: existingId)
        recentDatabases.insert(newEntry, at: 0)
        if recentDatabases.count > 20 { recentDatabases.removeLast() }
        saveRecentDatabases()
    }

    private func loadRecentDatabases() {
        if let data = UserDefaults.standard.data(forKey: recentKey),
           let list = try? JSONDecoder().decode([RecentDB].self, from: data) {
            // Filter out any legacy in-memory databases
            self.recentDatabases = list.filter { $0.path != ":memory:" }
        } else {
            self.recentDatabases = []
        }
    }

    private func saveRecentDatabases() {
        if let data = try? JSONEncoder().encode(recentDatabases) {
            UserDefaults.standard.set(data, forKey: recentKey)
        }
    }

    private func loadHistory() {
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let list = try? JSONDecoder().decode([HistoryItem].self, from: data) {
            self.history = list
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    public func newTab(title: String? = nil, sql: String = "", tableName: String? = nil) {
        let tabNumber = tabs.count + 1
        let newTitle = title ?? "Query \(tabNumber)"
        let tab = QueryTab(title: newTitle, sql: sql, tableName: tableName, pageSize: defaultBatchSize)
        tabs.append(tab)
        activeTabId = tab.id
    }

    public func updateBatchSize(_ size: Int) {
        guard size > 0 else { return }
        self.defaultBatchSize = size
        self.activeTab.pageSize = size
    }

    public func closeTab(id: UUID) {
        guard tabs.count > 1 else { return }
        if let index = tabs.firstIndex(where: { $0.id == id }) {
            tabs.remove(at: index)
            if activeTabId == id {
                activeTabId = tabs[max(0, index - 1)].id
            }
        }
    }

    public func toggleReadOnly() {
        setReadOnly(!isReadOnly)
    }

    public func setReadOnly(_ targetReadOnly: Bool) {
        guard targetReadOnly != isReadOnly else { return }

        if let path = dbPath, path != ":memory:", path != "In-Memory Database", client.isOpen {
            do {
                try client.open(path: path, readOnly: targetReadOnly, create: false)
                self.isReadOnly = targetReadOnly
                for t in tabs {
                    if let res = t.result, res.hasMore {
                        t.result = res.withHasMore(false)
                    }
                }
                recordRecent(name: self.dbName, path: path, readOnly: targetReadOnly)
                activeTab.statusMessage = targetReadOnly
                    ? "Reopened in Read-Only Mode"
                    : "Reopened in Read-Write Mode"
            } catch {
                // Restore previous read-only connection so the workspace stays usable
                try? client.open(path: path, readOnly: self.isReadOnly, create: false)
                activeTab.statusMessage = "Failed to switch mode: \(error.localizedDescription)"
            }
        } else {
            self.isReadOnly = targetReadOnly
            if client.isOpen {
                applyReadOnlyPragma(targetReadOnly)
            }
            activeTab.statusMessage = targetReadOnly
                ? "Read-Only Mode enabled"
                : "Read-Write Mode enabled"
        }
    }

    private func applyReadOnlyPragma(_ readOnly: Bool) {
        let sql = readOnly ? "PRAGMA query_only = ON;" : "PRAGMA query_only = OFF;"
        Task {
            do {
                _ = try await client.query(sql: sql, limit: 1)
                client.closeCursor()
            } catch {
                activeTab.statusMessage = "Failed to set read-only mode: \(error.localizedDescription)"
            }
        }
    }

    public func refreshSchema() {
        Task {
            do {
                self.tables = try await client.getSchema()
                let metaRes = try await client.query(
                    sql: "SELECT name, type, tbl_name, sql FROM sqlite_master WHERE type IN ('view', 'trigger') ORDER BY type, name;",
                    limit: 2000
                )
                client.closeCursor()
                var loadedViews: [SchemaObject] = []
                var loadedTriggers: [SchemaObject] = []
                for r in 0..<metaRes.rowCount {
                    guard metaRes.columnCount >= 4 else { break }
                    let name: String = {
                        if case .text(let s) = metaRes[r, 0] { return s }
                        return ""
                    }()
                    let type: String = {
                        if case .text(let s) = metaRes[r, 1] { return s }
                        return ""
                    }()
                    let tblName: String? = {
                        if case .text(let s) = metaRes[r, 2], !s.isEmpty { return s }
                        return nil
                    }()
                    let sql: String? = {
                        if case .text(let s) = metaRes[r, 3], !s.isEmpty { return s }
                        return nil
                    }()
                    guard !name.isEmpty else { continue }
                    let obj = SchemaObject(name: name, type: type, tableName: tblName, sql: sql)
                    if type == "view" {
                        loadedViews.append(obj)
                    } else if type == "trigger" {
                        loadedTriggers.append(obj)
                    }
                }
                self.views = loadedViews
                self.triggers = loadedTriggers
            } catch {
                activeTab.errorMessage = "Failed to load schema: \(error.localizedDescription)"
            }
        }
    }

    public func selectTable(_ table: TableInfo) {
        self.selectedTable = table
        let escaped = Self.quoteIdentifier(table.name)
        if let existing = tabs.first(where: { $0.tableName == table.name }) {
            self.activeTabId = existing.id
            executeQuery(on: existing)
        } else {
            newTab(title: table.name, sql: "SELECT * FROM \(escaped);", tableName: table.name)
            executeQuery()
        }
    }

    public func openTableInNewTab(_ table: TableInfo) {
        self.selectedTable = table
        let escaped = Self.quoteIdentifier(table.name)
        newTab(title: table.name, sql: "SELECT * FROM \(escaped);", tableName: table.name)
        executeQuery()
    }

    public func countRows(for table: TableInfo) {
        let escaped = Self.quoteIdentifier(table.name)
        newTab(title: "COUNT \(table.name)", sql: "SELECT COUNT(*) AS row_count FROM \(escaped);", tableName: nil)
        executeQuery()
    }

    public func selectView(_ view: SchemaObject) {
        let escaped = Self.quoteIdentifier(view.name)
        if let existing = tabs.first(where: { $0.title == view.name && $0.sql == "SELECT * FROM \(escaped);" }) {
            self.activeTabId = existing.id
            executeQuery()
        } else {
            newTab(title: view.name, sql: "SELECT * FROM \(escaped);", tableName: nil)
            executeQuery()
        }
    }

    public static func quoteIdentifier(_ name: String) -> String {
        "\"\(name.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    public func editableTable(for tab: QueryTab) -> TableInfo? {
        guard !isReadOnly,
              let tblName = tab.tableName,
              let table = tables.first(where: { $0.name == tblName }),
              let res = tab.result else {
            return nil
        }
        let pkCols = table.columns.filter(\.isPK)
        guard !pkCols.isEmpty else { return nil }
        let resColNames = Set(res.columns.map(\.name))
        guard pkCols.allSatisfy({ resColNames.contains($0.name) }) else { return nil }
        return table
    }

    private func primaryKeyWhereClause(for table: TableInfo, in result: QueryResultData, originalRow: Int) -> String? {
        let pkCols = table.columns.filter(\.isPK).sorted { ($0.pk ?? 0) < ($1.pk ?? 0) }
        guard !pkCols.isEmpty else { return nil }
        var clauses: [String] = []
        for pkCol in pkCols {
            guard let colIdx = result.columns.firstIndex(where: { $0.name == pkCol.name }) else {
                return nil
            }
            let val = result[originalRow, colIdx]
            let quotedCol = Self.quoteIdentifier(pkCol.name)
            if case .null = val {
                clauses.append("\(quotedCol) IS NULL")
            } else {
                clauses.append("\(quotedCol) = \(val.sqlLiteral)")
            }
        }
        return clauses.joined(separator: " AND ")
    }

    public func updateCell(tab: QueryTab, originalRow: Int, columnIndex: Int, newValue: CellValue) {
        guard let table = editableTable(for: tab),
              let res = tab.result,
              originalRow >= 0 && originalRow < res.rowCount,
              columnIndex >= 0 && columnIndex < res.columnCount,
              let whereClause = primaryKeyWhereClause(for: table, in: res, originalRow: originalRow) else {
            tab.statusMessage = isReadOnly ? "Cannot edit in Read-Only Mode" : "Row cannot be edited (missing primary key)"
            return
        }

        let targetCol = Self.quoteIdentifier(res.columns[columnIndex].name)
        let targetTable = Self.quoteIdentifier(table.name)
        let colName = res.columns[columnIndex].name
        let sql = "UPDATE \(targetTable) SET \(targetCol) = \(newValue.sqlLiteral) WHERE \(whereClause);"

        Task {
            do {
                _ = try await client.query(sql: sql, limit: 1)
                client.closeCursor()
                executeQuery(
                    on: tab,
                    overrideSql: "SELECT * FROM \(targetTable);",
                    completionStatus: "Updated \(colName) in \(table.name)"
                )
            } catch {
                tab.errorMessage = "Update failed: \(error.localizedDescription)"
                tab.statusMessage = "Update failed"
            }
        }
    }

    public func deleteRow(tab: QueryTab, originalRow: Int) {
        guard let table = editableTable(for: tab),
              let res = tab.result,
              originalRow >= 0 && originalRow < res.rowCount,
              let whereClause = primaryKeyWhereClause(for: table, in: res, originalRow: originalRow) else {
            tab.statusMessage = isReadOnly ? "Cannot delete in Read-Only Mode" : "Row cannot be deleted (missing primary key)"
            return
        }

        let targetTable = Self.quoteIdentifier(table.name)
        let sql = "DELETE FROM \(targetTable) WHERE \(whereClause);"

        Task {
            do {
                _ = try await client.query(sql: sql, limit: 1)
                client.closeCursor()
                tab.selectedOriginalRow = nil
                tab.selectedColIndex = nil
                executeQuery(
                    on: tab,
                    overrideSql: "SELECT * FROM \(targetTable);",
                    completionStatus: "Deleted row from \(table.name)"
                )
            } catch {
                tab.errorMessage = "Delete failed: \(error.localizedDescription)"
                tab.statusMessage = "Delete failed"
            }
        }
    }

    public func inspectCell(tab: QueryTab, originalRow: Int, columnIndex: Int, startInEditMode: Bool = false) {
        guard let res = tab.result,
              originalRow >= 0 && originalRow < res.rowCount,
              columnIndex >= 0 && columnIndex < res.columnCount else {
            return
        }
        let canEdit = editableTable(for: tab) != nil
        self.inspectedCell = InspectedCell(
            tabId: tab.id,
            originalRow: originalRow,
            columnIndex: columnIndex,
            column: res.columns[columnIndex],
            value: res[originalRow, columnIndex],
            canEdit: canEdit,
            startInEditMode: startInEditMode && canEdit
        )
    }

    public func inspectSelectedCell(startInEditMode: Bool = false) {
        let tab = activeTab
        guard let row = tab.selectedOriginalRow, let col = tab.selectedColIndex else { return }
        inspectCell(tab: tab, originalRow: row, columnIndex: col, startInEditMode: startInEditMode)
    }

    public func copySelectedCell() {
        let tab = activeTab
        guard let res = tab.result,
              let row = tab.selectedOriginalRow,
              let col = tab.selectedColIndex,
              row >= 0 && row < res.rowCount,
              col >= 0 && col < res.columnCount else {
            return
        }
        let text = res[row, col].copyText
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        tab.statusMessage = "Copied '\(text.prefix(30))' to clipboard"
    }

    public func executeQuery(
        on targetTab: QueryTab? = nil,
        overrideSql: String? = nil,
        completionStatus: String? = nil
    ) {
        let tab = targetTab ?? activeTab
        let targetSql = overrideSql ?? (tab.selectedSQL?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? tab.selectedSQL! : tab.sql)
        let trimmed = targetSql.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let tbl = tab.tableName {
            let defaultSql = "SELECT * FROM \(Self.quoteIdentifier(tbl));"
            if trimmed != defaultSql {
                tab.tableName = nil
            }
        }

        tab.isExecuting = true
        tab.isFetchingMore = false
        tab.errorMessage = nil
        tab.selectedOriginalRow = nil
        tab.selectedColIndex = nil
        tab.statusMessage = "Executing query..."

        Task {
            do {
                let res = try await client.query(sql: trimmed, limit: UInt32(tab.pageSize))
                guard tab.isExecuting else { return }
                tab.result = res
                tab.isExecuting = false

                if completionStatus == nil {
                    let item = HistoryItem(
                        sql: trimmed,
                        timestamp: Date(),
                        durationMs: res.executionTimeMs,
                        rowCount: res.rowCount
                    )
                    self.history.insert(item, at: 0)
                    if self.history.count > 100 { self.history.removeLast() }
                    self.saveHistory()
                }

                if let status = completionStatus {
                    tab.statusMessage = status
                } else {
                    let countStr = "\(res.rowCount) row(s)"
                    let moreStr = res.hasMore ? " (more available)" : ""
                    tab.statusMessage = "\(countStr)\(moreStr) returned in \(String(format: "%.2f", res.executionTimeMs)) ms"
                }
            } catch {
                guard tab.isExecuting else { return }
                tab.isExecuting = false
                tab.result = nil
                tab.errorMessage = error.localizedDescription
                tab.statusMessage = "Query error"
            }
        }
    }

    public func fetchMore() {
        let tab = activeTab
        guard let currentRes = tab.result, currentRes.hasMore, !tab.isExecuting, !tab.isFetchingMore else { return }

        tab.isFetchingMore = true
        tab.statusMessage = "Fetching more rows..."

        Task {
            do {
                if let moreRes = try await client.fetchMore(limit: UInt32(tab.pageSize)) {
                    guard tab.isFetchingMore else { return }
                    tab.result = currentRes.appending(more: moreRes)
                    tab.isFetchingMore = false
                    let total = tab.result?.rowCount ?? 0
                    let moreStr = (tab.result?.hasMore == true) ? " (more available)" : ""
                    tab.statusMessage = "\(total) row(s)\(moreStr) loaded"
                } else {
                    // Cursor was closed or superseded (e.g. user ran another query in another tab).
                    // Current Limitation: Each database connection maintains at most one active physical cursor.
                    // Running a new query on another tab preemptively closes any in-flight cursor from previous tabs.
                    guard tab.isFetchingMore else { return }
                    tab.isFetchingMore = false
                    tab.statusMessage = "Cursor expired. Re-run query to fetch more."
                    if let cur = tab.result {
                        tab.result = cur.withHasMore(false)
                    }
                }
            } catch {
                guard tab.isFetchingMore else { return }
                tab.isFetchingMore = false
                tab.statusMessage = "Fetch error: \(error.localizedDescription)"
                if let cur = tab.result {
                    tab.result = cur.withHasMore(false)
                }
            }
        }
    }

    public func cancelQuery() {
        client.interrupt()
        client.closeCursor()
        let tab = activeTab
        tab.isExecuting = false
        tab.isFetchingMore = false
        tab.statusMessage = "Cancelled"
        if let cur = tab.result {
            tab.result = cur.withHasMore(false)
        }
    }

    public func exportCSV(for tab: QueryTab, to url: URL) throws {
        guard let res = tab.result else { return }
        guard let outputStream = OutputStream(url: url, append: false) else {
            throw NSError(domain: "DBViewModel", code: 10, userInfo: [NSLocalizedDescriptionKey: "Failed to open output stream"])
        }
        outputStream.open()
        defer { outputStream.close() }

        func writeString(_ str: String) throws {
            guard let data = str.data(using: .utf8) else { return }
            try data.withUnsafeBytes { buffer in
                guard let baseAddress = buffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
                var bytesWritten = 0
                while bytesWritten < buffer.count {
                    let count = outputStream.write(baseAddress.advanced(by: bytesWritten), maxLength: buffer.count - bytesWritten)
                    if count <= 0 {
                        throw outputStream.streamError ?? NSError(domain: "DBViewModel", code: 11, userInfo: [NSLocalizedDescriptionKey: "Stream write failed"])
                    }
                    bytesWritten += count
                }
            }
        }

        // 1. Header
        let header = res.columns.map { "\"\($0.name.replacingOccurrences(of: "\"", with: "\"\""))\"" }.joined(separator: ",") + "\n"
        try writeString(header)

        // 2. Rows (using filteredAndSortedRowIndices to preserve active filter & sorting)
        let indices = tab.filteredAndSortedRowIndices
        for idx in indices {
            let row = res.row(at: idx)
            let line = row.map { cell -> String in
                switch cell {
                case .null: return ""
                case .integer(let v): return "\(v)"
                case .real(let v): return "\(v)"
                case .text(let t): return "\"\((t).replacingOccurrences(of: "\"", with: "\"\""))\""
                case .blob(let data): return "\"\(CellValue.formatBlob(data).replacingOccurrences(of: "\"", with: "\"\""))\""
                }
            }.joined(separator: ",") + "\n"
            try writeString(line)
        }
    }

    public func exportJSON(for tab: QueryTab, to url: URL) throws {
        guard let res = tab.result else { return }
        let indices = tab.filteredAndSortedRowIndices
        var list: [[String: Any]] = []
        list.reserveCapacity(indices.count)
        for r in indices {
            var dict: [String: Any] = [:]
            for (i, col) in res.columns.enumerated() {
                let cell = res[r, i]
                switch cell {
                case .null: dict[col.name] = NSNull()
                case .integer(let v): dict[col.name] = v
                case .real(let v): dict[col.name] = v
                case .text(let t): dict[col.name] = t
                case .blob(let data): dict[col.name] = CellValue.formatBlob(data)
                }
            }
            list.append(dict)
        }
        let data = try JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted])
        try data.write(to: url)
    }

    public func zoomIn() {
        if tableZoomLevel < 1.6 {
            tableZoomLevel = min(1.6, tableZoomLevel + 0.15)
        }
    }

    public func zoomOut() {
        if tableZoomLevel > 0.8 {
            tableZoomLevel = max(0.75, tableZoomLevel - 0.15)
        }
    }

    public func resetZoom() {
        tableZoomLevel = 1.0
    }
}
