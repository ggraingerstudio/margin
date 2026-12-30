import MarginDesign
import MarginKit
import SwiftUI

/// The lines of a task's details, from the top.
enum DetailField: Hashable {
    case notes
    case due
    case priority
    case ticket
}

/// A task's notes, due date, priority and ticket, open right under it (Figma 50:4962).
struct TaskDetails: View {
    @Environment(\.marginPalette) private var palette
    let item: Item
    let link: ItemLink?
    let editor: OutlineEditor
    let depth: Int
    var focus: FocusState<OutlineEditor.Focus?>.Binding

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
        VStack(alignment: .leading, spacing: 4) {
            notes
            if let draft = editor.dueDraft, draft.item.id == item.id {
                DueEditor(draft: draft, editor: editor, focus: focus)
            } else {
                dueLine
            }
            priorityLine
            if let draft = editor.ticketDraft, draft.item.id == item.id {
                TicketEditor(draft: draft, editor: editor, focus: focus)
            } else {
                ticketLine
            }
        }
        .padding(.leading, 40)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(Color.Margin.borderRule))
        .padding(.leading, CGFloat(depth) * ListMetrics.indent)
        .background(alignment: .leading) { NestLines(depth: depth) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Details of \(item.text)")
    }

    private var notes: some View {
        TextField(
            "Notes",
            text: Binding { editor.notes(of: item) } set: { editor.setNotes($0, of: item) },
            prompt: Text("Add notes…").foregroundStyle(Color.Margin.textDim),
            axis: .vertical
        )
        .textFieldStyle(.plain)
        .marginText(.small)
        .foregroundStyle(Color.Margin.textSecondary)
        .tint(palette.accentColor)
        .lineLimit(1 ... 10)
        .focused(focus, equals: .notes(item.id))
        // The ring gets some room, and the text stays where Figma has it.
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .keyTarget(.detail(.notes), showsRing: focus.wrappedValue != .notes(item.id)) {
            editor.focus = .notes(item.id)
        }
        .padding(.horizontal, -4)
        .padding(.vertical, -4)
        .padding(.bottom, 2)
    }

    private var dueLine: some View {
        DetailLine(icon: "icon-calendar", title: "Due", field: .due) {
            editor.editDue(of: item)
        } value: {
            if let due = item.due {
                let isOverdue = item.state == .open && due.isOverdue(now: Date(), calendar: .autoupdatingCurrent)
                DetailValue(
                    text: DateLabels.full(due, calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent),
                    color: isOverdue ? Color.Margin.statusOverdue : Color.Margin.textPrimary
                )
            } else {
                DetailValue(text: "Add a date", color: Color.Margin.textDim)
            }
        }
    }

    private var priorityLine: some View {
        DetailLine(icon: "icon-flag", title: "Priority", field: .priority) {
            editor.menu.open(OutlineEditor.priorityMenuID)
        } value: {
            DetailValue(
                text: item.priority.label ?? "None",
                color: item.priority == .none ? Color.Margin.textDim : Color.Margin.textPrimary
            )
            .background(alignment: .leading) {
                // The menu lines up with the right of its anchor. This puts its left at the text.
                Color.clear
                    .frame(width: MenuMetrics.width)
                    .menuAnchor(isOpen: editor.menu.openID == OutlineEditor.priorityMenuID)
                    .padding(.leading, -10)
            }
        }
    }

    private var ticketLine: some View {
        DetailLine(icon: "icon-link", title: "Ticket", field: .ticket, holdsButton: link != nil) {
            editor.editTicket(of: item)
        } value: {
            if let link {
                HStack(spacing: 10) {
                    TicketChip(link: link)
                        .modifier(TicketTarget(link: link))
                    if let provider = link.provider {
                        Text(provider.name)
                            .marginText(.small)
                            .foregroundStyle(Color.Margin.textMuted)
                    }
                }
            } else {
                DetailValue(text: "Paste a link", color: Color.Margin.textDim)
            }
        }
    }
}

/// Lets → reach the chip, and ↵ open it.
private struct TicketTarget: ViewModifier {
    let link: ItemLink
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.keyTarget(.ticketLink, radius: Size.radiusSm) { link.open(with: openURL) }
    }
}

