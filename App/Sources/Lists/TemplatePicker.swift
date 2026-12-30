import MarginDesign
import MarginKit
import SwiftUI

/// The templates under "Add a task" while a `/` is typed there (GGS-124).
struct TemplatePicker: View {
    @Environment(\.marginPalette) private var palette
    let templates: [Template]
    let highlighted: Int
    let onPick: (Template) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if templates.isEmpty {
                Text("No templates yet · ••• on a list → Save as template")
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .padding(.horizontal, 8)
                    .frame(height: 26)
            }
            ForEach(Array(templates.enumerated()), id: \.element.id) { index, template in
                Button { onPick(template) } label: { row(template, isHighlighted: index == highlighted) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(template.name), \(TemplateText.count(template.body)) lines")
                    .accessibilityAddTraits(index == highlighted ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(maxWidth: 320, alignment: .leading)
        .background(Color.Margin.bgRaised, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
                .strokeBorder(Color.Margin.borderRule, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Templates")
    }

    private func row(_ template: Template, isHighlighted: Bool) -> some View {
        HStack(spacing: 10) {
            Text(template.command)
                .marginText(.monoMeta)
                .foregroundStyle(isHighlighted ? palette.accentColor : Color.Margin.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 110, alignment: .leading)
            Text(template.name)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Text("\(TemplateText.count(template.body))")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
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
