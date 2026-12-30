import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Where every to-do starts (Figma 24:1839). Has the keyboard whenever Home opens.
/// Words that set a date, list or priority light up as you type. ⇧↵, or `/n` first, makes a note
/// instead; `/`, `!` and `#` suggest what can follow.
struct CaptureField: View {
    @Environment(\.marginPalette) private var palette
    @Bindable var model: HomeModel
    let menu: MenuModel
    let preview: CapturePreview
    /// The list it's going to. Nil until the lists load.
    let destination: TaskList?
    @FocusState private var focus: Focus?
    @Environment(KeySelection.self) private var keys: KeySelection?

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
            Image(decorative: "icon-plus")
                .foregroundStyle(isFocused ? palette.accentColor : Color.Margin.textPrimary)
                .accessibilityHidden(true)
            if model.isModeLocked {
                CaptureModeTag(mode: model.mode)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            TextField(
                model.mode == .note ? "Write a note" : "Add a to-do",
                text: $model.draft,
                prompt: Text(model.mode == .note ? "Write a note…" : "Add a todo…")
                    .foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(palette.accentColor)
            .focused($focus, equals: .text)
            .accessibilityLabel(model.mode == .note ? "Write a note" : "Add a to-do")
            .accessibilityHint("Return adds it. Shift-Return saves it as a note.")
            .highlightsCapture(preview, in: model.draft, isFocused: isFocused)
            .onSubmit {
                model.addDraft()
                // Ready for the next thought.
                focus = .text
            }
            if model.newListTitle != nil {
                newListField
            } else if model.mode == .note {
                Text("↵ Notes")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textSecondary)
                    .padding(.trailing, 8)
                    .accessibilityLabel("Saves to Notes")
            } else if let list = destination {
                DestinationButton(list: list, isMenuOpen: menu.openID == HomeModel.destinationMenuID) {
                    menu.open(HomeModel.destinationMenuID)
                }
                .padding(.vertical, 7)
                .keyTarget(.destination) { menu.open(HomeModel.destinationMenuID) }
            }
        }
        .padding(.leading, 13)
        .padding(.trailing, 8)
        .frame(height: 42)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(focus != nil ? palette.accentColor : Color.Margin.borderRule))
        .keyTarget(.capture, radius: NotchMetrics.cardRadius, showsRing: focus == nil) { focus = .text }
        .contentShape(shape)
        .onTapGesture { focus = .text }
        .overlay(alignment: .topLeading) {
            if let suggestions = model.suggestions, focus == .text {
                CaptureSuggestionList(suggestions: suggestions, highlighted: model.highlightedSuggestion) {
                    model.pickSuggestion(at: $0)
                    focus = .text
                }
                .offset(x: 30, y: 46)
                .transition(.opacity)
            }
        }
        .onAppear { focus = .text }
        .onDisappear { model.isCapturing = false }
        .onChange(of: focus) { _, new in
            model.isCapturing = new == .text
            if new == .text {
                keys?.select(.capture, byKey: keys?.usesKeys ?? false)
            }
        }
        .onChange(of: keys?.selected) { _, new in
            if new == .capture, focus == nil {
                focus = .text
            } else if new != .capture, new != nil, focus == .text {
                focus = nil
            }
        }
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
            .tint(palette.accentColor)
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
