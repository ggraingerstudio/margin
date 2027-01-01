import Foundation

/// When to save what's being typed: 300 ms after the first change that isn't saved, however much
/// more is typed meanwhile, so a crash or a force quit takes no more than that (spec § Quality bar).
@MainActor
final class Autosave {
    private var pending: Task<Void, Never>?

    /// Call on every change.
    func typed(save: @escaping @MainActor () -> Void) {
        guard pending == nil else { return }
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.pending = nil
            save()
        }
    }

    func cancel() {
        pending?.cancel()
        pending = nil
    }
}

/// What's typed but not added yet, kept on this Mac for the next launch: Home's field,
/// "Add a task" in each list, and feedback. Once it's added or sent it goes from here.
@MainActor
enum Drafts {
    private static let captureKey = "draft.capture"
    private static let newTasksKey = "draft.newTasks"
    private static let feedbackKey = "draft.feedback"

    static var capture: String {
        get { isKept ? UserDefaults.standard.string(forKey: captureKey) ?? "" : "" }
        set { keep(newValue.isEmpty ? nil : newValue, captureKey) }
    }

    static var feedback: String {
        get { isKept ? UserDefaults.standard.string(forKey: feedbackKey) ?? "" : "" }
        set { keep(newValue.isEmpty ? nil : newValue, feedbackKey) }
    }

    static var newTasks: [UUID: String] {
        get {
            let saved = isKept ? UserDefaults.standard.dictionary(forKey: newTasksKey) as? [String: String] : nil
            return Dictionary(uniqueKeysWithValues: (saved ?? [:]).compactMap { key, text in
                UUID(uuidString: key).map { ($0, text) }
            })
        }
        set {
            let filled = newValue.filter { !$0.value.isEmpty }
            let saved = Dictionary(uniqueKeysWithValues: filled.map { ($0.key.uuidString, $0.value) })
            keep(saved.isEmpty ? nil : saved, newTasksKey)
        }
    }

    /// Writes what's waiting. Before Margin quits.
    static func flush() {
        autosave.cancel()
        for (key, value) in waiting {
            if let value {
                UserDefaults.standard.set(value, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        waiting = [:]
    }

    private static let autosave = Autosave()
    private static var waiting: [String: Any?] = [:]

    private static func keep(_ value: Any?, _ key: String) {
        guard isKept else { return }
        waiting.updateValue(value, forKey: key)
        autosave.typed { flush() }
    }

    /// Sample data is thrown away, and so are its drafts.
    static var isKept: Bool {
        #if DEBUG
            !UserDefaults.standard.bool(forKey: "MarginSampleData")
        #else
            true
        #endif
    }
}
