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
        VoiceOver.say(suggestions?.items.map { "\($0.label), \($0.detail)" } ?? [], at: highlightedSuggestion)
    }

    /// Picks the highlighted one, or the one at `index`.
    func pickSuggestion(at index: Int? = nil) {
        guard let found = suggestions else { return }
        let item = found.items[min(index ?? highlightedSuggestion, found.items.count - 1)]
        draft = CaptureSuggester.apply(item, to: draft, at: found.range)
        if case let .mode(mode) = item.action {
            lockMode(mode)
        }
    }

    /// Esc: hides the suggestions until the text changes. False when there were none.
    func dismissSuggestions() -> Bool {
        guard suggestions != nil else { return false }
        dismissedSuggestionsFor = draft
        return true
    }

    /// Space right after `/n` or `/t`: takes the command out of the text and locks the mode in.
    /// Done from the key rather than as the text changes, because a text field that's being
    /// edited can miss a change made while it reports one. False when it's an ordinary space.
    func lockTypedCommand() -> Bool {
        let spaced = draft + " "
        guard let typed = CaptureSuggester.typedCommand(in: spaced), typed.range.upperBound == spaced.endIndex
        else { return false }
        draft = CaptureSuggester.apply(
            .init(label: "", detail: "", action: .mode(typed.mode)),
            to: spaced,
            at: typed.range
        )
        lockMode(typed.mode)
        return true
    }

    /// `/n` or `/t`: the field makes that, with a tag saying so.
    func lockMode(_ mode: CaptureMode) {
        withAnimation(Motion.pop.unlessReduced) {
            self.mode = mode
            isModeLocked = true
        }
    }

    /// ⌫ in the empty field takes the tag away and goes back to making to-dos. False when
    /// there's no tag.
    func unlockMode() -> Bool {
        guard isModeLocked, draft.isEmpty else { return false }
        withAnimation(Motion.hover) {
            mode = .todo
            isModeLocked = false
        }
        return true
    }

    /// The page the field is adding to, lit in the nav once something's typed there, or as soon
    /// as it's making a note.
    var capturingFor: PanelSection? {
        guard isCapturing, !draft.isEmpty || mode == .note else { return nil }
        return mode == .note ? .notes : .lists
    }
}

/// "Note" or "To-do" at the start of the field once `/n` or `/t` locked it in.
struct CaptureModeTag: View {
    @Environment(\.marginPalette) private var palette
    let mode: CaptureMode

    var body: some View {
        HStack(spacing: 5) {
            Text(mode.command)
                .marginText(.monoMeta)
                .foregroundStyle(palette.accentColor.opacity(0.7))
            Text(mode == .note ? "Note" : "To-do")
                .marginText(.small)
                .foregroundStyle(palette.accentColor)
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(palette.accentColor.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(palette.accentColor.opacity(0.5)))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode == .note ? "Writing a note" : "Adding a to-do")
        .accessibilityHint("Delete removes it")
    }
}

/// The list under the capture field. Rows show what's typed and what it does.
struct CaptureSuggestionList: View {
    @Environment(\.marginPalette) private var palette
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
                .foregroundStyle(isHighlighted ? palette.accentColor : Color.Margin.textPrimary)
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
