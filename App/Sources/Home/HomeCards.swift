import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Recent or pinned notes: title, age and the first line.
struct NotesCard: View {
    let title: String
    let notes: [NoteSummary]
    let onOpen: (NoteSummary) -> Void

    var body: some View {
        HomeCard(title: title) {
            EmptyView()
        } content: {
            if notes.isEmpty {
                HomeHint(text: "No notes yet")
            }
            ForEach(notes) { note in
                Button { onOpen(note) } label: { row(note) }
                    .buttonStyle(HomeRowStyle())
                    .keyTarget(.note(note.id)) { onOpen(note) }
            }
        }
    }

    private func row(_ note: NoteSummary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top, spacing: 6) {
                Text(note.title.isEmpty ? "Untitled" : note.title)
                    .marginText(.bodyStrong)
                    .foregroundStyle(Color.Margin.textPrimary)
                Spacer(minLength: 0)
                TimelineView(.everyMinute) { context in
                    Text(DateLabels.age(
                        note.updatedAt,
                        now: context.date,
                        calendar: .autoupdatingCurrent,
                        locale: .autoupdatingCurrent
                    ))
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textDim)
                }
            }
            .frame(height: 18)
            Text(note.previewLine.isEmpty ? " " : note.previewLine)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(height: 17)
                .accessibilityHidden(note.previewLine.isEmpty)
        }
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
    }
}

/// The first three lists, with how far along each one is.
struct ListsCard: View {
    let lists: [ListProgress]
    let onOpen: (ListProgress) -> Void

    var body: some View {
        HomeCard(title: "Lists") {
            EmptyView()
        } content: {
            if lists.isEmpty {
                HomeHint(text: "No lists yet")
            }
            ForEach(lists) { list in
                Button { onOpen(list) } label: { row(list) }
                    .buttonStyle(HomeRowStyle())
                    .keyTarget(.list(list.id)) { onOpen(list) }
                    .accessibilityLabel("\(list.list.title), \(list.done) of \(list.total) done")
            }
        }
    }

    private func row(_ list: ListProgress) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                Text([list.list.emoji, list.list.title].compactMap(\.self).joined(separator: " "))
                    .marginText(.body)
                    .foregroundStyle(Color.Margin.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(list.done)/\(list.total)")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textDim)
            }
            .frame(height: 18)
            ProgressBar(value: list.total > 0 ? Double(list.done) / Double(list.total) : 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
    }
}

/// A thin bar. At zero it still shows a 2 pt sliver, as in Figma.
struct ProgressBar: View {
    @Environment(\.marginPalette) private var palette
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(palette.accentColor)
                .frame(width: max(2, proxy.size.width * value))
        }
        .frame(height: 3)
        .background(Color.Margin.borderRule, in: Capsule())
    }
}
