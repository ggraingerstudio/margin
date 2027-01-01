import Foundation
import Testing
@testable import MarginKit

struct FeedbackTests {
    private func report(_ message: String = "It broke", email: String = "", at seconds: Double = 0) -> FeedbackReport {
        FeedbackReport(
            createdAt: Date(timeIntervalSince1970: seconds),
            kind: .bug,
            message: message,
            email: email,
            app: "Margin 1.0 (12)",
            system: "macOS 27.1",
            device: "Mac16,1 · notch display"
        )
    }

    @Test func onlyTheMessageIsNeeded() {
        #expect(!FeedbackReport.canSend(message: " \n "))
        #expect(FeedbackReport.canSend(message: "Hi"))
        #expect(FeedbackReport.canSend(email: " "))
        #expect(report("  Hi\n").message == "Hi")
        #expect(report(email: "  ").email == nil)
    }

    @Test func theMessageIsMeasuredAsTheServerMeasuresIt() {
        #expect(FeedbackReport.canSend(message: String(repeating: "a", count: 5000)))
        // An emoji is two UTF-16 units.
        #expect(FeedbackReport.isTooLong(message: String(repeating: "👍", count: 2501)))
    }

    @Test(arguments: [("sam@example.com", true), ("sam", false), ("a@b@c", false), ("a b@c", false), ("@c", false)])
    func anAddressIsCheckedBeforeSending(email: String, isFine: Bool) {
        #expect(FeedbackReport.canSend(email: email) == isFine)
    }

    @Test func theRequestHoldsWhatsOnTheFormAndNothingElse() throws {
        let report = report("Line one\nLine two", email: "sam@example.com")
        let body = report.formData(screenshot: Data("JPEG".utf8), boundary: "xyz")
        let text = try #require(String(data: body, encoding: .utf8))
        let names = text.components(separatedBy: "; name=\"").dropFirst().map { $0.prefix { $0 != "\"" } }
        #expect(names == ["id", "kind", "message", "app", "system", "device", "email", "screenshot"])
        #expect(text.contains("name=\"id\"\r\n\r\n\(report.id.uuidString.lowercased())\r\n"))
        #expect(text.contains("\r\n\r\nLine one\nLine two\r\n"))
        #expect(text.hasSuffix("JPEG\r\n--xyz--\r\n"))

        let plain = try #require(String(data: self.report().formData(screenshot: nil, boundary: "x"), encoding: .utf8))
        #expect(!plain.contains("email") && !plain.contains("screenshot"))
    }

    @Test func theServersAnswerDecidesWhatHappensNext() {
        #expect(FeedbackAnswer(status: 201, retryAfter: nil) == .filed)
        #expect(FeedbackAnswer(status: 200, retryAfter: nil) == .filed)
        #expect(FeedbackAnswer(status: 429, retryAfter: "21600") == .later(21600))
        #expect(FeedbackAnswer(status: 503, retryAfter: nil) == .later(FeedbackAnswer.usualWait))
        #expect(FeedbackAnswer(status: 409, retryAfter: "0") == .later(60))
        // Never thrown away.
        #expect(FeedbackAnswer(status: 400, retryAfter: nil) == .later(21600))
    }

    @Test func theOutboxKeepsReportsUntilTheyreRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = FeedbackOutbox(folder: folder)
        #expect(outbox.waiting().isEmpty)

        let (first, second) = (report("First", at: 10.7), report("Second", email: "sam@example.com", at: 20))
        try outbox.save(second, screenshot: nil)
        try outbox.save(first, screenshot: Data([1, 2]))
        try Data("nonsense".utf8).write(to: folder.appendingPathComponent("broken.json"))
        #expect(FeedbackOutbox(folder: folder).waiting() == [first, second])
        #expect(outbox.screenshot(of: first.id) == Data([1, 2]))
        #expect(outbox.screenshot(of: second.id) == nil)

        outbox.remove(first.id)
        #expect(outbox.waiting() == [second])
        #expect(outbox.screenshot(of: first.id) == nil)
    }

    @Test func backFromTheFormGoesToSettings() {
        var router = PanelRouter()
        router.go(to: .feedback)
        #expect(router.current.section == .settings)
        router.back()
        #expect(router.current == .settings)
    }
}
