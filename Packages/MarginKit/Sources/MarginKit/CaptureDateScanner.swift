import Foundation

/// Finds the date and time in a capture line.
struct CaptureDateScanner {
    /// A date phrase starting at some token.
    struct Match {
        /// Start of the day it names.
        var day: Date?
        var time: ClockTime?
        /// An exact moment ("in 2 hours"), which needs no day or time.
        var instant: Date?
        /// How many tokens it covers.
        var count: Int
        /// Also an everyday word ("sun", "sat"), so it needs more evidence to count.
        var isAmbiguous = false
    }

    struct ClockTime: Equatable {
        var hour: Int
        var minute = 0
    }

    struct Result {
        var due: DueDate?
        var ranges: [Range<String.Index>] = []
    }

    let tokens: [CaptureToken]
    let now: Date
    let calendar: Calendar
    let names: CaptureDateNames

    init(tokens: [CaptureToken], now: Date, calendar: Calendar, locale: Locale) {
        self.tokens = tokens
        self.now = now
        self.calendar = calendar
        names = CaptureDateNames(calendar: calendar, locale: locale)
    }

    var today: Date {
        calendar.startOfDay(for: now)
    }

    // MARK: - Scanning

    /// Words that belong to the date after them and leave the title with it.
    private static let leadIns: Set<String> = ["at", "on", "by", "due", "for", "@"]
    /// Words that change what the date after them means. Margin can't express these, so the
    /// phrase stays text.
    private static let blockers: Set<String> = [
        "after", "before", "since", "until", "till", "from", "last", "every", "each", "past",
    ]

    func scan() -> Result {
        var dayFound: (match: Match, tokens: Range<Int>)?
        var timeFound: (match: Match, tokens: Range<Int>)?
        var index = 0
        while index < tokens.count {
            let dayMatch = day(at: index)
            guard let match = dayMatch ?? time(at: index) else {
                index += 1
                continue
            }
            let end = index + match.count
            if let range = accepted(match, at: index) {
                if dayMatch != nil {
                    dayFound = (match, range)
                } else {
                    timeFound = (match, range)
                }
            }
            index = end
        }
        return resolve(day: dayFound, time: timeFound)
    }

    /// The tokens the phrase covers, including lead-ins, or nil when it should stay text.
    private func accepted(_ match: Match, at index: Int) -> Range<Int>? {
        var start = index
        while start > 0, index - start < 2, !tokens[start - 1].hasTrailingPunctuation {
            let word = tokens[start - 1].word
            // "on the 4th of december"
            let isArticle = word == "the" && start == index && tokens[index].word.first?.isNumber == true
            guard isArticle || Self.leadIns.contains(word) else { break }
            start -= 1
        }
        if start > 0, Self.blockers.contains(tokens[start - 1].word), !tokens[start - 1].hasTrailingPunctuation {
            return nil
        }
        let end = index + match.count
        if match.isAmbiguous, start == index, !onlyChipsFollow(end) {
            return nil
        }
        return start ..< end
    }

    /// True when nothing but times, `#lists` and `!priorities` comes after `index`.
    private func onlyChipsFollow(_ index: Int) -> Bool {
        var index = index
        while index < tokens.count {
            if tokens[index].word.hasPrefix("#") || tokens[index].word.hasPrefix("!") {
                index += 1
            } else if Self.leadIns.contains(tokens[index].word), let match = time(at: index + 1) {
                index += 1 + match.count
            } else if let match = time(at: index) {
                index += match.count
            } else {
                return false
            }
        }
        return true
    }

    private func resolve(
        day: (match: Match, tokens: Range<Int>)?,
        time: (match: Match, tokens: Range<Int>)?
    ) -> Result {
        if let day, let instant = day.match.instant {
            return Result(due: DueDate(date: instant, hasTime: true), ranges: [range(of: day.tokens)])
        }
        guard let due = due(day: day?.match.day, time: time?.match.time ?? day?.match.time) else { return Result() }
        let spans = [day?.tokens, time?.tokens].compactMap(\.self).sorted { $0.lowerBound < $1.lowerBound }
        // "tomorrow 4pm" is one chip; "tomorrow call mom 4pm" is two.
        if spans.count == 2, spans[0].upperBound == spans[1].lowerBound {
            return Result(due: due, ranges: [range(of: spans[0].lowerBound ..< spans[1].upperBound)])
        }
        return Result(due: due, ranges: spans.map(range(of:)))
    }

