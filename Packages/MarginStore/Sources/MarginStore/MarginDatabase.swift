import Foundation
import GRDB
import MarginKit

/// Margin's database: opens the file, brings the schema up to date, and hands out live values.
///
/// Changes go through commands (GGS-107), so there is no public way to write here.
public final class MarginDatabase: Sendable {
    let writer: any DatabaseWriter

    /// Opens the database at `url`, creating the file and its folder on first run.
    public convenience init(url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        var configuration = Configuration()
        // Another process (the MCP bridge) may be writing; wait for it instead of failing.
        configuration.busyMode = .timeout(5)
        // A pool uses WAL, so reads never wait for a write.
        try self.init(DatabasePool(path: url.path, configuration: configuration))
    }

    /// A database that lives in memory, for tests and previews.
    public static func inMemory() throws -> MarginDatabase {
        try MarginDatabase(DatabaseQueue())
    }

    private init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Schema.migrator.migrate(writer)
    }

    /// The current value of `fetch`, then a new one whenever it changes. Ends when the reader stops.
    ///
    /// Only sees writes made through this `MarginDatabase`, not ones from another process.
    func stream<Value: Sendable & Equatable>(
        _ fetch: @escaping @Sendable (Database) throws -> Value
    ) -> AsyncThrowingStream<Value, any Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let observation = ValueObservation.tracking(fetch).removeDuplicates()
            let cancellable = observation.start(
                in: writer,
                scheduling: .task,
                onError: { continuation.finish(throwing: $0) },
                onChange: { continuation.yield($0) }
            )
            continuation.onTermination = { _ in cancellable.cancel() }
        }
    }
}
