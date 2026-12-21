import AppKit
import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// The due date being set, and which suggestion ↵ would pick.
struct DueDraft: Equatable {
    var item: Item
    var text = "" {
        didSet {
            selection = 0
        }
    }

    var selection = 0

    var suggestions: [DueSuggestion] {
        DueSuggestions.list(
            typed: text,
            current: item.due,
            now: Date(),
            calendar: .autoupdatingCurrent,
            locale: .autoupdatingCurrent
        )
    }
}

/// Setting a task's due date, right under it (Figma 50:5199 and 50:5207). The rest of the
/// task's details join it with GGS-114.
struct DueEditor: View {
    let draft: DueDraft
    let editor: OutlineEditor
    var focus: FocusState<OutlineEditor.Focus?>.Binding

    var body: some View {
        VStack(spacing: 4) {
            field
            suggestions
        }
        .padding(.leading, 41)
        .padding(.trailing, 13)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Due date for \(draft.item.text)")
    }

    private static let hint = "type naturally: tmrw · mon 9am · in 2 weeks"
    private static let notADate = "not a date yet · try tmrw, mon 9am, in 2 weeks"

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return HStack(spacing: 8) {
            Text("DUE")
                .marginText(.monoLabel)
                .foregroundStyle(Color.Margin.textDim)
                .frame(width: 70, alignment: .leading)
                .accessibilityHidden(true)
            Image("icon-calendar")
                .foregroundStyle(Color.Margin.textMuted)
                .accessibilityHidden(true)
            TextField(
                "Due date",
                text: Binding { draft.text } set: { editor.dueDraft?.text = $0 },
                prompt: Text("Type a date…").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(Color.Margin.accentHighlighter)
            .focused(focus, equals: .due)
            .onSubmit { editor.submitDue() }
        }
        .padding(.horizontal, 13)
        .frame(height: 40)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(Color.Margin.accentHighlighter))
    }

    private var suggestions: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return VStack(alignment: .leading, spacing: 2) {
            let options = draft.suggestions
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                Button { editor.setDue(option.due) } label: {
                    HStack(spacing: 10) {
                        Text(option.label)
                            .marginText(index == draft.selection ? .bodyStrong : .body)
                            .foregroundStyle(Color.Margin.textPrimary)
                        Spacer(minLength: 0)
                        Text(option.detail)
                            .marginText(.monoMeta)
                            .foregroundStyle(Color.Margin.textDim)
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(height: 32)
                    .background(
                        index == draft.selection ? Color.Margin.stateHover : .clear,
                        in: RoundedRectangle(cornerRadius: Size.radiusMd)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside {
                        editor.dueDraft?.selection = index
                    }
                }
                .accessibilityAddTraits(index == draft.selection ? .isSelected : [])
            }
            Text(options.isEmpty ? Self.notADate : Self.hint)
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
                .padding(.leading, 8)
                .padding(.top, 4)
                .frame(height: 17)
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.Margin.bgRaised, in: shape)
        .overlay(shape.strokeBorder(Color.Margin.borderRule))
    }
}

extension OutlineEditor {
    func editDue(of item: Item) {
        guard item.kind == .task else { return }
        withAnimation(ListsMotion.rows) { dueDraft = DueDraft(item: item) }
        focus = .due
    }

    func closeDue() {
        withAnimation(ListsMotion.rows) { dueDraft = nil }
        if focus == .due {
            focus = nil
        }
    }

    /// ↑ and ↓ in the due field.
    func moveDueSelection(by step: Int) {
        guard let draft = dueDraft, draft.suggestions.indices.contains(draft.selection + step) else { return }
        dueDraft?.selection += step
    }

    /// ↵ in the due field: takes the highlighted date.
    func submitDue() {
        guard let draft = dueDraft else { return }
        let options = draft.suggestions
        guard options.indices.contains(draft.selection) else {
            focus = .due
            return NSSound.beep()
        }
        setDue(options[draft.selection].due)
    }

    func setDue(_ due: DueDate?) {
        guard let item = dueDraft?.item else { return }
        closeDue()
        guard due != item.due else { return }
        let label = due.map {
            DateLabels.due($0, now: Date(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent)
        }
        step { await $0.run(.setDue(item: item.id, due), toast: label.map { "Due \($0)" } ?? "Due date removed") }
    }
}
