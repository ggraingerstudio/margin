import AppKit
import MarginKit
import MarginStore
import Network
import Observation
import UniformTypeIdentifiers

/// The Send feedback form, and the reports waiting to be sent. This is the only thing in Margin
/// that leaves the Mac, and only after Send is pressed (docs/decisions/0009).
@MainActor
@Observable
final class FeedbackModel {
    var kind = FeedbackReport.Kind.bug
    var message = Drafts.feedback {
        didSet { Drafts.feedback = message }
    }

    var email = ""
    /// A JPEG, already shrunk: exactly what would be sent.
    private(set) var screenshot: Data?
    private(set) var screenshotError: String?
    /// The file dialog is open, so clicks and keys belong to it.
    private(set) var isChoosingFile = false
    private(set) var waiting: [FeedbackReport] = []
    private(set) var isSending = false

    /// The file dialog closed, so the panel can take the keyboard back.
    @ObservationIgnored var onDialogClosed: () -> Void = {}

    private let shell: NotchModel
    @ObservationIgnored private let outbox = FeedbackOutbox(folder: FeedbackModel.folder)
    @ObservationIgnored private let network = NWPathMonitor()
    @ObservationIgnored private var isOnline = true
    /// The server asked to be left alone until then.
    @ObservationIgnored private var notBefore = Date.distantPast
    @ObservationIgnored private var retry: Task<Void, Never>?
    /// The report written last, until its first try is over and it gets a message.
    @ObservationIgnored private var justWritten: FeedbackReport.ID?

    init(shell: NotchModel) {
        self.shell = shell
    }

