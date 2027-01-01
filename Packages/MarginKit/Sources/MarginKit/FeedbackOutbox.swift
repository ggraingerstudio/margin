import Foundation

/// Reports that haven't been filed yet, as files on this Mac. Each one is saved before the first
/// try and removed once it's filed or canceled, so quitting or losing the connection loses nothing.
public struct FeedbackOutbox: Sendable {
    private let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// The oldest first. A file that can't be read is left alone.
    public func waiting() -> [FeedbackReport] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? Self.decoder.decode(FeedbackReport.self, from: Data(contentsOf: $0)) }
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }

    public func screenshot(of id: FeedbackReport.ID) -> Data? {
        try? Data(contentsOf: screenshotFile(id))
    }

    public func save(_ report: FeedbackReport, screenshot: Data?) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // The screenshot first: once the report is there, it may be sent.
        try screenshot?.write(to: screenshotFile(report.id), options: .atomic)
        do {
            try Self.encoder.encode(report).write(to: reportFile(report.id), options: .atomic)
        } catch {
            remove(report.id)
            throw error
        }
    }

    public func remove(_ id: FeedbackReport.ID) {
        try? FileManager.default.removeItem(at: reportFile(id))
        try? FileManager.default.removeItem(at: screenshotFile(id))
    }

    private func reportFile(_ id: FeedbackReport.ID) -> URL {
        folder.appendingPathComponent("\(id.uuidString).json")
    }

    private func screenshotFile(_ id: FeedbackReport.ID) -> URL {
        folder.appendingPathComponent("\(id.uuidString).jpg")
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
