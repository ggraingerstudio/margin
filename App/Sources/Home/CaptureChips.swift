import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// What a line being typed will turn into: its date, list and priority.
struct CapturePreview: Equatable {
    var due: DueDate?
    /// The list it's going to, when it names one.
    var list: TaskList?
    var priority = Priority.none
    /// The words that said so.
    var chips: [CaptureChip] = []

    var dueLabel: String? {
        due.map { DateLabels.due($0, now: Date(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent) }
    }

    var priorityLabel: String? {
        priority.label
    }

    /// "Fri · Personal", for the end of a line in a list.
    var summary: String? {
        let labels = [dueLabel, list?.displayTitle, priorityLabel].compactMap(\.self)
        return labels.isEmpty ? nil : labels.joined(separator: " · ")
    }
}

extension Priority {
    /// Nil when there's none.
    var label: String? {
        switch self {
        case .none: nil
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }
}

/// The chips under the capture field (Figma 52:7352).
struct CaptureChips: View {
    let preview: CapturePreview

    var body: some View {
        HStack(spacing: 6) {
            if let due = preview.dueLabel {
                chip("icon-calendar", due)
                    .accessibilityLabel("Due \(due)")
            }
            if let list = preview.list {
                chip("icon-lists", list.displayTitle)
                    .accessibilityLabel("In \(list.title)")
            }
            if let priority = preview.priorityLabel {
                chip("icon-flag", priority, isUrgent: preview.priority == .high)
                    .accessibilityLabel("\(priority) priority")
            }
        }
        .padding(.leading, 8)
        .frame(height: 28)
    }

    private func chip(_ icon: String, _ label: String, isUrgent: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(icon)
                .foregroundStyle(isUrgent ? Color.Margin.statusOverdue : Color.Margin.textMuted)
            Text(label)
                .marginText(.small)
                .foregroundStyle(isUrgent ? Color.Margin.statusOverdue : Color.Margin.textPrimary)
                .lineLimit(1)
        }
        .padding(.leading, 9)
        .padding(.trailing, 11)
        .frame(height: 28)
        .background(Color.Margin.bgRaised, in: Capsule())
        .overlay(Capsule().strokeBorder(isUrgent ? Color.Margin.statusOverdue : Color.Margin.borderRule))
        .accessibilityElement(children: .ignore)
    }
}

extension View {
    /// Colors the words that set a date, list or priority while they're being typed.
    func highlightsCapture(_ preview: CapturePreview, in text: String, isFocused: Bool) -> some View {
        modifier(CaptureHighlight(preview: preview, text: text, isFocused: isFocused))
    }
}

/// SwiftUI's text field can't color part of its text, so this colors it in the AppKit text view
/// that does the editing. Only how it's drawn changes, never the text.
private struct CaptureHighlight: ViewModifier {
    let preview: CapturePreview
    let text: String
    let isFocused: Bool

    @Environment(\.marginPalette) private var palette

    private struct Trigger: Equatable {
        var chips: [CaptureChip]
        var text: String
        var isFocused: Bool
    }

    func body(content: Content) -> some View {
        content.onChange(
            of: Trigger(chips: preview.chips, text: text, isFocused: isFocused),
            initial: true
        ) {
            paint()
            // Again once the field has settled: it isn't being edited yet when it gets focus.
            DispatchQueue.main.async { paint() }
        }
    }

    private func paint() {
        guard isFocused,
              let view = NSApp.keyWindow?.firstResponder as? NSTextView,
              view.isFieldEditor, !view.hasMarkedText(), view.string == text
        else { return }
        let colored = preview.chips.map { chip in
            let isUrgent = chip.kind == .priority && preview.priority == .high
            return (
                range: NSRange(chip.range, in: text),
                color: NSColor(isUrgent ? palette.overdue : palette.accentColor)
            )
        }
        if let layout = view.textLayoutManager, let content = layout.textContentManager {
            layout.removeRenderingAttribute(.foregroundColor, for: layout.documentRange)
            for (range, color) in colored {
                guard let start = content.location(layout.documentRange.location, offsetBy: range.location),
                      let end = content.location(start, offsetBy: range.length),
                      let textRange = NSTextRange(location: start, end: end)
                else { continue }
                layout.addRenderingAttribute(.foregroundColor, value: color, for: textRange)
            }
        } else if let layout = view.layoutManager {
            layout.removeTemporaryAttribute(
                .foregroundColor,
                forCharacterRange: NSRange(location: 0, length: text.utf16.count)
            )
            for (range, color) in colored {
                layout.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: range)
            }
        }
        view.needsDisplay = true
    }
}
