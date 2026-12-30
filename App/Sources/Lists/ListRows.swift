import MarginDesign
import MarginKit
import SwiftUI

/// What sits around a row's text: the yellow outline while typing, the hover color, the lines
/// that show nesting, and the drag handle in the margin.
struct OutlineLine<Content: View>: View {
    @Environment(\.marginPalette) private var palette
    let row: OutlineRow
    let editor: OutlineEditor
    let isEditing: Bool
    @ViewBuilder let content: (_ isHovered: Bool) -> Content
    @State private var isHovered = false
    @Environment(KeySelection.self) private var keys: KeySelection?

    private var isDragging: Bool {
        editor.drag?.id == row.id
    }

    /// A row stays lit while its menu is open, and the others don't light up under it.
    private var isLit: Bool {
        if let open = editor.menu.openID {
            return open == row.id
        }
        return (isHovered && editor.drag == nil) || isDragging || isSelected
    }

    /// Its details are showing under it.
    private var isOpen: Bool {
        editor.detailsID == row.id
    }

    /// The arrow keys are on it, or on its •••.
    private var isSelected: Bool {
        keys?.selected == .row(row.id) || keys?.selected == .rowMenu(row.id)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        content(isLit)
            .padding(.horizontal, 8)
            .frame(height: ListMetrics.height(of: row.item))
            .background {
                // Anywhere but the text and the buttons selects the row.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { select() }
            }
            .keyTarget(.row(row.id), showsRing: !isEditing) { editor.focus = .row(row.id) }
            .background {
                shape
                    .fill(isDragging ? Color.Margin.bgRaised : isLit || isOpen ? Color.Margin.bgPanel : .clear)
                    .shadow(color: .black.opacity(isDragging ? 0.5 : 0), radius: 20, y: 16)
                    .padding(.leading, isLit ? -ListMetrics.handleSpace : 0)
            }
            .overlay {
                if isEditing {
                    shape.strokeBorder(palette.accentColor)
                }
            }
            .overlay(alignment: .leading) {
                if isLit {
                    handle
                }
            }
            .rotationEffect(.degrees(isDragging ? 1 : 0))
            .offset(isDragging ? editor.drag?.offset ?? .zero : .zero)
            .padding(.leading, CGFloat(row.depth) * ListMetrics.indent)
            .background(alignment: .leading) { NestLines(depth: row.depth) }
            // The handle's space counts, so reaching for it doesn't lose the hover.
            .padding(.leading, ListMetrics.handleSpace)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .padding(.leading, -ListMetrics.handleSpace)
            .animation(Motion.hover, value: isLit)
            .zIndex(isDragging ? 1 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(row.item.text)
            .modifier(RowActions(item: row.item, editor: editor))
    }

    private func select() {
        editor.focus = nil
        keys?.select(.row(row.id))
    }

    private var handle: some View {
        Image(decorative: "icon-drag")
            .foregroundStyle(Color.Margin.textDim)
            .frame(width: ListMetrics.handleSpace + 4, height: ListMetrics.height(of: row.item))
            .contentShape(Rectangle())
            .offset(x: -ListMetrics.handleSpace)
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named(ListMetrics.rowSpace))
                    .onChanged { editor.drag(row.id, by: $0.translation, pointerY: $0.location.y) }
                    .onEnded { _ in editor.endDrag() }
            )
            .tip("Drag to move")
            .accessibilityHidden(true)
    }
}

/// What VoiceOver can do with a row, since its ••• and drag handle only show on hover. On the
/// row and on its text, which is where VoiceOver lands.
private struct RowActions: ViewModifier {
    let item: Item
    let editor: OutlineEditor

    func body(content: Content) -> some View {
        content.accessibilityActions {
            Button("More options") { editor.menu.open(item.id) }
            if item.kind == .task {
                Button(editor.detailsID == item.id ? "Close details" : "Open details") {
                    editor.toggleDetails(item.id)
                }
            }
            Button("Move up") { editor.shift(item.id, down: false) }
            Button("Move down") { editor.shift(item.id, down: true) }
        }
    }
}

/// A row's text, which you can click and type in.
///
/// The field is always there but only shows its text while it has the cursor: a plain `Text`
/// can be crossed out and shortened in the middle with "…", which a field can't.
struct LineText: View {
    @Environment(\.marginPalette) private var palette
    let item: Item
    let editor: OutlineEditor
    let style: MarginTextStyle
    let color: Color
    var isCrossedOut = false
    var focus: FocusState<OutlineEditor.Focus?>.Binding
    @Environment(KeySelection.self) private var keys: KeySelection?

    private var rowKind: String {
        if item.kind == .section {
            return "Section"
        }
        return switch item.state {
        case .open: "Task"
        case .done: "Done task"
        case .skipped: "Skipped task"
        }
    }

