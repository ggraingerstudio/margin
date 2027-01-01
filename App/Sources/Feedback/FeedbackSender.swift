import Foundation
import MarginKit

/// Posts one report to the server in services/feedback. Nothing else in Margin calls the internet.
enum FeedbackSender {
    /// Nil when there was no answer: offline, or the server can't be reached.
    static func send(_ report: FeedbackReport, screenshot: Data?) async -> FeedbackAnswer? {
        let boundary = UUID().uuidString
        var request = URLRequest(url: address)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        // The usual ones name the Mac's languages and system build, which the form doesn't show.
        request.setValue("Margin", forHTTPHeaderField: "User-Agent")
        request.setValue("*", forHTTPHeaderField: "Accept-Language")

        // No cookies, no cache: nothing is kept between reports.
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let body = report.formData(screenshot: screenshot, boundary: boundary)
        guard let (_, response) = try? await session.upload(for: request, from: body),
              let answer = response as? HTTPURLResponse
        else { return nil }
        return FeedbackAnswer(
            status: answer.statusCode,
            retryAfter: answer.value(forHTTPHeaderField: "Retry-After")
        )
    }

    private static var address: URL {
        #if DEBUG
            // `open Margin.app --args -MarginFeedbackURL http://localhost:8787/v1/reports`
            if let local = UserDefaults.standard.string(forKey: "MarginFeedbackURL").flatMap(URL.init(string:)) {
                return local
            }
        #endif
        return AppInfo.feedback
    }
}
