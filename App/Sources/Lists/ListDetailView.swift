import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// One list: its title, progress and lines, with a field at the end to add more (Figma 25:2059).
/// Also the page for naming a new list (L1.2). Nesting and folding come with GGS-112.
struct ListDetailView: View {
    let id: UUID
    @Bindable var model: ListsModel
    /// The dots, for the rows that have one.
    let dots: [ShownDot]
    let onBack: () -> Void
    /// Brings the add field back into view after a row pushed it down.
    let onScrollToEnd: () -> Void
    @FocusState private var focus: Field?

    enum Field {
        case title
        case newTask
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
            }
        }
        .padding(.horizontal, contents == nil && !isDraft ? 0 : NotchMetrics.panelPadding)
        .padding(.bottom, contents == nil && !isDraft ? 0 : NotchMetrics.panelPadding)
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
        let page = ListPage(
            contents.rows,
            of: id,
            finishing: Set(dots.filter(\.isFinishing).map(\.id)),
            now: Date(),
            calendar: .autoupdatingCurrent
        )
        let progress = model.index.first { $0.id == id }
        header(contents.list, progress: progress)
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

    private func header(_ list: TaskList, progress: ListProgress?) -> some View {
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
                PageTitle(title: list.displayTitle, detail: detail(list, progress))
            }
            if id != TaskList.todayID {
                Menu {
                    Button("Rename") { model.renaming = list.title }
                    Divider()
                    Button("Delete List", role: .destructive) { model.delete(list) }
                } label: {
                    Image("icon-more")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.margin(.icon))
                .fixedSize()
                .help("More")
                .accessibilityLabel("More")
            }
        }
    }

    private var backButton: some View {
        Button(action: onBack) { Image("icon-back") }
            .buttonStyle(.margin(.icon))
            .help("Back")
            .accessibilityLabel("Back")
    }

    /// "Due Fri, Dec 4 · 5 of 9 done", or "3 tasks" before any are done.
    private func detail(_ list: TaskList, _ progress: ListProgress?) -> String {
        let done = progress?.done ?? 0
        let total = progress?.total ?? 0
        let count = done > 0 ? "\(done) of \(total) done" : total == 1 ? "1 task" : "\(total) tasks"
        let day = id == TaskList.todayID
            ? Date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            : list.dueLabel
        return [day, count].compactMap(\.self).joined(separator: " · ")
    }

    private func rows(_ page: ListPage) -> some View {
        let counts = ListPage.sectionCounts(page.rows)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(page.rows) { row in
                Group {
                    if row.item.kind == .section {
                        SectionRow(title: row.item.text, count: counts[row.id] ?? (0, 0))
                    } else {
                        ListTaskRow(item: row.item, dot: dot(for: row.item)) { model.toggle(row.item) }
                    }
                }
                .padding(.leading, CGFloat(row.depth) * ListMetrics.indent)
                .background(alignment: .leading) { NestLines(depth: row.depth) }
                .transition(.opacity)
            }
            if !page.doneToday.isEmpty {
                Text("DONE TODAY · \(page.doneToday.count)")
                    .marginText(.monoLabel)
                    .foregroundStyle(Color.Margin.textMuted)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 8)
                    .padding(.top, page.rows.isEmpty ? 4 : 14)
                    .padding(.bottom, 6)
                ForEach(page.doneToday) { item in
                    ListTaskRow(item: item, dot: nil) { model.toggle(item) }
                        .transition(.opacity)
                }
            }
        }
    }

    private func dot(for item: Item) -> ShownDot? {
        dots.first { $0.id == item.id }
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
            text: Binding { model.newTasks[id] ?? "" } set: { model.newTasks[id] = $0 },
            isFocused: focus == .newTask
        ) {
            guard !isDraft || model.hasDraftTitle else {
                NSSound.beep()
                focus = .title
                return
            }
            focus = .newTask
            Task {
                await model.addTask(to: id)
                onScrollToEnd()
            }
        }
        .focused($focus, equals: .newTask)
    }
}

/// The title while it's being typed (Figma 49:2049).
private struct TitleField: View {
    @Binding var text: String
    let detail: String
    let onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            TextField("Title", text: $text, prompt: Text("List name").foregroundStyle(Color.Margin.textDim))
                .textFieldStyle(.plain)
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
                .tint(Color.Margin.accentHighlighter)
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
            Image("icon-lists")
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

/// Always the last line (Figma 49:2059, and 49:2259 while typing).
private struct AddTaskField: View {
    @Binding var text: String
    let isFocused: Bool
    let onSubmit: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
        HStack(spacing: 8) {
            Image("icon-plus")
                .foregroundStyle(Color.Margin.textMuted)
                .accessibilityHidden(true)
            TextField("Add a task", text: $text, prompt: Text("Add a task…").foregroundStyle(Color.Margin.textDim))
                .textFieldStyle(.plain)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textPrimary)
                .tint(Color.Margin.accentHighlighter)
                .onSubmit(onSubmit)
            if isFocused, !text.isEmpty {
                Text("↵ add")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textDim)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 40)
        .background(Color.Margin.bgPanel, in: shape)
        .overlay(shape.strokeBorder(isFocused ? Color.Margin.accentHighlighter : Color.Margin.borderRule))
        .contentShape(shape)
    }
}

/// Sizes from the list frames (Figma 25:2198).
enum ListMetrics {
    /// How far each level moves in.
    static let indent: CGFloat = 32
    /// Where a level's line sits, from the left of its parent.
    static let nestLine: CGFloat = 15
}