    var body: some View {
        let isEditing = focus.wrappedValue == .row(item.id)
        let text = editor.text(of: item)
        Text(text.isEmpty ? " " : text)
            .marginText(style)
            .strikethrough(isCrossedOut)
            .foregroundStyle(color)
            .lineLimit(1)
            .opacity(isEditing ? 0 : 1)
            .frame(maxWidth: item.kind == .section ? nil : .infinity, alignment: .leading)
            // The field over it says the same words, and is the one you can edit.
            .accessibilityHidden(true)
            .overlay(alignment: .leading) {
                TextField("", text: Binding { text } set: { editor.setText($0, of: item) })
                    .textFieldStyle(.plain)
                    .marginText(style)
                    .foregroundStyle(isEditing ? color : .clear)
                    .tint(palette.accentColor)
                    .focused(focus, equals: .row(item.id))
                    .onSubmit { editor.openLine(below: item.id) }
                    // The words are its value; the label says what kind of line it is.
                    .accessibilityLabel(rowKind)
                    .modifier(RowActions(item: item, editor: editor))
                    // Room for the next letter before the text behind it widens.
                    .padding(.trailing, item.kind == .section ? -16 : 0)
            }
            .overlay(alignment: .leading) {
                // The field is as wide as the row. Past the end of the text, a click selects.
                if !isEditing, item.kind == .task {
                    HStack(spacing: 0) {
                        Text(text.isEmpty ? " " : text)
                            .marginText(style)
                            .lineLimit(1)
                            .hidden()
                            .allowsHitTesting(false)
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editor.focus = nil
                                keys?.select(.row(item.id))
                            }
                    }
                }
            }
    }
}

/// A task: checkbox, its notch dot if it has one, text, and what there is to know about it.
struct TaskLine: View {
    @Environment(\.marginPalette) private var palette
    let item: Item
    let link: ItemLink?
    let editor: OutlineEditor
    /// Nil when the task isn't in the top five.
    let dot: ShownDot?
    /// Tasks under it, if any.
    let count: (done: Int, total: Int)?
    let canNest: Bool
    let isHovered: Bool
    var focus: FocusState<OutlineEditor.Focus?>.Binding

    var body: some View {
        let isFinishing = dot?.isFinishing ?? editor.isFinishing(item)
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                TaskCheckbox(item: item, isBlocking: editor.refusals.blockers.contains(item.id)) { editor.toggle(item) }
                if let dot {
                    RowDot(dot: dot)
                        .allowsHitTesting(false)
                }
                LineText(
                    item: item,
                    editor: editor,
                    style: .body,
                    color: textColor,
                    isCrossedOut: isFinishing || item.state == .skipped,
                    focus: focus
                )
            }
            if focus.wrappedValue == .row(item.id) {
                if canNest {
                    Text("tab → nest")
                        .marginText(.monoMeta)
                        .foregroundStyle(palette.accentColor)
                        .accessibilityHidden(true)
                }
            } else {
                TaskMeta(item: item, link: link) { editor.editDue(of: item) }
            }
            if let count {
                Text("\(count.done)/\(count.total)")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.textDim)
                    .accessibilityLabel("\(count.done) of \(count.total) done")
            }
            if isHovered {
                RowMenuButton(item: item, menu: editor.menu)
            }
        }
    }

    private var textColor: Color {
        switch item.state {
        case .open: Color.Margin.textPrimary
        case .done: Color.Margin.textDim
        case .skipped: Color.Margin.textMuted
        }
    }
}

struct TaskCheckbox: View {
    let item: Item
    /// In the way of the task above it, which was just refused.
    var isBlocking = false
    let onToggle: () -> Void

    private var icon: String {
        switch item.state {
        case .open: "icon-checkbox"
        case .done: "icon-checkbox-done"
        case .skipped: "icon-checkbox-skipped"
        }
    }

    var body: some View {
        Button(action: onToggle) { CheckboxIcon(name: icon, isBlocking: isBlocking) }
            .buttonStyle(CheckboxStyle())
            .accessibilityLabel(item.state == .open ? "Complete \(item.text)" : "Reopen \(item.text)")
    }
}

/// Who added a task, its ticket, and when it's due or that it was skipped.
struct TaskMeta: View {
    let item: Item
    let link: ItemLink?
    /// Clicking the date changes it.
    let onEditDue: () -> Void

