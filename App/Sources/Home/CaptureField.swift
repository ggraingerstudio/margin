import MarginDesign
import SwiftUI

/// Where every to-do starts (Figma 24:1839). Has the keyboard whenever Home opens.
/// Words that set a date, list or priority light up as you type. ⇧↵ for a note comes with GGS-109.
struct CaptureField: View {
    @Binding var text: String
    let preview: CapturePreview
    let onSubmit: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
        HStack(spacing: 10) {
            Image("icon-plus")
                .foregroundStyle(isFocused ? Color.Margin.accentHighlighter : Color.Margin.textPrimary)
                .accessibilityHidden(true)
            TextField(
                "Add a to-do",
                text: $text,
                prompt: Text("Add a todo…").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(Color.Margin.accentHighlighter)
            .focused($isFocused)
            .highlightsCapture(preview, in: text, isFocused: isFocused)
            .onSubmit {
                onSubmit()
                // Ready for the next thought.
                isFocused = true
            }
            Text(text.isEmpty ? "↵ todo" : "↵ add")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 13)
        .frame(height: 42)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(isFocused ? Color.Margin.accentHighlighter : Color.Margin.borderRule))
        .contentShape(shape)
        .onTapGesture { isFocused = true }
        .onAppear { isFocused = true }
    }
}
