import Foundation

/// The phrases the scanner knows. Each function looks at the tokens starting at `index`.
extension CaptureDateScanner {
    // MARK: - Days

    func day(at index: Int) -> Match? {
        guard let word = word(index) else { return nil }
        let match = relativeDay(word, at: index)
            ?? inPhrase(at: index)
            ?? weekday(at: index)
            ?? nextOrThis(at: index)
            ?? monthDay(at: index)
            ?? isoDay(word)
        return match.map { withPartOfDay($0, at: index) }
    }

    private func relativeDay(_ word: String, at index: Int) -> Match? {
        switch word {
        case "today":
            return Match(day: today, count: 1)
        case "tonight":
            // Already past 8 pm: due today, with no time that would make it overdue at once.
            let evening = ClockTime(hour: 20)
            return Match(day: today, time: calendar.component(.hour, from: now) < 20 ? evening : nil, count: 1)
        case "tomorrow", "tmrw", "tmr", "tmw", "tomo":
            return Match(day: adding(1, .day, to: today), count: 1)
        case "day" where self.word(index, 1) == "after" && self.word(index, 2) == "tomorrow":
            return Match(day: adding(2, .day, to: today), count: 3)
        default:
            return nil
        }
    }

    /// "tomorrow morning", "fri night".
    private func withPartOfDay(_ match: Match, at index: Int) -> Match {
        guard match.instant == nil, match.time == nil, let next = word(index, match.count),
              let time = Self.partsOfDay[next]
        else { return match }
        var match = match
        match.time = time
        match.count += 1
        match.isAmbiguous = false
        return match
    }

    private static let partsOfDay: [String: ClockTime] = [
        "morning": ClockTime(hour: 9),
        "afternoon": ClockTime(hour: 15),
        "evening": ClockTime(hour: 18),
        "night": ClockTime(hour: 20),
    ]

    /// The next one after today: "fri" typed on a Friday means a week from now.
    private func weekday(at index: Int) -> Match? {
        guard let word = word(index), let weekday = names.weekdays[word] else { return nil }
        // "fri dec 4" and "Fri, Dec 4": the date decides.
        if let date = monthDay(at: index + 1) {
            return Match(day: date.day, count: date.count + 1)
        }
        let ahead = (weekday - calendar.component(.weekday, from: now) + 7) % 7
        return Match(
            day: adding(ahead == 0 ? 7 : ahead, .day, to: today),
            count: 1,
            isAmbiguous: names.ambiguousWeekdays.contains(word)
        )
    }

    private func nextOrThis(at index: Int) -> Match? {
        guard let first = word(index), first == "next" || first == "this", let second = word(index, 1) else {
            return nil
        }
        let isNext = first == "next"
        // Weeks start on Monday here whatever the calendar says, so "next sun" on a Tuesday
        // is never the Sunday five days away.
        let daysSinceMonday = (calendar.component(.weekday, from: now) + 5) % 7
        let monday = adding((isNext ? 7 : 0) - daysSinceMonday, .day, to: today)

        if let weekday = names.weekdays[second] {
            let day = monday.flatMap { adding((weekday + 5) % 7, .day, to: $0) }
            // "this mon" on a Tuesday can only mean the coming one.
            return day.flatMap { $0 < today ? adding(7, .day, to: $0) : $0 }.map { Match(day: $0, count: 2) }
        }
        switch second {
        case "week" where isNext:
            return Match(day: monday, count: 2)
        case "weekend":
            let saturday = monday.flatMap { adding(5, .day, to: $0) }
            return Match(day: saturday.map { max($0, today) }, count: 2)
        case "month" where isNext:
            let month = calendar.dateInterval(of: .month, for: now)
            return month.map { Match(day: $0.end, count: 2) }
        case "morning", "afternoon", "evening":
            return isNext ? nil : Match(day: today, time: Self.partsOfDay[second], count: 2)
        default:
            return nil
        }
    }

    // MARK: - "in 2 weeks"

    private static let units: [String: Calendar.Component] = [
        "minute": .minute, "minutes": .minute, "min": .minute, "mins": .minute, "m": .minute,
        "hour": .hour, "hours": .hour, "hr": .hour, "hrs": .hour, "h": .hour,
        "day": .day, "days": .day, "d": .day,
        "week": .weekOfYear, "weeks": .weekOfYear, "wk": .weekOfYear, "wks": .weekOfYear, "w": .weekOfYear,
        "month": .month, "months": .month, "year": .year, "years": .year,
    ]

