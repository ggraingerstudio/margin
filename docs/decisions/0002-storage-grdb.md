# 0002 · Storage: GRDB (SQLite) over SwiftData

- **Status:** Accepted
- **Date:** 2026-12-02
- **Issue:** GGS-100 (implemented in GGS-96)

## Decision

All data lives in one SQLite file at `~/Library/Application Support/Margin/margin.sqlite`, accessed through [GRDB.swift](https://github.com/groue/GRDB.swift) in the `MarginStore` package.

## Why

- **Shared file.** The app and the MCP server (and later the `margin-mcp` bridge) read and write the same database. GRDB handles this with WAL mode and plain SQL; SwiftData's store is not designed to be shared that way.
- **Search.** FTS5 full-text search over notes and items, with prefix matching, is a first-class GRDB feature. The spec needs results within 50 ms for 10,000 notes.
- **Explicit migrations.** `DatabaseMigrator` gives named, ordered, testable migrations. Shipped migrations are never edited.
- **Observation.** `ValueObservation` streams drive the UI and the notch dots.
- **Testability.** Tests run against a temporary or in-memory database.

## Consequences

- We write the schema and queries ourselves. Models stay in `MarginKit` as plain structs; `MarginStore` maps them to records.
- Every row has a UUID, `createdAt`, `updatedAt` and a soft-delete `deletedAt`, which keeps undo and future iCloud sync simple.
- Ordering uses fractional `sortKey` strings so a drag rewrites one row.

## Details settled in GGS-96

- **IDs** are 16-byte blobs. Today has the same fixed id on every Mac, and the database refuses to delete or archive it.
- **Search** is one FTS5 table over notes and items. `searchDocument` gives each row a stable number to index by. Triggers keep it in step, and soft-deleted rows leave the index until they're restored.
- **Names** (tags, template commands, setting keys) are unique among rows that aren't deleted, so deleting `/release` doesn't block a new one.
- **Up next** skips tasks due after today, even in the Today list, as the manual says. They appear on the day they're due.
- **Live streams** only see changes made in the same process. The MCP server runs inside the app, so its changes show up; a separate process writing to the file directly would not.
