import AppKit
import MarginKit
import MarginStore

/// Templates (GGS-124): `/` in "Add a task" lists them, ↑ ↓ move, ↵ or Tab stamps the
/// highlighted one into the list, Esc closes the list and keeps what's typed.
extension OutlineEditor {
    /// The templates for what's typed in "Add a task", or nil when it isn't a `/`.
    var templateMatches: [Template]? {
        guard focus == .newTask, let listID, let typed = newTasks[listID], typed != templateDismissedFor
        else { return nil }
        return TemplateText.matches(typed, in: templates)
    }

    func followTemplates() async {
        do {
            for try await latest in database.templates() {
                templates = latest
            }
        } catch {
            report(error)
        }
    }

    /// ↑ ↓ ↵ Tab Esc while the templates show. True when used.
    func handleTemplateKey(_ key: UInt16, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        guard modifiers.isEmpty, let matches = templateMatches else { return false }
        switch key {
        case KeyCode.upArrow, KeyCode.downArrow:
            guard !matches.isEmpty else { return false }
            let step = key == KeyCode.upArrow ? -1 : 1
            templateHighlight = (templateHighlight + step + matches.count) % matches.count
            VoiceOver.say(matches.map(\.name), at: templateHighlight)
        case KeyCode.returnKey, KeyCode.keypadEnter, KeyCode.tab:
            guard !matches.isEmpty else { return false }
            stamp(matches[min(templateHighlight, matches.count - 1)])
        case KeyCode.escape:
            templateDismissedFor = listID.flatMap { newTasks[$0] }
        default:
            return false
        }
        return true
    }

    /// Adds a template's lines at the end of the list, with their dates worked out from today.
    func stamp(_ template: Template) {
        guard let listID else { return }
        newTasks[listID] = ""
        templateHighlight = 0
        let items = NewItem.stamped(template.body)
        let count = TemplateText.count(template.body)
        step { editor in
            _ = await editor.run(
                .stamp(items, to: Placement(list: listID)),
                toast: "Added “\(template.name)” · \(count) line\(count == 1 ? "" : "s")"
            )
        }
    }
}

extension ListsModel {
    /// Saves a list's lines as a template named after it, to stamp with `/name`.
    func saveAsTemplate(_ list: TaskList) {
        Task {
            do {
                guard let contents = try await editor.database.listNow(list.id), !contents.rows.isEmpty else {
                    editor.toasts.show("Add some lines first")
                    return
                }
                let lines = TemplateText.lines(from: contents.rows, now: Date(), calendar: .autoupdatingCurrent)
                let command = TemplateText.command(for: list.title)
                _ = await editor.run(
                    .addTemplate(id: UUID(), name: list.title, command: command, body: lines),
                    toast: "Saved as a template · type \(command) in any list"
                )
            } catch {
                editor.report(error)
            }
        }
    }
}
