# Qianliyan macOS Client

The native macOS desktop frontend for Qianliyan, built with **SwiftUI** and **AppKit**, communicating with the **Zig Core Engine** via an in-process C-ABI (`CQianliyan`).

---

## Features

- **Cell Inspector (`Space` / `⌘I`)**:
  - Auto-detects and pretty-prints **JSON** text with `Formatted JSON` / `Raw` toggle.
  - Inspects **BLOB** columns with `Image` preview (PNG/JPEG/WebP/GIF), `UTF-8` preview, 16-byte `Hex Dump`, raw file export (`Save File...`), and one-click `Copy` / `SQL Literal` (`X'...'`).
- **BLOB Copy & Export**: Double-clicking a cell, copying a row (CSV / JSON / `INSERT SQL`), or exporting to CSV / JSON outputs valid printable UTF-8 as plain text and binary data as SQL standard hex literals (`X'...'`).
- **Primary-Key Editing & Row Deletion**: On table queries with primary keys (when not in Read-Only mode), edit cells via Cell Inspector (`UPDATE ... WHERE pk = ...`) or delete rows from the row context menu with confirmation.
- **Read-Only Mode (`⌘⇧L`)**:
  - Defaults to **Read-Write** for new and first-time databases, while allowing per-connection **Read-Only** configuration using `SQLITE_OPEN_READONLY`.
  - Toggle directly from the lock button on each **Recent Databases** row, via `Configure Connection...`, or from the workspace sidebar lock button / `⌘⇧L` (persisted per connection, including connection import/export).
  - Automatically falls back to Read-Only mode when opening OS-level non-writable files.
- **Schema Explorer & Quick Search**:
  - Browse **Tables** (columns, PKs, indexes, DDL), **Views**, and **Triggers**.
  - Filter tables, columns, views, and triggers in the sidebar; right-click tables for `Open in New Tab`, `Row Count`, `Copy Table Name`, and `View DDL & Indexes`.
- **Result Grid Filtering, Auto-Fit & Keyboard Navigation**:
  - Instant in-memory row filtering (`⌘F`), arrow-key cell navigation, `⌘⇧C` (or double-click) to copy selected cell, and double-click column dividers to auto-fit column widths.
  - Row context menu supports `Copy Row as JSON`, `Copy Row as CSV`, and `Copy Row as INSERT SQL`.
- **Multi-Window Support (`⌘⇧N`)**: Open multiple independent windows to inspect and compare different databases side by side.

### Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘O` / `⌘N` | Open / Create database |
| `⌘⇧N` | Open a new independent window |
| `⌘T` / `⌘W` | New / Close query tab |
| `⌘↩` / `⌘.` | Run / Cancel query |
| `⌘R` | Refresh schema |
| `⌘⇧H` | Open query history |
| `⌘F` | Toggle result filter bar |
| `Space` / `⌘I` | Inspect selected cell |
| `⌘⇧C` | Copy selected cell value |
| `⌘⇧L` | Toggle Read-Only Mode |

---

## Prerequisites

- macOS 14.0+ (Sonoma or later)
- Xcode 15+ / Swift 5.9+ Command Line Tools
- Zig 0.17.0+ (for building the core engine)

---

## Building and Running

### 1. Build the Zig Core Library

The macOS app statically links against `libqianliyan.a`. Build it from the repository root:

```bash
# In repository root:
zig build
```

This generates `zig-out/lib/libqianliyan.a` and exposes C headers at `include/dbcore.h`.

### 2. Build via Swift Package Manager (CLI)

```bash
cd macos
swift build
swift run
```

### 3. Open in Xcode

You can open `Package.swift` directly in Xcode:

```bash
cd macos
open Package.swift
```

Select the `Qianliyan` scheme and press `⌘ + R` to build and run.

---

## Architecture & Design Docs

For detailed data flow diagrams, thread decoupling, and C-ABI bridge specifications, see:

- [macOS Architecture & Data Flow](../docs/macos-architecture.md)