    /// Sends what an earlier launch left behind, now or once the Mac is online.
    func start() {
        waiting = outbox.waiting()
        network.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            Task { @MainActor in self?.networkChanged(isOnline: isOnline) }
        }
        network.start(queue: .main)
    }

    // MARK: - What goes with a report

    let app = "Margin \(AppInfo.version) (\(AppInfo.build))"

    let system: String = {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let patch = version.patchVersion == 0 ? "" : ".\(version.patchVersion)"
        return "macOS \(version.majorVersion).\(version.minorVersion)\(patch)"
    }()

    var device: String {
        "\(Self.macModel) · \(shell.geometry.hasNotch ? "notch display" : "display without a notch")"
    }

    /// "Mac16,1"
    private static let macModel: String = {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "Mac" }
        var model = [UInt8](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &model, &size, nil, 0) == 0 else { return "Mac" }
        return String(bytes: model.prefix { $0 != 0 }, encoding: .utf8) ?? "Mac"
    }()

    // MARK: - The form

    var isMessageTooLong: Bool {
        FeedbackReport.isTooLong(message: message)
    }

    var isEmailFine: Bool {
        FeedbackReport.canSend(email: email)
    }

    var canSend: Bool {
        FeedbackReport.canSend(message: message) && isEmailFine
    }

    /// Saves the report, goes back to Settings and sends it from there. False if it can't be sent
    /// yet, or couldn't be saved; then the form keeps everything.
    @discardableResult
    func send() -> Bool {
        guard canSend else { return false }
        let report = FeedbackReport(
            kind: kind,
            message: message,
            email: email,
            app: app,
            system: system,
            device: device
        )
        do {
            try outbox.save(report, screenshot: screenshot)
        } catch {
            shell.toasts.show("Couldn't save your feedback: \(error.localizedDescription)", icon: .none)
            return false
        }
        clear()
        waiting = outbox.waiting()
        // Pressing Send asks for a try now, whatever the last answer was.
        notBefore = .distantPast
        justWritten = report.id
        Task { await sendWaiting() }
        return true
    }

    func clear() {
        kind = .bug
        message = ""
        email = ""
        removeScreenshot()
    }

    func removeScreenshot() {
        screenshot = nil
        screenshotError = nil
    }

    // MARK: - Screenshot

    /// Takes the picture on the clipboard. False if there's none, so text pastes as usual.
    func pasteScreenshot() -> Bool {
        let pasteboard = NSPasteboard.general
        let images: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        if let file = pasteboard.readObjects(forClasses: [NSURL.self], options: images)?.first as? URL {
            attach { try? Data(contentsOf: file) }
            return true
        }
        guard pasteboard.string(forType: .string) == nil,
              let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
        else { return false }
        attach { data }
        return true
    }

    func chooseScreenshot() {
        guard !isChoosingFile else { return }
        let dialog = NSOpenPanel()
        dialog.allowedContentTypes = [.image]
        dialog.message = "Choose a screenshot to send with your feedback"
        dialog.prompt = "Add"
        // Margin's own panel sits above the menu bar, and the dialog has to be above that.
        dialog.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        let previousApp = NSWorkspace.shared.frontmostApplication
        isChoosingFile = true
        NSApp.activate()
        dialog.begin { [weak self] response in
            MainActor.assumeIsolated {
                // Back to the app they were in, as when the panel closes.
                previousApp?.activate()
                self?.isChoosingFile = false
                self?.onDialogClosed()
                guard response == .OK, let file = dialog.url else { return }
                self?.attach { try? Data(contentsOf: file) }
            }
        }
    }

    private func attach(_ read: @escaping @Sendable () -> Data?) {
        screenshotError = nil
        Task {
            let jpeg = await Task.detached { read().flatMap(ScreenshotEncoder.jpeg) }.value
            screenshot = jpeg
            screenshotError = jpeg == nil ? "Margin couldn't read that picture" : nil
        }
    }

    // MARK: - Sending

    /// For the row in Settings: nil when nothing is waiting.
    var status: String? {
        guard !waiting.isEmpty else { return nil }
        return isSending ? "Sending…" : "\(waiting.count) waiting to send"
    }

    /// Once a try has started it may have arrived, so it's too late to cancel.
    var canCancel: Bool {
        !waiting.isEmpty && !isSending
    }

    func cancelWaiting() {
        guard canCancel else { return }
        waiting.forEach { outbox.remove($0.id) }
        retry?.cancel()
        retry = nil
        waiting = outbox.waiting()
    }

    private func cancel(_ id: FeedbackReport.ID) {
        guard canCancel else { return }
        outbox.remove(id)
        waiting = outbox.waiting()
        shell.toasts.show("Canceled. Nothing was sent.", icon: .none)
    }

    private func networkChanged(isOnline: Bool) {
        let wasOnline = self.isOnline
        self.isOnline = isOnline
        guard isOnline, !waiting.isEmpty, Date() >= notBefore else { return }
        // The first call comes at launch; after that, only coming back online matters.
        guard !wasOnline || retry == nil else { return }
        Task { await sendWaiting() }
    }

    /// Tries each waiting report once.
    private func sendWaiting() async {
        // A round already going on picks up a new report too.
        guard !isSending else { return }
        isSending = true
        retry?.cancel()
        retry = nil
        var wait: TimeInterval?
        var tried: Set<FeedbackReport.ID> = []
        while let report = waiting.first(where: { !tried.contains($0.id) }) {
            tried.insert(report.id)
            switch await FeedbackSender.send(report, screenshot: outbox.screenshot(of: report.id)) {
            case .filed:
                outbox.remove(report.id)
            case let .later(seconds):
                wait = max(wait ?? 0, seconds)
                notBefore = Date(timeIntervalSinceNow: seconds)
            case nil:
                wait = max(wait ?? 0, FeedbackAnswer.usualWait)
            }
            waiting = outbox.waiting()
        }
        isSending = false
        if let wait {
            tryAgain(in: wait)
        }
        if let justWritten {
            self.justWritten = nil
            announce(justWritten)
        }
    }

    private func announce(_ id: FeedbackReport.ID) {
        guard waiting.contains(where: { $0.id == id }) else {
            return shell.toasts.show("Sent. Thank you.")
        }
        shell.toasts.show(
            isOnline ? "Saved. Margin will try again soon." : "Saved. It sends when you’re back online.",
            icon: .none,
            action: .init(title: "Cancel") { [weak self] in self?.cancel(id) }
        )
    }

    private func tryAgain(in seconds: TimeInterval) {
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.retry = nil
            await self?.sendWaiting()
        }
    }

    /// Beside the database, and thrown away with sample data.
    private static let folder: URL = {
        let temporary = FileManager.default.temporaryDirectory
        guard Drafts.isKept, let database = try? MarginStore.defaultDatabaseURL() else {
            return temporary.appendingPathComponent("MarginFeedback-\(UUID().uuidString)")
        }
        return database.deletingLastPathComponent().appendingPathComponent("Feedback", isDirectory: true)
    }()
}