    var body: some View {
        if item.state == .open, case let .mcp(app) = item.source {
            SourceBadge(app: app)
        }
        if let noteID = item.noteLine?.noteID {
            NoteBadge(noteID: noteID)
        }
        if let link {
            TicketChip(link: link)
        }
        if item.state == .skipped {
            label("skipped", Color.Margin.textDim)
        } else if item.state == .open {
            if let due = item.due {
                Button(action: onEditDue) { dueLabel(due) }
                    .buttonStyle(.plain)
                    .tip("Change due date")
                    .accessibilityHint("Changes the due date")
            }
        }
    }

    @ViewBuilder
    private func dueLabel(_ due: DueDate) -> some View {
        if due.isOverdue(now: Date(), calendar: .autoupdatingCurrent) {
            label("overdue", Color.Margin.statusOverdue)
        } else {
            label(
                DateLabels.due(
                    due,
                    now: Date(),
                    calendar: .autoupdatingCurrent,
                    locale: .autoupdatingCurrent
                ),
                Color.Margin.textDim
            )
        }
    }

    private func label(_ text: String, _ color: Color) -> some View {
        Text(text)
            .marginText(.monoMeta)
            .foregroundStyle(color)
    }
}

/// The ••• on a hovered row.
struct RowMenuButton: View {
    let item: Item
    let menu: MenuModel

    var body: some View {
        Button { menu.open(item.id) } label: { Image(decorative: "icon-more") }
            .buttonStyle(.margin(.icon))
            .menuAnchor(isOpen: menu.openID == item.id)
            .keyTarget(.rowMenu(item.id)) { menu.open(item.id) }
            .tip("More")
            .accessibilityLabel("More for \(item.text)")
    }
}

/// A task finished today, under "Done today" (Figma 49:4008).
struct DoneLine: View {
    let item: Item
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            TaskCheckbox(item: item, onToggle: onToggle)
            Text(item.text)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textDim)
                .lineLimit(1)
                .tip(item.text)
            Spacer(minLength: 0)
            if let completedAt = item.completedAt {
                TimelineView(.explicit([completedAt, completedAt.addingTimeInterval(Self.justNow)])) { context in
                    if context.date.timeIntervalSince(completedAt) < Self.justNow {
                        Text("just now")
                            .marginText(.monoMeta)
                            .foregroundStyle(Color.Margin.statusOnline)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: ListMetrics.taskHeight)
        .accessibilityElement(children: .contain)
    }

    private static let justNow: TimeInterval = 60
}

/// A `##` heading with how much under it is done. The chevron folds it.
struct SectionLine: View {
    let item: Item
    let editor: OutlineEditor
    let count: (done: Int, total: Int)
    let isHovered: Bool
    var focus: FocusState<OutlineEditor.Focus?>.Binding

    var body: some View {
        HStack(spacing: 10) {
            Button { editor.setFolded(!item.isFolded, item.id) } label: {
                Image(decorative: "icon-chevron")
                    .rotationEffect(.degrees(item.isFolded ? -90 : 0))
                    .animation(ListsMotion.rows, value: item.isFolded)
            }
            .buttonStyle(CheckboxStyle())
            .tip(item.isFolded ? "Unfold" : "Fold", key: "⌘.")
            .accessibilityLabel(item.isFolded ? "Unfold \(item.text)" : "Fold \(item.text)")
            LineText(
                item: item,
                editor: editor,
                style: .sectionTitle,
                color: Color.Margin.textPrimary,
                focus: focus
            )
            Text("\(count.done)/\(count.total)")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
                .accessibilityLabel("\(count.done) of \(count.total) done")
            Spacer(minLength: 0)
            if isHovered {
                RowMenuButton(item: item, menu: editor.menu)
            }
        }
    }
}

extension MarginTextStyle {
    /// A section heading in a list (Figma "Section Row"), not a named style yet.
    static let sectionTitle = MarginTextStyle(family: .body, weight: 600, size: 14, tracking: -0.2, lineHeight: 1)
}

/// The thin lines that show which lines belong together.
struct NestLines: View {
    let depth: Int

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(0 ..< depth, id: \.self) { level in
                Rectangle()
                    .fill(Color.Margin.borderRule)
                    .frame(width: 1)
                    .offset(x: CGFloat(level) * ListMetrics.indent + ListMetrics.nestLine)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

/// Sizes from the list frames (Figma 25:2198).
enum ListMetrics {
    static let taskHeight: CGFloat = 34
    static let sectionHeight: CGFloat = 36
    /// How far each level moves in.
    static let indent: CGFloat = 32
    /// Where a level's line sits, from the left of its parent.
    static let nestLine: CGFloat = 15
    /// The drag handle's room, in the margin left of a row.
    static let handleSpace: CGFloat = 12
    /// Coordinate space of the rows, for dragging.
    static let rowSpace = "rows"

    static func height(of item: Item) -> CGFloat {
        item.kind == .section ? sectionHeight : taskHeight
    }
}
