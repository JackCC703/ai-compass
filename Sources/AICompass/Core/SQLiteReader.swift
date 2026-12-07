import Foundation
import SQLite3

/// Thin read-only SQLite helper. Never writes; opens with SQLITE_OPEN_READONLY so a
/// running app's WAL is never disturbed.
final class SQLiteReader {
    private var db: OpaquePointer?

    init(path: String) {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX | SQLITE_OPEN_URI
        if sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK {
            db = handle
        } else {
            if let handle { sqlite3_close(handle) }
            db = nil
        }
    }

    deinit { if let db { sqlite3_close(db) } }

    var isOpen: Bool { db != nil }

    /// Runs a query and maps each row through `body`. Returns [] on any error.
    func query(_ sql: String, _ body: (OpaquePointer) -> Void) {
        guard let db else { return }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        while sqlite3_step(stmt) == SQLITE_ROW {
            body(stmt!)
        }
    }

    func string(_ stmt: OpaquePointer, _ col: Int32) -> String? {
        guard let c = sqlite3_column_text(stmt, col) else { return nil }
        return String(cString: c)
    }

    func int(_ stmt: OpaquePointer, _ col: Int32) -> Int64 {
        sqlite3_column_int64(stmt, col)
    }
}

/// JSON-lines reader that avoids loading whole files into memory.
enum JSONLines {
    /// Reads up to `maxLines` lines (from the end when `tail` is true).
    static func read(path: String, tail: Int? = nil) -> [Data] {
        guard let fh = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? fh.close() }

        let size = (try? fh.seekToEnd()) ?? 0
        let window: UInt64 = tail.map { UInt64($0) * 2048 } ?? 0
        let start = window > 0 && size > window ? size - window : 0
        try? fh.seek(toOffset: start)
        guard let data = try? fh.readToEnd() else { return [] }

        var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
        if let tail, lines.count > tail { lines = Array(lines.suffix(tail)) }
        return lines.map { Data($0) }
    }
}
