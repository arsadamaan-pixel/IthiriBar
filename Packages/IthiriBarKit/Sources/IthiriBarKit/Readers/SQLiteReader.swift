import Foundation
import SQLite3

/// A SQLite database another app keeps open, read in place and read-only.
///
/// Nothing is copied. A read-only connection beside the running writer is what SQLite is built for; with the writer gone, its shared-memory
/// file may be gone too, and the database is then opened as immutable, which reads
/// without it (and without a write-ahead log, which a writer that closed cleanly has
/// already folded in).
struct SQLiteReader {
    private let db: OpaquePointer

    init?(reading database: URL) {
        var handle: OpaquePointer?
        if sqlite3_open_v2(database.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
           let db = handle, Self.canRead(db) {
            self.db = db
            return
        }
        if let handle { sqlite3_close(handle) }
        handle = nil
        guard let path = database.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              sqlite3_open_v2("file:\(path)?immutable=1", &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
              let db = handle else {
            if let handle { sqlite3_close(handle) }
            return nil
        }
        self.db = db
    }

    /// Opening succeeds before the file is touched; the first read is where a WAL
    /// database with no shared-memory file says no.
    private static func canRead(_ db: OpaquePointer) -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "select 1 from sqlite_master limit 1", -1, &statement, nil) == SQLITE_OK,
              let query = statement else { return false }
        defer { sqlite3_finalize(query) }
        let step = sqlite3_step(query)
        return step == SQLITE_ROW || step == SQLITE_DONE
    }

    func close() {
        sqlite3_close(db)
    }

    /// Every row a query finds, each column as its bytes (text, number or blob alike);
    /// empty when nothing matches or the query is not understood.
    func rows(_ sql: String, arguments: [String] = []) -> [[Data]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let query = statement else { return [] }
        defer { sqlite3_finalize(query) }
        for (index, argument) in arguments.enumerated() {
            sqlite3_bind_text(query, Int32(index + 1), argument, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        var found: [[Data]] = []
        while sqlite3_step(query) == SQLITE_ROW {
            found.append((0..<sqlite3_column_count(query)).map { column in
                // The pointer first: asking for the bytes is what turns a number into text.
                guard let bytes = sqlite3_column_blob(query, column) else { return Data() }
                return Data(bytes: bytes, count: Int(sqlite3_column_bytes(query, column)))
            })
        }
        return found
    }
}
