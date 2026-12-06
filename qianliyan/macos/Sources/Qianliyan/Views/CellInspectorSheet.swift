import SwiftUI
import AppKit

struct CellInspectorSheet: View {
    let item: InspectedCell
    let onSave: (CellValue) -> Void

    @Environment(\.dismiss) private var dismiss

    enum TextViewMode: String, CaseIterable {
        case formattedJSON = "Formatted JSON"
        case raw = "Raw"
    }

    enum BlobViewMode: String, CaseIterable {
        case image = "Image"
        case utf8 = "UTF-8"
        case hexDump = "Hex Dump"
    }

    enum EditValueType: String, CaseIterable {
        case text = "TEXT"
        case integer = "INTEGER"
        case real = "REAL"
        case blobHex = "BLOB (Hex)"
    }

    @State private var textMode: TextViewMode = .formattedJSON
    @State private var blobMode: BlobViewMode = .hexDump
    @State private var copiedLabel: String? = nil

    @State private var cachedPrettyJSON: String? = nil
    @State private var cachedBlobImage: NSImage? = nil
    @State private var cachedBlobUTF8: String? = nil
    @State private var cachedHexDump: String = ""

    @State private var isEditing: Bool = false
    @State private var editIsNull: Bool = false
    @State private var editType: EditValueType = .text
    @State private var editText: String = ""
    @State private var editError: String? = nil