    private static let numbers: [String: Int] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10,
    ]

    private func inPhrase(at index: Int) -> Match? {
        guard word(index) == "in", let amount = word(index, 1) else { return nil }
        // "in 2w"
        let digits = amount.prefix(while: \.isASCIIDigit)
        if !digits.isEmpty, let unit = Self.units[String(amount.dropFirst(digits.count))] {
            return offset(Int(digits), unit, count: 2)
        }
        guard let unitWord = word(index, 2), let unit = Self.units[unitWord], unitWord.count > 1 else { return nil }
        return offset(Self.numbers[amount] ?? (digits.count == amount.count ? Int(amount) : nil), unit, count: 3)
    }

    private func offset(_ value: Int?, _ unit: Calendar.Component, count: Int) -> Match? {
        guard let value, (1 ... 999).contains(value) else { return nil }
        if unit == .minute || unit == .hour {
            return adding(value, unit, to: now).map { Match(instant: $0, count: count) }
        }
        return adding(value, unit, to: today).map { Match(day: $0, count: count) }
    }

    // MARK: - "dec 4"

    /// "dec 4", "4 dec", "4th of december", each with an optional year.
    private func monthDay(at index: Int) -> Match? {
        guard let first = word(index), let second = word(index, 1) else { return nil }
        var month: Int?
        var day: Int?
        var count = 2
        if let named = names.months[first] {
            (month, day) = (named, Self.dayNumber(second))
        } else if second == "of" {
            (month, day) = (word(index, 2).flatMap { names.months[$0] }, Self.dayNumber(first))
            count = 3
        } else {
            (month, day) = (names.months[second], Self.dayNumber(first))
        }
        guard let month, let day else { return nil }
        // The year may follow a comma: "Dec 4, 2027".
        if index + count < tokens.count, let year = Self.year(tokens[index + count].word) {
            return date(year, month, day).map { Match(day: $0, count: count + 1) }
        }
        return upcoming(month: month, day: day).map { Match(day: $0, count: count) }
    }

    /// The next time this date comes around. February 29 can take 8 years.
    private func upcoming(month: Int, day: Int) -> Date? {
        let year = calendar.component(.year, from: now)
        return (year ... year + 8).lazy.compactMap { date($0, month, day) }.first { $0 >= today }
    }

    /// nil for dates that don't exist, such as February 30.
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date? {
        let wanted = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: wanted) else { return nil }
        return calendar.dateComponents([.year, .month, .day], from: date) == wanted
            ? calendar.startOfDay(for: date)
            : nil
    }

    /// "2026-12-04".
    private func isoDay(_ word: String) -> Match? {
        let parts = word.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        return date(year, month, day).map { Match(day: $0, count: 1) }
    }

    /// "4", "4th", "22nd".
    private static func dayNumber(_ word: String) -> Int? {
        let digits = word.prefix(while: \.isASCIIDigit)
        guard (1 ... 2).contains(digits.count), let day = Int(digits), (1 ... 31).contains(day),
              ["", "st", "nd", "rd", "th"].contains(word.dropFirst(digits.count))
        else { return nil }
        return day
    }

    private static func year(_ word: String) -> Int? {
        guard word.count == 4, word.allSatisfy(\.isASCIIDigit), let year = Int(word), (2000 ... 2199).contains(year)
        else { return nil }
        return year
    }

    // MARK: - Times

    func time(at index: Int) -> Match? {
        guard let word = word(index) else { return nil }
        switch word {
        case "noon": return Match(time: ClockTime(hour: 12), count: 1)
        case "eod": return Match(time: ClockTime(hour: 17), count: 1)
        default: break
        }
        for (suffix, isPM) in Self.meridiems where word.hasSuffix(suffix) {
            return clock(String(word.dropLast(suffix.count)), isPM: isPM).map { Match(time: $0, count: 1) }
        }
        // "4 pm"
        if let next = self.word(index, 1), let meridiem = Self.meridiems.first(where: { $0.0 == next }) {
            return clock(word, isPM: meridiem.1).map { Match(time: $0, count: 2) }
        }
        // "16:00". A bare number is never a time.
        return word.contains(":") ? clock(word, isPM: nil).map { Match(time: $0, count: 1) } : nil
    }

    private static let meridiems: [(String, Bool)] = [("am", false), ("pm", true), ("a.m.", false), ("p.m.", true)]

    /// `isPM` is nil on the 24-hour clock.
    private func clock(_ text: String, isPM: Bool?) -> ClockTime? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (1 ... 2).contains(parts.count), (1 ... 2).contains(parts[0].count),
              parts.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }), let hour = Int(parts[0])
        else { return nil }
        var minute = 0
        if parts.count == 2 {
            guard parts[1].count == 2, let value = Int(parts[1]), value < 60 else { return nil }
            minute = value
        }
        guard let isPM else {
            return hour < 24 ? ClockTime(hour: hour, minute: minute) : nil
        }
        guard (1 ... 12).contains(hour) else { return nil }
        return ClockTime(hour: hour % 12 + (isPM ? 12 : 0), minute: minute)
    }
}

private extension Character {
    var isASCIIDigit: Bool {
        isASCII && isNumber
    }
}
