import Foundation

/// Short dates for rows and toasts.
public enum DateLabels {
    /// "Today", "Tomorrow 9:00 AM", "Fri" within a week, "Dec 4" after that.
    public static func due(_ due: DueDate, now: Date, calendar: Calendar, locale: Locale) -> String {
        let day = switch days(from: now, to: due.date, calendar: calendar) {
        case 0: "Today"
        case 1: "Tomorrow"
        case 2 ... 6: format(due.date, style(calendar, locale).weekday(.abbreviated))
        default: format(due.date, style(calendar, locale).month(.abbreviated).day())
        }
        guard due.hasTime else { return day }
        return day + " " + format(due.date, style(calendar, locale).hour().minute())
    }

    /// "Fri, Dec 11", or "Mon, Dec 7, 9:00 AM".
    public static func full(_ due: DueDate, calendar: Calendar, locale: Locale) -> String {
        let day = style(calendar, locale).weekday(.abbreviated).month(.abbreviated).day()
        let label = format(due.date, day)
        return due.hasTime ? label + ", " + format(due.date, style(calendar, locale).hour().minute()) : label
    }

    /// How long ago, as small as it goes: "now", "2m", "1h", "Sun", "Dec 1".
    public static func age(_ date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        let seconds = now.timeIntervalSince(date)
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(Int(seconds / 60))m"
        case ..<86400: return "\(Int(seconds / 3600))h"
        default:
            let isThisWeek = days(from: date, to: now, calendar: calendar) < 7
            let base = style(calendar, locale)
            return format(date, isThisWeek ? base.weekday(.abbreviated) : base.month(.abbreviated).day())
        }
    }

    private static func days(from start: Date, to end: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: start)
        return calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: end)).day ?? 0
    }

    private static func style(_ calendar: Calendar, _ locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    private static func format(_ date: Date, _ style: Date.FormatStyle) -> String {
        // Newer systems put a narrow no-break space before AM and PM, which our fonts lack.
        date.formatted(style).replacingOccurrences(of: "\u{202F}", with: " ")
    }
}
