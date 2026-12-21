import GRDB
import Testing
@testable import MarginStore

@Suite struct MarginStoreTests {
    @Test func defaultDatabaseLivesInApplicationSupport() throws {
        let url = try MarginStore.defaultDatabaseURL()
        #expect(url.lastPathComponent == "margin.sqlite")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Margin")
    }

    @Test func sqliteHasFTS5() throws {
        let db = try DatabaseQueue()
        try db.write { db in
            try db.execute(sql: "CREATE VIRTUAL TABLE probe USING fts5(body)")
        }
    }
}
