import OSLog

/// Marks how long the panel takes from being asked to open to having the cursor in a field, for
/// Instruments (spec § Quality bar: under 150 ms). Costs nothing while nobody is recording.
@MainActor
final class OpeningSignpost {
    private let signposter = OSSignposter(subsystem: "studio.ggrainger.margin", category: "panel")
    private var interval: OSSignpostIntervalState?

    func begin() {
        end()
        interval = signposter.beginInterval("Open to typing")
    }

    /// Does nothing if it already ended.
    func end() {
        guard let interval else { return }
        signposter.endInterval("Open to typing", interval)
        self.interval = nil
    }
}
