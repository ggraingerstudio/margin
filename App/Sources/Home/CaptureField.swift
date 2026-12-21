import AppKit
import MarginDesign
import SwiftUI

/// Where every to-do starts (Figma 24:1839). Has the keyboard whenever Home opens.
/// Words that set a date, list or priority light up as you type. ⇧↵ for a note comes with GGS-109.
struct CaptureField: View {
    @Bindable var model: HomeModel
    let menu: MenuModel
    let preview: CapturePreview
    @FocusState private var focus: Focus?

    private enum Focus {
        case text
        case newList
    }

    private var isFocused: Bool {
        focus == .text
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
        HStack(spacing: 10) {
            Image("icon-plus")
                .foregroundStyle(isFocused ? Color.Margin.accentHighlighter : Color.Margin.textPrimary)
                .accessibilityHidden(true)
            TextField(
                "Add a to-do",
                text: $model.draft,
                prompt: Text("Add a todo…").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(Color.Margin.accentHighlighter)
            .focused($focus, equals: .text)
            .highlightsCapture(preview, in: model.draft, isFocused: isFocused)
            .onSubmit {
                model.addDraft()
                // Ready for the next thought.
                focus = .text
            }
            if model.newListTitle != nil {
                newListField
            } else if let list = preview.list ?? model.destination {
                DestinationButton(list: list, isMenuOpen: menu.openID == HomeModel.destinationMenuID) {
                    menu.open(HomeModel.destinationMenuID)
                }
            }
        }
        .padding(.leading, 13)
        .padding(.trailing, 8)
        .frame(height: 42)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(focus != nil ? Color.Margin.accentHighlighter : Color.Margin.borderRule))
        .contentShape(shape)
        .onTapGesture { focus = .text }
        .onAppear { focus = .text }
        .onChange(of: model.newListTitle == nil) { _, hasEnded in
            focus = hasEnded ? .text : .newList
            // Arriving selects what's typed, and the next letter would replace it.
            DispatchQueue.main.async {
                guard let text = NSApp.keyWindow?.firstResponder as? NSTextView else { return }
                text.setSelectedRange(NSRange(location: text.string.utf16.count, length: 0))
            }
        }
    }

    /// "New list…" turns the list's name into a field.
    private var newListField: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(Color.Margin.borderRule)
                .frame(width: 1, height: 18)
            TextField(
                "New list",
                text: Binding { model.newListTitle ?? "" } set: { title in
                    // A field reports its text a last time as it goes away.
                    if model.newListTitle != nil {
                        model.newListTitle = title
                    }
                },
                prompt: Text("New list name").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(Color.Margin.accentHighlighter)
            .focused($focus, equals: .newList)
            .onSubmit {
                focus = .newList
                Task { await model.createDestination() }
            }
            .frame(width: 150)
            Text("↵ create")
                .marginText(.monoMeta)
                .fixedSize()
                .foregroundStyle(Color.Margin.textDim)
                .accessibilityHidden(true)
        }
        .padding(.trailing, 5)
    }
}
