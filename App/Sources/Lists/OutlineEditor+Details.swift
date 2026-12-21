import AppKit
import MarginKit
import MarginStore
import SwiftUI

/// A ticket's address being typed or pasted.
struct TicketDraft: Equatable {
    var item: Item
    var text: String
    /// The task has a ticket already, so leaving the text empty takes it away.
    let hadLink: Bool

    var ticket: TicketLink? {
        TicketLink(text)
    }
}

/// A task's details, open under it. One task at a time.
extension OutlineEditor {
    /// The priority menu's place in `MenuModel`. It belongs to the task whose details are open.
    static let priorityMenuID = UUID()

    /// Whether details are on screen. Their task can be folded away or done.
    var showsDetails: Bool {
        detailsID.map { index(of: $0) != nil } ?? false
    }

    func link(of id: UUID) -> ItemLink? {
        contents?.links[id]
    }

    func openDetails(_ id: UUID) {
        guard row(id)?.item.kind == .task else { return NSSound.beep() }
        withAnimation(ListsMotion.rows) { detailsID = id }
    }

    func closeDetails() {
        switch focus {
        case .notes, .ticket, .due: focus = nil
        default: break
        }
        withAnimation(ListsMotion.rows) { detailsID = nil }
    }

    func toggleDetails(_ id: UUID) {
        if detailsID == id {
            closeDetails()
        } else {
            openDetails(id)
        }
    }

    // MARK: - Notes

    func notes(of item: Item) -> String {
        noteEdits[item.id] ?? item.notes
    }

    func setNotes(_ text: String, of item: Item) {
        // A field reports its text a last time as it goes away.
        guard focus == .notes(item.id) else { return }
        noteEdits[item.id] = text == item.notes ? nil : text
    }

    func saveNotes(_ id: UUID) async {
        guard let typed = noteEdits[id] else { return }
        let notes = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if await run(.setNotes(item: id, notes)) {
            await settle { $0.row(id)?.item.notes == notes }
        }
        // Unless they're being typed in again.
        if noteEdits[id] == typed, focus != .notes(id) {
            noteEdits[id] = nil
        }
    }

    // MARK: - Priority

    /// The open priority menu.
    var priorityMenu: MenuContent? {
        guard let item = detailsID.flatMap(row)?.item else { return nil }
        let options = Priority.allCases.reversed().map { priority in
            MenuContent.Entry(title: priority.label ?? "None", mark: priority == item.priority ? .check : nil) {
                self.step { await $0.run(.setPriority(item: item.id, priority)) }
            }
        }
        return MenuContent(name: "Priority", groups: [options])
    }

    // MARK: - Ticket

    func editTicket(of item: Item) {
        let link = link(of: item.id)
        withAnimation(ListsMotion.rows) {
            ticketDraft = TicketDraft(item: item, text: link?.url ?? "", hadLink: link != nil)
        }
        focus = .ticket
    }

    func closeTicket() {
        withAnimation(ListsMotion.rows) { ticketDraft = nil }
        if focus == .ticket {
            focus = nil
        }
    }

    /// ↵ in the ticket field. Empty takes the ticket away.
    func submitTicket() {
        guard let draft = ticketDraft else { return }
        guard draft.ticket != nil || Self.trimmed(draft.text) == nil else {
            focus = .ticket
            return NSSound.beep()
        }
        closeTicket()
        setLink(draft.ticket, of: draft.item.id)
    }

    /// ⌘V on a task, when what's copied is a ticket's address. False if it's anything else.
    func pasteTicket(on id: UUID) -> Bool {
        guard row(id)?.item.kind == .task,
              let ticket = NSPasteboard.general.string(forType: .string).flatMap(TicketLink.init)
        else { return false }
        setLink(ticket, of: id)
        return true
    }

    private func setLink(_ ticket: TicketLink?, of id: UUID) {
        guard ticket?.url.absoluteString != link(of: id)?.url else { return }
        let toast = ticket.map { "Linked \($0.ticketID)" } ?? "Ticket removed"
        step { await $0.run(.setLink(item: id, ticket), toast: toast) }
    }
}
