import MarginDesign
import MarginKit
import SwiftUI

/// A line to type a new task in: always the last one (Figma 49:2059, and 49:2259 while typing),
/// and the one ↵ opens between two rows.
struct AddTaskField: View {
    @Environment(\.marginPalette) private var palette
    @Binding var text: String
    let preview: CapturePreview
    let depth: Int
    let isFocused: Bool
    var focus: FocusState<OutlineEditor.Focus?>.Binding
    let field: OutlineEditor.Focus
    let onSubmit: () -> Void

    private var isInsertion: Bool {
        field == .insertion
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isInsertion ? Size.radiusMd : NotchMetrics.cardRadius)
        HStack(spacing: isInsertion ? 10 : 8) {
            Image(decorative: "icon-plus")
                .foregroundStyle(Color.Margin.textMuted)
                .accessibilityHidden(true)
            TextField(
                "Add a task",
                text: $text,
                prompt: Text(isFocused ? "Add a task · try “call mom fri” · tab to nest" : "Add a task…")
                    .foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(palette.accentColor)
            .focused(focus, equals: field)
            .accessibilityLabel("Add a task")
            .accessibilityHint("Type slash for templates")
            .highlightsCapture(preview, in: text, isFocused: isFocused)
            .onSubmit(onSubmit)
            if let summary = preview.summary {
                Text(summary)
                    .marginText(.monoMeta)
                    .foregroundStyle(palette.accentColor)
                    .lineLimit(1)
                    .fixedSize()
            }
            if isFocused, !text.isEmpty {
                Text("↵ add")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textDim)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, isInsertion ? 8 : 13)
        .frame(height: isInsertion ? ListMetrics.taskHeight : 40)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(isFocused ? palette.accentColor : Color.Margin.borderRule))
        .contentShape(shape)
        .onTapGesture { focus.wrappedValue = field }
        .padding(.leading, CGFloat(depth) * ListMetrics.indent)
        .background(alignment: .leading) { NestLines(depth: depth) }
        .animation(ListsMotion.rows, value: depth)
    }
}
