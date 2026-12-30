import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// One list: its title, progress and lines, with a field at the end to add more (Figma 25:2059).
/// Also the page for naming a new list (L1.2). `OutlineEditor` has what the keys do.
struct ListDetailView: View {
    @Environment(\.marginPalette) private var palette
    let id: UUID
    @Bindable var model: ListsModel
    /// The dots, for the rows that have one.
    let dots: [ShownDot]
    let onBack: () -> Void
    let scroller: ScrollViewProxy
    @FocusState private var focus: OutlineEditor.Focus?
    @Environment(KeySelection.self) private var keys: KeySelection?

    private var editor: OutlineEditor {
        model.editor
    }

    private var isDraft: Bool {
        model.draft?.id == id
    }

    private var contents: ListContents? {
        model.contents.flatMap { $0.list.id == id ? $0 : nil }
    }

    var body: some View {
        // Nothing shows for the few milliseconds a list takes to load, so the panel can go
        // straight to its height.
        VStack(alignment: .leading, spacing: 14) {
            if let contents {
                list(contents)
            } else if isDraft {
                draft
            }
            // One field for both, so it keeps focus when a new list is saved.
            if contents != nil || isDraft {
                addField
                templatePicker
            }
        }
        // Full width while empty too, or the list slides in from the middle as it loads.
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, contents == nil && !isDraft ? 0 : NotchMetrics.panelPadding)
        .task(id: id) {
            await model.follow(id)
            if !Task.isCancelled {
                onBack()
            }
        }
        .onAppear {
            if isDraft {
                focus = .title
            }
        }
        .onDisappear { editor.focus = nil }
        .onChange(of: editor.focus) { _, new in
            // The arrow keys carry on from the line being typed in.
            switch new {
            case let .row(id): keys?.select(.row(id), byKey: keys?.usesKeys ?? false)
            case .newTask: keys?.select(.newTask, byKey: keys?.usesKeys ?? false)
            case .insertion: keys?.select(nil, byKey: keys?.usesKeys ?? false)
            case .notes: keys?.select(.detail(.notes), byKey: keys?.usesKeys ?? false)
            case .ticket: keys?.select(.detail(.ticket), byKey: keys?.usesKeys ?? false)
            default: break
            }
            if focus != new {
                focus = new
                // Arriving by key selects the whole line, and typing would replace it.
                DispatchQueue.main.async {
                    guard let text = NSApp.keyWindow?.firstResponder as? NSTextView else { return }
                    // A new ticket link does replace the old one.
                    if new != .ticket {
                        text.setSelectedRange(NSRange(location: text.string.utf16.count, length: 0))
                    }
                }
            }
            scroll(to: new)
        }
        .onChange(of: focus) { _, new in
            if new != nil {
                editor.focus = new
            } else {
                // It's also nil for a moment on the way from one line to the next.
                Task {
                    if focus == nil {
                        editor.focus = nil
                    }
                }
            }
        }
        .onChange(of: editor.detailsID) { _, new in
            guard let new else { return }
            // Once the panel has grown to fit them, or as much as it can.
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(Motion.hover.unlessReduced) { scroller.scrollTo(ListLine.LineID.item(new)) }
            }
        }
        .onChange(of: model.renaming == nil) { _, hasEnded in
            // Otherwise the next rename would think it already has the cursor.
            if hasEnded, focus == .title {
                focus = nil
            }
        }
    }

    // MARK: - A list

    @ViewBuilder
    private func list(_ contents: ListContents) -> some View {
        let page = editor.page
        let progress = model.index.first { $0.id == id }
        header(contents.list, progress: progress, skipped: page.rows.count { $0.item.state == .skipped })
        if let progress, progress.done > 0 {
            ProgressBar(value: progress.fraction)
                .transition(.opacity)
        }
        if page.rows.isEmpty, page.doneToday.isEmpty {
            EmptyList()
        } else {
            rows(page)
        }
    }

    private func header(_ list: TaskList, progress: ListProgress?, skipped: Int) -> some View {
        HStack(spacing: 10) {
            backButton
            if model.renaming != nil {
                TitleField(
                    text: Binding { model.renaming ?? "" } set: { model.setNewTitle($0) },
                    detail: "↵ to rename · esc to cancel"
                ) {
                    model.finishRenaming(list)
                }
                .focused($focus, equals: .title)
                .onAppear { focus = .title }
                .onChange(of: focus) { old, new in
                    if old == .title, new != .title {
                        model.finishRenaming(list)
                    }
                }
            } else {
                PageTitle(title: list.displayTitle, detail: detail(list, progress, skipped: skipped))
            }
            Button { model.menu.open(id) } label: { Image(decorative: "icon-more") }
                .buttonStyle(.margin(.icon))
                .menuAnchor(isOpen: model.menu.openID == id)
                .keyTarget(.listMenu(id)) { model.menu.open(id) }
                .tip("More")
                .accessibilityLabel("More")
        }
    }

    private var backButton: some View {
        Button(action: onBack) { Image(decorative: "icon-back") }
            .buttonStyle(.margin(.icon))
            .tip("Back")
            .keyTarget(.back, action: onBack)
            .accessibilityLabel("Back")
    }

    /// "Due Fri, Dec 4 · 5 of 9 done · 1 skipped", or "3 tasks" before any are done.
    private func detail(_ list: TaskList, _ progress: ListProgress?, skipped: Int) -> String {
        let done = progress?.done ?? 0
        let total = progress?.total ?? 0
        let count = done > 0 ? "\(done) of \(total) done" : total == 1 ? "1 task" : "\(total) tasks"
        let day = id == TaskList.todayID
            ? Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            : list.dueLabel
        return [day, count, skipped > 0 ? "\(skipped) skipped" : nil].compactMap(\.self).joined(separator: " · ")
    }

    private func rows(_ page: ListPage) -> some View {
        let rows = Outline.unfolded(page.rows)
        let counts = ListPage.counts(page.rows)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(ListLine.lines(rows, insertion: editor.insertion, done: page.doneToday)) { line in
                Group {
                    switch line {
                    case let .row(row): self.row(row, in: rows, count: counts[row.id])
                    case let .insertion(insertion): insertionField(insertion)
                    case let .doneToday(count): doneLabel(count, isFirst: rows.isEmpty)
                    case let .done(item):
                        DoneLine(item: item) { editor.toggle(item) }
                            .keyTarget(.done(item.id)) { editor.toggle(item) }
                    }
                }
                .transition(.opacity)
            }
        }
        .coordinateSpace(.named(ListMetrics.rowSpace))
        .overlay(alignment: .topLeading) {
            if let target = editor.drag?.target {
                Capsule()
                    .fill(palette.accentColor)
                    .frame(height: 2)
                    .padding(.leading, CGFloat(target.depth) * ListMetrics.indent)
                    .offset(y: target.lineY - 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private func row(_ row: OutlineRow, in rows: [OutlineRow], count: (done: Int, total: Int)?) -> some View {
        VStack(spacing: 0) {
            line(row, in: rows, count: count)
                .shakes(editor.refusals.counts[row.id] ?? 0)
            if editor.detailsID == row.id {
                details(row)
            } else if let draft = editor.dueDraft, draft.item.id == row.id {
                DueEditor(draft: draft, editor: editor, focus: $focus)
                    .padding(.leading, 41)
                    .padding(.trailing, 13)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
    }

    private func line(_ row: OutlineRow, in rows: [OutlineRow], count: (done: Int, total: Int)?) -> some View {
        OutlineLine(row: row, editor: editor, isEditing: focus == .row(row.id)) { isHovered in
            if row.item.kind == .section {
                SectionLine(
                    item: row.item,
                    editor: editor,
                    count: count ?? (0, 0),
                    isHovered: isHovered,
                    focus: $focus
                )
            } else {
                TaskLine(
                    item: row.item,
                    link: editor.link(of: row.id),
                    editor: editor,
                    dot: dots.first { $0.id == row.id },
                    count: count,
                    canNest: row.depth == 0 && Outline.nesting(row.id, in: rows) != nil,
                    isHovered: isHovered,
                    focus: $focus
                )
            }
        }
    }

    private func insertionField(_ insertion: OutlineEditor.Insertion) -> some View {
        AddTaskField(
            text: Binding { insertion.text } set: { editor.insertion?.text = $0 },
            preview: editor.preview(insertion.text),
            depth: insertion.depth,
            isFocused: focus == .insertion,
            focus: $focus,
            field: .insertion
        ) {
            editor.submitInsertion()
        }
        .padding(.vertical, 2)
    }

    private func doneLabel(_ count: Int, isFirst: Bool) -> some View {
        Text("DONE TODAY · \(count)")
            .marginText(.monoLabel)
            .foregroundStyle(Color.Margin.textDim)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 8)
            .padding(.top, isFirst ? 4 : 14)
            .padding(.bottom, 4)
    }

    /// Keeps the line being typed in view.
    private func scroll(to focus: OutlineEditor.Focus?) {
        switch focus {
        case let .row(id): scroller.scrollTo(ListLine.LineID.item(id))
        case .insertion: scroller.scrollTo(ListLine.LineID.insertion)
        case .newTask: scroller.scrollTo(NotchView.screenID, anchor: .bottom)
        case .due: editor.dueDraft.map { scroller.scrollTo(ListLine.LineID.item($0.item.id)) }
        // The arrow keys' selection is already in view.
        case .title, .notes, .ticket, nil: break
        }
    }

    // MARK: - Naming a new list

    @ViewBuilder
    private var draft: some View {
        HStack(spacing: 10) {
            backButton
            TitleField(text: $model.draftTitle, detail: "New list · ↵ to start adding tasks") {
                startAddingTasks()
            }
            .focused($focus, equals: .title)
        }
        EmptyList()
    }

    /// ↵ in a new list's title. The cursor moves before the save, so nothing typed is lost.
    private func startAddingTasks() {
        guard model.hasDraftTitle else {
            NSSound.beep()
            focus = .title
            return
        }
        focus = .newTask
        Task {
            if await !model.createDraft() {
                focus = .title
            }
        }
    }

    private var addField: some View {
        AddTaskField(
            text: Binding { editor.newTasks[id] ?? "" } set: { editor.newTasks[id] = $0 },
            preview: editor.preview(editor.newTasks[id] ?? ""),
            depth: contents == nil ? 0 : editor.fittedNewTaskDepth,
            isFocused: focus == .newTask,
            focus: $focus,
            field: .newTask
        ) {
            guard !isDraft || model.hasDraftTitle else {
                NSSound.beep()
                focus = .title
                return
            }
            if isDraft {
                startAddingTasks()
            }
            editor.submitNewTask(to: id)
        }
        .keyTarget(.newTask, radius: NotchMetrics.cardRadius, showsRing: focus != .newTask) { focus = .newTask }
        .onChange(of: contents?.rows.count) {
            if focus == .newTask {
                scroll(to: .newTask)
            }
        }
    }
}

private extension ListDetailView {
    /// `/` in "Add a task": the templates it could stamp.
    @ViewBuilder var templatePicker: some View {
        if let templates = editor.templateMatches {
            TemplatePicker(
                templates: templates,
                highlighted: min(editor.templateHighlight, max(0, templates.count - 1))
            ) { editor.stamp($0) }
                .transition(.opacity)
        }
    }

    func details(_ row: OutlineRow) -> some View {
        TaskDetails(
            item: row.item,
            link: editor.link(of: row.id),
            editor: editor,
            depth: row.depth,
            focus: $focus
        )
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { editor.detailsHeight = $0 }
        .transition(.opacity)
    }
}

/// Everything in a list's body, in order. A task keeps its id when it moves to "Done today", so
/// it slides there.
private enum ListLine: Identifiable {
    case row(OutlineRow)
    case insertion(OutlineEditor.Insertion)
    case doneToday(Int)
    case done(Item)

    enum LineID: Hashable {
        case item(UUID)
        case insertion
        case doneToday
    }

    var id: LineID {
        switch self {
        case let .row(row): .item(row.id)
        case .insertion: .insertion
        case .doneToday: .doneToday
        case let .done(item): .item(item.id)
        }
    }

    static func lines(_ rows: [OutlineRow], insertion: OutlineEditor.Insertion?, done: [Item]) -> [ListLine] {
        var lines: [ListLine] = []
        for row in rows {
            lines.append(.row(row))
            if let insertion, insertion.after == row.id {
                lines.append(.insertion(insertion))
            }
        }
        if !done.isEmpty {
            lines.append(.doneToday(done.count))
            lines += done.map(ListLine.done)
        }
        return lines
    }
}

/// The title while it's being typed (Figma 49:2049).
private struct TitleField: View {
    @Environment(\.marginPalette) private var palette
    @Binding var text: String
    let detail: String
    let onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            TextField("Title", text: $text, prompt: Text("List name").foregroundStyle(Color.Margin.textDim))
                .textFieldStyle(.plain)
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
                .tint(palette.accentColor)
                .onSubmit(onSubmit)
                .frame(height: 19)
            Text(detail)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(height: 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Figma 49:2051.
private struct EmptyList: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(decorative: "icon-lists")
                .accessibilityHidden(true)
            Text("Empty list")
                .marginText(.bodyStrong)
                .foregroundStyle(Color.Margin.textSecondary)
                .frame(height: 18)
            Text("Type a task below and press ↵.")
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(height: 16)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .overlay {
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
                .strokeBorder(Color.Margin.borderRule, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
    }
}
