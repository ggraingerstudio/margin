import Foundation

/// A date offered while setting a task's due date.
public struct DueSuggestion: Equatable, Sendable {
    /// Nil removes the date.
    public var due: DueDate?
    /// "Fri, Dec 11".
    public var label: String
    /// The words that mean it: "next week", or what was typed.
    public var detail: String
}

public enum DueSuggestions {
    /// Offered before anything is typed, and after the typed date.
    private static let phrases = ["today", "tomorrow", "friday", "next week"]

    /// What `typed` means, then a few common dates. Empty when `typed` isn't a date, so ↵ can't
    /// pick one that wasn't asked for.
    public static func list(
        typed: String,
        current: DueDate?,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> [DueSuggestion] {
        func suggestion(_ phrase: String) -> DueSuggestion? {
            // The parser wants a title in front of the date.
            let result = CaptureParser.parse("x " + phrase, now: now, calendar: calendar, locale: locale)
            guard result.title == "x", let due = result.due else { return nil }
            return DueSuggestion(
                due: due,
                label: DateLabels.full(due, calendar: calendar, locale: locale),
                detail: phrase
            )
        }

        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        var found: [DueSuggestion] = []
        if !typed.isEmpty {
            guard let first = suggestion(typed) else { return [] }
            found.append(first)
        }
        for other in phrases.compactMap(suggestion) where !found.contains(where: { $0.due == other.due }) {
            found.append(other)
        }
        found = Array(found.prefix(typed.isEmpty ? 4 : 3))
        if current != nil {
            found.append(DueSuggestion(due: nil, label: "No date", detail: ""))
        }
        return found
    }
}
