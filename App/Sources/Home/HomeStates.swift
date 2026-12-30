import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Which Home a person sees: the first-run welcome, the usual one, or All clear once
/// everything planned for today is checked off (spec H2; Figma 52:7643, 52:7817).
enum HomeState: Equatable {
    case firstRun
    case usual
    /// Today's to-dos are all done; `tomorrow` are due tomorrow.
    case allClear(tomorrow: Int)

    init(_ contents: HomeContents, calendar: Calendar = .autoupdatingCurrent, now: Date = Date()) {
        let hasTasks = contents.lists.contains { $0.total > 0 }
        let hasNotes = !contents.recentNotes.isEmpty || !contents.pinnedNotes.isEmpty
        if !hasTasks, !hasNotes {
            self = .firstRun
        } else if contents.today.isEmpty, !contents.doneToday.isEmpty {
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
            let count = contents.upNext.count { item in
                item.due.map { calendar.isDate($0.date, inSameDayAs: tomorrow) } ?? false
            }
            self = .allClear(tomorrow: count)
        } else {
            self = .usual
        }
    }
}

/// A card that says there's nothing here yet, and how to add the first one.
struct HomeEmptyCard: View {
    let icon: String
    let title: String
    let hint: String

    var body: some View {
        VStack(spacing: 6) {
            Image(icon)
                .foregroundStyle(Color.Margin.textMuted)
            Text(title)
                .marginText(.bodyStrong)
                .foregroundStyle(Color.Margin.textSecondary)
            Text(hint)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 22)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
        .accessibilityElement(children: .combine)
    }
}

/// "All clear": everything planned for today is done.
struct AllClearCard: View {
    let tomorrow: Int
    let onSeeTomorrow: () -> Void
    @Environment(\.marginPalette) private var palette

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(palette.done)
                .frame(width: 40, height: 40)
            Text("All clear")
                .marginText(.title)
                .foregroundStyle(Color.Margin.textPrimary)
            Text(detail)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textMuted)
            Button(action: onSeeTomorrow) {
                Text(tomorrow > 0 ? "See tomorrow →" : "See your lists →")
                    .marginText(.small)
                    .foregroundStyle(palette.accentColor)
            }
            .buttonStyle(.plain)
            .keyTarget(.allClearNext, radius: Size.radiusSm, action: onSeeTomorrow)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
    }

    private var detail: String {
        switch tomorrow {
        case 0: "Nothing left for today."
        case 1: "Nothing left for today. Tomorrow has 1."
        default: "Nothing left for today. Tomorrow has \(tomorrow)."
        }
    }
}
