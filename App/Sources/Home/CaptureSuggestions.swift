import MarginDesign
import MarginKit
import SwiftUI

/// What the capture field suggests for the word being typed: `/` commands, `!` priorities and
/// `#` lists. ↑ ↓ move, ↵ or Tab picks, Esc hides them.
extension HomeModel {
    var suggestions: CaptureSuggestions? {
        guard dismissedSuggestionsFor != draft else { return nil }
        return CaptureSuggester.suggestions(for: draft, mode: mode, lists: lists.map(\.title))
    }

    func moveSuggestion(by step: Int) {
        guard let count = suggestions?.items.count, count > 0 else { return }
        highlightedSuggestion = (highlightedSuggestion + step + count) % count
    }

    /// Picks the highlighted one, or the one at `index`.
    func pickSuggestion(at index: Int? = nil) {
        guard let found = suggestions else { return }
        let item = found.items[min(index ?? highlightedSuggestion, found.items.count - 1)]
        draft = CaptureSuggester.apply(item, to: draft, at: found.range)
        if case let .mode(mode) = item.action {
            self.mode = mode
        }
    }

    /// Esc: hides the suggestions until the text changes. False when there were none.
    func dismissSuggestions() -> Bool {
        guard suggestions != nil else { return false }
        dismissedSuggestionsFor = draft
        return true
    }

    /// ⌫ in the empty field goes back to making to-dos. False when it already was.
    func leaveNoteMode() -> Bool {
        guard mode == .note, draft.isEmpty else { return false }
        mode = .todo
        return true
    }

    /// The page the field is adding to, lit in the nav once something's typed there, or as soon
    /// as it's making a note.
    var capturingFor: PanelSection? {
        guard isCapturing, !draft.isEmpty || mode == .note else { return nil }
        return mode == .note ? .notes : .lists
    }
}

/// The list under the capture field. Rows show what's typed and what it does.
struct CaptureSuggestionList: View {
    let suggestions: CaptureSuggestions
    let highlighted: Int
    let onPick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(suggestions.items.enumerated()), id: \.offset) { index, item in
                Button { onPick(index) } label: { row(item, isHighlighted: index == highlighted) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.label), \(item.detail)")
                    .accessibilityAddTraits(index == highlighted ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(width: 260, alignment: .leading)
        .background(Color.Margin.bgRaised, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
                .strokeBorder(Color.Margin.borderRule, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Suggestions")
    }

    private func row(_ item: CaptureSuggestion, isHighlighted: Bool) -> some View {
        HStack(spacing: 10) {
            Text(item.label)
                .marginText(.monoMeta)
                .foregroundStyle(isHighlighted ? Color.Margin.accentHighlighter : Color.Margin.textPrimary)
                .lineLimit(1)
                .frame(width: 96, alignment: .leading)
            Text(item.detail)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .lineLimit(1)
            Spacer(minLength: 0)
            if isHighlighted {
                Text("↵")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textDim)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(
            isHighlighted ? Color.Margin.stateHover : .clear,
            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        )
        .contentShape(Rectangle())
    }
}
