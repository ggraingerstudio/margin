import MarginDesign
import MarginKit
import SwiftUI

/// The bar under a note (spec N10, Figma N10.1–N10.3, component 374:12022): writing tools on
/// the left, Make to-do on the right. The button for the caret line's kind shows as on, and
/// hovering one names it with its key.
struct NoteToolbar: View {
    @Environment(\.marginPalette) private var palette
    let editor: NoteEditor

    private var line: CaretLine {
        editor.caretLine
    }

    private var isHeading: Bool {
        if case .heading = line.kind {
            true
        } else {
            false
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            tool("heading", "Heading", key: "#", isOn: isHeading) { editor.toggle(.heading) }
            tool("bullet", "Bullet", key: "-", isOn: line.kind == .bullet) { editor.toggle(.bullet) }
            tool("checkbox", "Checkbox", key: "⇧⌘L", isOn: line.kind == .checkbox || line.kind == .todo) {
                editor.toggle(.checkbox)
            }
            divider
            tool("indent", "Indent", key: "Tab", isEnabled: line.canIndent) { editor.indent(by: 1) }
            tool("outdent", "Outdent", key: "⇧Tab", isEnabled: line.canOutdent) { editor.indent(by: -1) }
            divider
            tool("link", "Link a note", key: "⌘K") { editor.startLink() }
            tool("tag", "Tag", key: "#") { editor.startTag() }
            Spacer(minLength: 8)
            MakeTodoButton(isTodo: line.kind == .todo) { editor.makeTodo(choosingList: $0) }
        }
        .padding(.top, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.Margin.borderRule).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Formatting")
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.Margin.borderRule)
            .frame(width: 1, height: 16)
            .padding(.horizontal, 6)
    }

    private func tool(
        _ icon: String,
        _ name: String,
        key: String,
        isOn: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { Image(decorative: "icon-note-" + icon) }
            .buttonStyle(.margin(.icon))
            .overlay {
                if isOn {
                    RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                        .strokeBorder(palette.accentColor, lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.3)
            .focusable(false)
            .tip(name, key: key, edge: .top)
            .accessibilityLabel(name)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .accessibilityLabel(name)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// "Make to-do ⌘↵" with an arrow for choosing the list (⌘⇧↵). On a to-do line, it checks it.
private struct MakeTodoButton: View {
    let isTodo: Bool
    let action: (_ choosingList: Bool) -> Void
    @State private var hovered: Part?

    private enum Part { case main, arrow }

    var body: some View {
        HStack(spacing: 0) {
            Button { action(false) } label: {
                HStack(spacing: 6) {
                    Image(decorative: "icon-note-todo")
                    Text(isTodo ? "Check it off" : "Make to-do")
                        .foregroundStyle(Color.Margin.textPrimary)
                    Text("⌘↵")
                        .foregroundStyle(Color.Margin.textSecondary)
                }
                .marginText(.small)
                .padding(.leading, 8)
                .padding(.trailing, 10)
                .frame(height: 28)
                .background(hovered == .main ? Color.Margin.stateHover : .clear)
                .contentShape(Rectangle())
            }
            .onHover { hovered = $0 ? .main : nil }
            .tip(isTodo ? "Check it off" : "Make it a to-do in Today", key: "⌘↵", edge: .top)
            Rectangle().fill(Color.Margin.borderRule).frame(width: 1, height: 28)
            Button { action(true) } label: {
                Image(decorative: "icon-note-chevron")
                    .frame(width: 24, height: 28)
                    .background(hovered == .arrow ? Color.Margin.stateHover : .clear)
                    .contentShape(Rectangle())
            }
            .onHover { hovered = $0 ? .arrow : nil }
            .tip("Choose a list", key: "⌘⇧↵", edge: .top)
            .accessibilityLabel("Choose a list")
        }
        .buttonStyle(.plain)
        .focusable(false)
        .foregroundStyle(Color.Margin.textPrimary)
        .background(Color.Margin.bgRaised)
        .clipShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
        .animation(Motion.hover, value: hovered)
    }
}
