# Qianliyan (千里眼)

A lightweight, blazing-fast native database client for macOS, powered by a **Zig** core engine and **SwiftUI**.

---

## Features

- **Native & Lightweight**: Pure SwiftUI on macOS with multi-window support (`⌘⇧N`). Sub-second startup, low memory usage, native dark mode, and zero Electron bloat. [Download .dmg](https://github.com/jiacai2050/x/releases?q=qianliyan).
- **Multi-Tab SQL Editor**: Multiple query tabs with execution history and thread-safe cancellation (`⌘.`).
- **Schema & DDL Inspector**: Searchable hierarchical browser for tables, columns, primary keys, indexes, views, triggers, and raw DDL.
- **Data Grid, Filtering & Export**: Fast two-way scrollable table with instant row filtering (`⌘F`), keyboard navigation, double-click auto-fit column widths, cell/row copying (CSV / JSON / `INSERT SQL`), and CSV/JSON export.
  - **Cell Inspector (`Space` / `⌘I`)**: Pretty-print JSON, preview BLOB images (PNG/JPEG/WebP/GIF), inspect UTF-8 or 16-byte Hex Dumps, and export raw binary files.
  - **BLOB Handling**: When copying (double-click cell / Copy Row as CSV, JSON, or `INSERT SQL`) or exporting `BLOB` columns, valid printable UTF-8 content is output as plain text, while binary data is formatted as a SQL standard hexadecimal literal (`X'...'`), which can be pasted directly into SQL queries (e.g., `WHERE col = X'...'`).
- **Primary-Key Editing & Read-Only Protection**: Edit cells in-place (`UPDATE ... WHERE pk = ...`) or delete rows with confirmation on tables with primary keys. Defaults to Read-Write with per-connection `SQLITE_OPEN_READONLY` protection (`⌘⇧L`) and automatic fallback for non-writable files.
- **WebAssembly Version**: 100% client-side Web viewer powered directly by Qianliyan's **Zig Core** in WebAssembly. Zero server uploads, runs privately in your browser. [Try Online](https://jiacai2050.github.io/x/qianliyan/wasm/).
- **Recent Databases**: Quick-open dashboard with custom aliases, per-connection Read-Only toggle, Finder integration, and connection import/export.

---

## Architecture

Qianliyan decouples presentation from core database execution:

```
macOS GUI (SwiftUI) ──[C-ABI]─┐
                              ├──> Zig Core (stdgo.database.sql) ────> SQLite Engine
Web Browser (HTML/JS) ─[Wasm]─┘
```

- **Zig Core**: Manages connection pooling, query execution, type parsing, and query interruption with zero memory leaks.
- **Dual Presentation**: Native macOS SwiftUI desktop application + WebAssembly in-browser viewer, powered by the exact same Zig core codebase.
- **macOS Architecture**: See [docs/macos-architecture.md](docs/macos-architecture.md) for detailed data flow diagrams, thread decoupling, and C-ABI bridge specs.
- **WebAssembly Architecture**: See [docs/wasm-architecture.md](docs/wasm-architecture.md) for in-browser WASI virtual file system mounting, linear memory decoding, and zero-leak execution.

---

## Quick Start

### Prerequisites

- macOS 14.0+
- Zig 0.17.0+
- Swift 5.9+ / Xcode Command Line Tools

### Build & Run

```bash
make test    # Run core Zig tests
make macos   # Build macOS application
make run     # Launch GUI application
make web     # Serve Web client locally (http://localhost:8000)
make dist    # Package release DMG (dist/Qianliyan.dmg)
```

> **Gatekeeper Note**: If macOS blocks the downloaded DMG or prevents dragging to Applications, remove the quarantine attribute:
>
> ```bash
> xattr -d com.apple.quarantine ~/Downloads/Qianliyan.dmg
> ```

---

## License

MIT License.
