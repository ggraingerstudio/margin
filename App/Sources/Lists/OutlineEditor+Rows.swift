import AppKit
import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Changing the rows that are already there.
extension OutlineEditor {
    /// Checks a task off, or reopens one that's done or skipped.
    func toggle(_ item: Item) {
        guard item.kind == .task else { return }
        if item.state == .open {
            finishing.insert(item.id)
            Task {
                try? await Task.sleep(for: .seconds(ListsMotion.finishTime))
                _ = withAnimation(Motion.move) { finishing.remove(item.id) }
            }
            if focus == .row(item.id), listID == TaskList.todayID {
                moveCursor(by: 1)
            }
        }
        step { await $0.run(.setState(item: item.id, item.state == .open ? .done : .open)) }
    }

    /// Crosses a task out without completing it, or brings it back.
    func skip(_ item: Item) {
        guard item.kind == .task else { return NSSound.beep() }
        let isSkipped = item.state == .skipped
        let toast = "Skipped “\(Self.short(item.text))”"
        step {
            await $0.run(
                .setState(item: item.id, isSkipped ? .open : .skipped),
                toast: isSkipped ? nil : toast,
                icon: .undo
            )
        }
    }

    func delete(_ item: Item) {
        step { await $0.run(.delete(item: item.id), toast: "Deleted “\(Self.short(item.text))”", icon: .undo) }
    }

    /// ⌫ in a row with no text left. A row with others under it stays.
    func deleteEmptied(_ id: UUID) {
        let rows = rows
        guard let index = rows.firstIndex(where: { $0.id == id }),
              Outline.subtree(at: index, in: contents?.rows ?? rows).count == 1 || rows[index].item.kind == .task,
              Outline.subtree(at: index, in: rows).count == 1, !rows[index].item.isFolded
        else { return NSSound.beep() }
        edits[id] = nil
        focus = index > 0 ? .row(rows[index - 1].id) : .newTask
        step { await $0.run(.delete(item: id)) }
    }

    func nest(_ id: UUID) {
        step { editor in
            guard let list = editor.listID, let parent = Outline.nesting(id, in: editor.rows) else {
                return NSSound.beep()
            }
            if editor.row(parent)?.item.isFolded == true {
                editor.setFolded(false, parent)
            }
            await editor.move(id, to: Placement(list: list, parent: parent))
        }
    }

    func unnest(_ id: UUID) {
        step { editor in
            guard editor.row(id)?.item.parentID != nil else { return NSSound.beep() }
            await editor.run(.outdent(item: id))
        }
    }

    /// Moves a row past its neighbor, with everything under it.
    func shift(_ id: UUID, down: Bool) {
        step { editor in
            guard let list = editor.listID, let spot = Outline.shifting(id, down: down, in: editor.rows) else {
                return NSSound.beep()
            }
            await editor.move(id, to: Placement(list: list, spot))
        }
    }

    func move(_ id: UUID, to placement: Placement) async {
        let old = row(id)?.item
        if await run(.move(item: id, to: placement)) {
            await settle { $0.row(id)?.item != old }
        }
    }

    func setFolded(_ isFolded: Bool, _ id: UUID) {
        if isFolded, case let .row(current) = focus, let section = index(of: id),
           let row = index(of: current), Outline.subtree(at: section, in: rows).contains(row)
        {
            focus = .row(id)
        }
        Task {
            do {
                try await database.setFolded(isFolded, section: id)
            } catch {
                report(error)
            }
        }
    }
}
