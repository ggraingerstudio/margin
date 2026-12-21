import Foundation
import GRDB
import MarginKit

/// Local storage for Margin. The schema and migrations land in GGS-96.
public enum MarginStore {
    /// `~/Library/Application Support/Margin/margin.sqlite`, shared by the app and the MCP server.
    public static func defaultDatabaseURL(fileManager: FileManager = .default) throws -> URL {
        try fileManager
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Margin", isDirectory: true)
            .appendingPathComponent("margin.sqlite")
    }
}