    private func due(day: Date?, time: ClockTime?) -> DueDate? {
        guard let time else {
            return day.map { DueDate(date: $0, hasTime: false) }
        }
        if let day {
            return moment(time, on: day).map { DueDate(date: $0, hasTime: true) }
        }
        // A time alone is the next time the clock shows it.
        guard let todayAtTime = moment(time, on: today) else { return nil }
        if todayAtTime > now {
            return DueDate(date: todayAtTime, hasTime: true)
        }
        return adding(1, .day, to: today).flatMap { moment(time, on: $0) }.map { DueDate(date: $0, hasTime: true) }
    }

    private func range(of tokenRange: Range<Int>) -> Range<String.Index> {
        tokens[tokenRange.lowerBound].range.lowerBound ..< tokens[tokenRange.upperBound - 1].range.upperBound
    }

    // MARK: - Helpers for matching

    /// The word `offset` tokens after `index`, or nil if punctuation or the end comes first.
    func word(_ index: Int, _ offset: Int = 0) -> String? {
        guard index + offset < tokens.count else { return nil }
        for position in index ..< index + offset where tokens[position].hasTrailingPunctuation {
            return nil
        }
        return tokens[index + offset].word
    }

    func adding(_ value: Int, _ unit: Calendar.Component, to date: Date) -> Date? {
        calendar.date(byAdding: unit, value: value, to: date)
    }

    private func moment(_ time: ClockTime, on day: Date) -> Date? {
        calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day)
    }
}

/// Weekday and month names, in English and in the person's own language.
struct CaptureDateNames {
    /// Name → weekday, 1 = Sunday.
    private(set) var weekdays: [String: Int] = [
        "sunday": 1, "sun": 1, "monday": 2, "mon": 2, "tuesday": 3, "tue": 3, "tues": 3,
        "wednesday": 4, "wed": 4, "weds": 4, "thursday": 5, "thu": 5, "thur": 5, "thurs": 5,
        "friday": 6, "fri": 6, "saturday": 7, "sat": 7,
    ]
    /// Name → month, 1 = January.
    private(set) var months: [String: Int] = [
        "january": 1, "jan": 1, "february": 2, "feb": 2, "march": 3, "mar": 3, "april": 4, "apr": 4,
        "may": 5, "june": 6, "jun": 6, "july": 7, "jul": 7, "august": 8, "aug": 8,
        "september": 9, "sep": 9, "sept": 9, "october": 10, "oct": 10, "november": 11, "nov": 11,
        "december": 12, "dec": 12,
    ]
    /// Short names that are also words. Other languages' short names all count as ambiguous.
    private(set) var ambiguousWeekdays: Set<String> = ["sun", "sat", "wed"]

    init(calendar: Calendar, locale: Locale) {
        guard locale.language.languageCode?.identifier != "en" else { return }
        var calendar = calendar
        calendar.locale = locale
        add(calendar.weekdaySymbols, to: \.weekdays)
        add(calendar.monthSymbols, to: \.months)
        add(calendar.shortMonthSymbols, to: \.months)
        for (offset, symbol) in calendar.shortWeekdaySymbols.enumerated() {
            let name = Self.clean(symbol)
            guard name.count > 1, weekdays[name] == nil else { continue }
            weekdays[name] = offset + 1
            ambiguousWeekdays.insert(name)
        }
    }

    private mutating func add(_ symbols: [String], to names: WritableKeyPath<Self, [String: Int]>) {
        for (offset, symbol) in symbols.enumerated() {
            let name = Self.clean(symbol)
            if name.count > 1, self[keyPath: names][name] == nil {
                self[keyPath: names][name] = offset + 1
            }
        }
    }

    private static func clean(_ symbol: String) -> String {
        CaptureToken.fold(symbol).trimmingCharacters(in: .punctuationCharacters)
    }
}
