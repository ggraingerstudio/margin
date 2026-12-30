import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Search (Figma N3.1 51:6592): the field, then NOTES and TO-DOS, best match first.
struct SearchView: View {
    @Bindable var model: SearchModel
    let onOpenNote: (UUID) -> Void
    let onOpenList: (UUID) -> Void
    @Environment(\.marginPalette) private var palette
    @Environment(KeySelection.self) private var keys
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field
            if model.trimmed.isEmpty {
                hint("Notes and to-dos. Start with # to find a tag.")
            } else if model.answered != nil, model.isEmpty {
                hint("Nothing has “\(model.trimmed)” in it.")
            } else {
                results
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .padding(.bottom, 8)
        .onAppear {
            model.reset()
            isFocused = true
            keys.select(.searchField)
        }
        .onChange(of: keys.selected) { _, selected in
            if selected == .searchField {
                isFocused = true
            }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(decorative: "icon-search")
                .foregroundStyle(Color.Margin.textMuted)
            TextField(
                "Search",
                text: $model.query,
                prompt: Text("Search notes and to-dos").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(palette.accentColor)
            .focused($isFocused)
            .onSubmit(openFirst)
            .accessibilityLabel("Search")
            Text("esc")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isFocused ? palette.accentColor : Color.Margin.borderRule, lineWidth: 1)
        }
        .keyTarget(.searchField, radius: 10, showsRing: false) { isFocused = true }
    }

    @ViewBuilder
    private var results: some View {
        if !model.notes.isEmpty {
            section("Notes", count: model.notes.count)
            VStack(spacing: 2) {
                ForEach(model.notes) { note in
                    Button { onOpenNote(note.id) } label: { NoteHitRow(note: note, query: model.trimmed) }
                        .buttonStyle(NoteCardStyle(isRow: true))
                        .keyTarget(.result(note.id), radius: NotchMetrics.cardRadius) { onOpenNote(note.id) }
                }
            }
        }
        if !model.todos.isEmpty {
            section("To-dos", count: model.todos.count)
            VStack(spacing: 2) {
                ForEach(model.todos) { match in
                    Button { onOpenList(match.item.listID) } label: { TodoHitRow(match: match, query: model.trimmed) }
                        .buttonStyle(NoteCardStyle(isRow: true))
                        .keyTarget(.result(match.id), radius: NotchMetrics.cardRadius) { onOpenList(match.item.listID) }
                }
            }
        }
    }

    private func section(_ title: String, count: Int) -> some View {
        Text("\(title.uppercased()) · \(count)")
            .marginText(.monoLabel)
            .foregroundStyle(Color.Margin.textMuted)
            .padding(.leading, 8)
            .padding(.top, 4)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .marginText(.small)
            .foregroundStyle(Color.Margin.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
    }

    /// ↵ in the field opens the best match.
    private func openFirst() {
        if let note = model.notes.first {
            onOpenNote(note.id)
        } else if let todo = model.todos.first {
            onOpenList(todo.item.listID)
        }
    }
}

/// Text with the search's words marked, as in N3.1.
struct HighlightedText: View {
    let text: String
    let query: String
    @Environment(\.marginPalette) private var palette

    var body: some View {
        Text(attributed)
    }

    private var attributed: AttributedString {
        var result = AttributedString(text)
        for range in SearchHighlight.ranges(of: query, in: text) {
            guard let lower = AttributedString.Index(range.lowerBound, within: result),
                  let upper = AttributedString.Index(range.upperBound, within: result)
            else { continue }
            result[lower ..< upper].backgroundColor = palette.accentColor.opacity(0.28)
            result[lower ..< upper].foregroundColor = Color.Margin.textPrimary
        }
        return result
    }
}

private struct NoteHitRow: View {
    let note: SearchModel.NoteHit
    let query: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(decorative: "icon-note")
                .foregroundStyle(Color.Margin.textMuted)
                .frame(width: 16, height: 16)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                HighlightedText(text: note.title, query: query)
                    .marginText(.bodyStrong)
                    .foregroundStyle(Color.Margin.textPrimary)
                HighlightedText(text: note.snippet.isEmpty ? " " : note.snippet, query: query)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            TimelineView(.everyMinute) { context in
                Text(DateLabels.age(
                    note.updatedAt, now: context.date, calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent
                ))
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

private struct TodoHitRow: View {
    let match: SearchResults.ItemMatch
    let query: String

    var body: some View {
        HStack(spacing: 10) {
            Image(checkbox)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(width: 16, height: 16)
            HighlightedText(text: match.item.text, query: query)
                .marginText(.body)
                .foregroundStyle(match.item.state == .open ? Color.Margin.textPrimary : Color.Margin.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("in \(match.listTitle)")
                .marginText(.small)
                .foregroundStyle(Color.Margin.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .overlay(Capsule().strokeBorder(Color.Margin.borderRule))
                .frame(maxWidth: 160, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var checkbox: String {
        switch match.item.state {
        case .open: "icon-checkbox"
        case .done: "icon-checkbox-done"
        case .skipped: "icon-checkbox-skipped"
        }
    }
}
