import Foundation

/// What someone wrote in Send feedback, and the few facts that go with it. Everything here is
/// on the form, so nothing is sent that the person didn't see (docs/decisions/0009).
public struct FeedbackReport: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable {
        case bug
        case idea
        case question
    }

    /// Random, and kept when retrying, so a report is filed once. It says nothing about who sent it.
    public let id: UUID
    public let createdAt: Date
    public var kind: Kind
    public var message: String
    public var email: String?
    /// "Margin 1.0 (12)"
    public var app: String
    /// "macOS 27.1"
    public var system: String
    /// "Mac16,1 · notch display"
    public var device: String

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: Kind,
        message: String,
        email: String,
        app: String,
        system: String,
        device: String
    ) {
        self.id = id
        // To the second, which is all the saved file keeps.
        self.createdAt = Date(timeIntervalSince1970: createdAt.timeIntervalSince1970.rounded(.down))
        self.kind = kind
        self.message = Self.trimmed(message)
        let email = Self.trimmed(email)
        self.email = email.isEmpty ? nil : email
        self.app = app
        self.system = system
        self.device = device
    }
}

// MARK: - What the server takes (services/feedback)

public extension FeedbackReport {
    static let maxMessageLength = 5000
    static let maxScreenshotBytes = 5 * 1024 * 1024

    /// Something is written, and it isn't too long.
    static func canSend(message: String) -> Bool {
        let message = trimmed(message)
        return !message.isEmpty && !isTooLong(message: message)
    }

    static func isTooLong(message: String) -> Bool {
        // The server counts in UTF-16, as JavaScript does.
        trimmed(message).utf16.count > maxMessageLength
    }

    /// Empty is fine: the address is optional.
    static func canSend(email: String) -> Bool {
        let email = trimmed(email)
        guard !email.isEmpty else { return true }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && parts.allSatisfy { !$0.isEmpty } && !email.contains(where: \.isWhitespace)
            && email.utf16.count <= 254
    }

    /// The body of the request, as `multipart/form-data`. `screenshot` is a JPEG.
    func formData(screenshot: Data?, boundary: String) -> Data {
        var fields = [
            ("id", id.uuidString.lowercased()),
            ("kind", kind.rawValue),
            ("message", message),
            ("app", app),
            ("system", system),
            ("device", device),
        ]
        if let email {
            fields.append(("email", email))
        }
        var body = Data()
        for (name, value) in fields {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }
        if let screenshot {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"screenshot\"; ".utf8))
            body.append(Data("filename=\"screenshot.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
            body.append(screenshot)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        return body
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// What to do after the server answered.
public enum FeedbackAnswer: Equatable, Sendable {
    /// It's filed, now or by an earlier try.
    case filed
    /// Keep the report and send it again after this many seconds.
    case later(TimeInterval)

    public init(status: Int, retryAfter: String?) {
        switch status {
        case 200, 201:
            self = .filed
        case 409, 429, 500...:
            let wait = retryAfter.flatMap(TimeInterval.init) ?? Self.usualWait
            self = .later(min(max(wait, 60), 24 * 60 * 60))
        default:
            // Trying soon won't help. Keep what the person wrote, in case the server is fixed.
            self = .later(6 * 60 * 60)
        }
    }

    /// When the server didn't say, or didn't answer.
    public static let usualWait: TimeInterval = 15 * 60
}