private struct DetailValue: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .marginText(.body)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// Icon, name and value. A click anywhere on it changes the value (Figma "Prop/Due").
private struct DetailLine<Value: View>: View {
    let icon: String
    let title: String
    let field: DetailField
    /// The value is a button of its own, so VoiceOver can't read the line as one.
    var holdsButton = false
    let action: () -> Void
    @ViewBuilder let value: Value
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Size.radiusMd)
        HStack(spacing: 10) {
            Image(icon)
                .foregroundStyle(Color.Margin.textMuted)
                .accessibilityHidden(true)
            Text(title)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(width: 64, alignment: .leading)
            value
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .frame(height: 28)
        .background(isHovered ? Color.Margin.stateHover : .clear, in: shape)
        .contentShape(shape)
        // Not a button, because the ticket's chip inside is one.
        .onTapGesture(perform: action)
        .onHover { isHovered = $0 }
        .animation(Motion.hover, value: isHovered)
        .keyTarget(.detail(field), action: action)
        .accessibilityElement(children: holdsButton ? .contain : .combine)
        .accessibilityAddTraits(holdsButton ? [] : .isButton)
        .accessibilityAction(.default, action)
        .accessibilityAction(named: "Change \(title.lowercased())", action)
    }
}

/// A yellow box to type one detail in (Figma "Field/DUE").
struct DetailInput: View {
    @Environment(\.marginPalette) private var palette
    let label: String
    let icon: String
    let name: String
    let prompt: String
    @Binding var text: String
    var focus: FocusState<OutlineEditor.Focus?>.Binding
    let field: OutlineEditor.Focus
    let onSubmit: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        HStack(spacing: 8) {
            Text(label)
                .marginText(.monoLabel)
                .foregroundStyle(Color.Margin.textDim)
                .frame(width: 70, alignment: .leading)
                .accessibilityHidden(true)
            Image(icon)
                .foregroundStyle(Color.Margin.textMuted)
                .accessibilityHidden(true)
            TextField(name, text: $text, prompt: Text(prompt).foregroundStyle(Color.Margin.textDim))
                .textFieldStyle(.plain)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textPrimary)
                .tint(palette.accentColor)
                .focused(focus, equals: field)
                .onSubmit(onSubmit)
        }
        .padding(.horizontal, 13)
        .frame(height: 40)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(palette.accentColor))
    }
}

/// Linking a ticket: paste its address and ↵ (Figma 50:5260).
private struct TicketEditor: View {
    @Environment(\.marginPalette) private var palette
    let draft: TicketDraft
    let editor: OutlineEditor
    var focus: FocusState<OutlineEditor.Focus?>.Binding

    private var hint: String {
        if OutlineEditor.trimmed(draft.text) != nil {
            return "not a ticket link · try Linear, GitHub or Jira"
        }
        return draft.hadLink ? "↵ to remove the ticket" : "from Linear, GitHub or Jira"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            DetailInput(
                label: "TICKET",
                icon: "icon-link",
                name: "Ticket link",
                prompt: "Paste a link…",
                text: Binding { draft.text } set: { editor.ticketDraft?.text = $0 },
                focus: focus,
                field: .ticket
            ) {
                editor.submitTicket()
            }
            if let ticket = draft.ticket {
                Button { editor.submitTicket() } label: { found(ticket) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Link \(ticket.ticketID)")
            } else {
                Text(hint)
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textDim)
                    .padding(.leading, 13)
                    .frame(height: 20)
            }
        }
    }

    private func found(_ ticket: TicketLink) -> some View {
        HStack(spacing: 10) {
            TicketLabel(id: ticket.ticketID)
            Text(ticket.provider.name)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textPrimary)
            Spacer(minLength: 0)
            Text("↵ link")
                .marginText(.monoMeta)
                .foregroundStyle(palette.accentColor)
        }
        .padding(.horizontal, 8)
        .frame(height: 36)
        .background(Color.Margin.stateHover, in: RoundedRectangle(cornerRadius: Size.radiusMd))
        .contentShape(Rectangle())
    }
}