    private var valueSummary: String {
        switch item.value {
        case .null: return "NULL"
        case .integer: return "INTEGER"
        case .real: return "REAL"
        case .text(let t): return "TEXT · \(t.count) chars (\(t.utf8.count) B)"
        case .blob(let d): return "BLOB · \(d.count) B"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.column.name)
                            .font(.headline)
                        if !item.column.type.isEmpty {
                            Text(item.column.type)
                                .font(.caption2.monospaced())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.15))
                                .cornerRadius(4)
                        }
                    }
                    Text(valueSummary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if let copied = copiedLabel {
                    Text(copied)
                        .font(.caption)
                        .foregroundColor(.green)
                }

                if !isEditing {
                    Button(action: { copyString(item.value.copyText, label: "Copied value!") }) {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(action: { copyString(item.value.sqlLiteral, label: "Copied SQL!") }) {
                        Label("SQL Literal", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    if case .blob(let data) = item.value {
                        Button(action: { saveBlobToFile(data) }) {
                            Label("Save File...", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    if item.canEdit {
                        Button(action: enterEditMode) {
                            Label("Edit", systemImage: "pencil")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.small)
            }
            .padding()
            .background(.bar)

            Divider()

            if isEditing {
                editContentView
            } else {
                previewContentView
            }
        }
        .frame(minWidth: 620, minHeight: 440)
        .onAppear {
            configureInitialModes()
        }
    }

    @ViewBuilder
    private var previewContentView: some View {
        VStack(spacing: 0) {
            switch item.value {
            case .null:
                VStack(spacing: 8) {
                    Text("NULL")
                        .font(.title2.monospaced())
                        .italic()
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            case .integer(let v):
                ScrollView {
                    Text("\(v)")
                        .font(.system(size: 14, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .background(Color(NSColor.textBackgroundColor))

            case .real(let v):
                ScrollView {
                    Text(String(v))
                        .font(.system(size: 14, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .background(Color(NSColor.textBackgroundColor))

            case .text(let str):
                if let pretty = cachedPrettyJSON {
                    HStack {
                        Picker("Format", selection: $textMode) {
                            ForEach(TextViewMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                        Spacer()
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color(NSColor.windowBackgroundColor))

                    Divider()

                    ScrollView {
                        Text(textMode == .formattedJSON ? pretty : str)
                            .font(.system(size: 12.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .background(Color(NSColor.textBackgroundColor))
                } else {
                    ScrollView {
                        Text(str)
                            .font(.system(size: 13, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .background(Color(NSColor.textBackgroundColor))
                }

            case .blob(let data):
                HStack {
                    Picker("View", selection: $blobMode) {
                        if cachedBlobImage != nil {
                            Text(BlobViewMode.image.rawValue).tag(BlobViewMode.image)
                        }
                        Text(BlobViewMode.utf8.rawValue).tag(BlobViewMode.utf8)
                        Text(BlobViewMode.hexDump.rawValue).tag(BlobViewMode.hexDump)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: cachedBlobImage != nil ? 280 : 200)

                    Spacer()

                    if let img = cachedBlobImage, blobMode == .image {
                        Text("\(Int(img.size.width)) × \(Int(img.size.height)) px")
                            .font(.caption.monospaced())
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(NSColor.windowBackgroundColor))

                Divider()

                switch blobMode {
                case .image:
                    if let img = cachedBlobImage {
                        ScrollView([.horizontal, .vertical]) {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: 560, maxHeight: 360)
                                .padding()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(NSColor.textBackgroundColor))
                    } else {
                        Text("Not a recognized image format.")
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                case .utf8:
                    ScrollView {
                        if let utf8 = cachedBlobUTF8 {
                            Text(utf8)
                                .font(.system(size: 12.5, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Binary data (contains non-UTF-8 or control bytes). Lossy UTF-8 preview:")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(String(decoding: data.prefix(65536), as: UTF8.self))
                                    .font(.system(size: 12, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding()
                        }
                    }
                    .background(Color(NSColor.textBackgroundColor))

                case .hexDump:
                    ScrollView([.horizontal, .vertical]) {
                        Text(cachedHexDump)
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .background(Color(NSColor.textBackgroundColor))
                }
            }
        }
    }

    private var editContentView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Toggle("NULL", isOn: $editIsNull)
                    .toggleStyle(.checkbox)

                if !editIsNull {
                    Picker("Type", selection: $editType) {
                        ForEach(EditValueType.allCases, id: \.self) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 340)
                }

                Spacer()
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            if editIsNull {
                VStack(spacing: 8) {
                    Text("Value will be updated to NULL")
                        .font(.callout.monospaced())
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.textBackgroundColor))
            } else {
                TextEditor(text: $editText)
                    .font(.system(size: 13, design: .monospaced))
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(NSColor.textBackgroundColor))
            }

            if let err = editError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color.red.opacity(0.08))
            }

            Divider()

            HStack {
                Text("Executes UPDATE using Primary Key")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Cancel") {
                    isEditing = false
                    editError = nil
                }
                .controlSize(.small)

                Button("Save Changes") {
                    commitEdit()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding()
            .background(.bar)
        }
    }

    private func configureInitialModes() {
        switch item.value {
        case .text(let str):
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) ||
               (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")),
               let data = trimmed.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data),
               let prettyData = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
               let prettyStr = String(data: prettyData, encoding: .utf8) {
                cachedPrettyJSON = prettyStr
            }
        case .blob(let data):
            if !data.isEmpty {
                cachedBlobImage = NSImage(data: data)
            }
            let hasControl = data.contains { byte in
                byte == 0 || (byte < 0x20 && byte != 0x09 && byte != 0x0A && byte != 0x0D) || byte == 0x7F
            }
            if !hasControl {
                cachedBlobUTF8 = String(data: data, encoding: .utf8)
            }
            cachedHexDump = CellValue.formatHexDump(data)

            if cachedBlobImage != nil {
                blobMode = .image
            } else if cachedBlobUTF8 != nil {
                blobMode = .utf8
            } else {
                blobMode = .hexDump
            }
        default:
            break
        }

        if item.startInEditMode && item.canEdit {
            enterEditMode()
        }
    }

    private func enterEditMode() {
        editError = nil
        switch item.value {
        case .null:
            editIsNull = true
            editType = .text
            editText = ""
        case .integer(let v):
            editIsNull = false
            editType = .integer
            editText = String(v)
        case .real(let v):
            editIsNull = false
            editType = .real
            editText = String(v)
        case .text(let s):
            editIsNull = false
            editType = .text
            editText = s
        case .blob(let data):
            editIsNull = false
            editType = .blobHex
            editText = CellValue.formatBlobHex(data)
        }
        isEditing = true
    }

    private func commitEdit() {
        editError = nil
        if editIsNull {
            onSave(.null)
            dismiss()
            return
        }

        switch editType {
        case .text:
            onSave(.text(editText))
            dismiss()
        case .integer:
            let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let v = Int64(trimmed) else {
                editError = "Invalid integer value."
                return
            }
            onSave(.integer(v))
            dismiss()
        case .real:
            let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let v = Double(trimmed), v.isFinite else {
                editError = "Invalid real number value."
                return
            }
            onSave(.real(v))
            dismiss()
        case .blobHex:
            guard let data = parseHexData(editText) else {
                editError = "Invalid hex string. Expected even number of hex digits (optional X'...' wrapper)."
                return
            }
            onSave(.blob(data))
            dismiss()
        }
    }

    private func parseHexData(_ input: String) -> Data? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if (s.hasPrefix("X'") || s.hasPrefix("x'")) && s.hasSuffix("'") && s.count >= 3 {
            s = String(s.dropFirst(2).dropLast())
        }
        s = String(s.filter { !$0.isWhitespace })
        guard s.count % 2 == 0 else { return nil }
        var data = Data()
        data.reserveCapacity(s.count / 2)
        var idx = s.startIndex
        while idx < s.endIndex {
            let nextIdx = s.index(idx, offsetBy: 2)
            guard let byte = UInt8(s[idx..<nextIdx], radix: 16) else { return nil }
            data.append(byte)
            idx = nextIdx
        }
        return data
    }

    private func copyString(_ str: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(str, forType: .string)
        copiedLabel = label
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            copiedLabel = nil
        }
    }

    private func saveBlobToFile(_ data: Data) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(item.column.name).bin"
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url)
        }
    }
}
