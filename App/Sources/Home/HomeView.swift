import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// The dashboard (Figma 24:1696): the date, capture, Up next, notes and lists.
struct HomeView: View {
    let model: HomeModel
    let menu: MenuModel
    let onOpen: (PanelRoute) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            // A note keeps its words as typed.
            let preview = model.mode == .note
                ? CapturePreview()
                : model.preview(model.draft)
            CaptureField(
                model: model,
                menu: menu,
                preview: preview,
                destination: preview.list ?? model.destination
            )
            // Its suggestions lie over what's below.
            .zIndex(1)
            if !preview.chips.isEmpty {
                CaptureChips(preview: preview)
                    .transition(.opacity)
            }
            if let contents = model.contents {
                cards(contents)
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
    }

    @ViewBuilder
    private func cards(_ contents: HomeContents) -> some View {
        switch HomeState(contents) {
        case .firstRun:
            HomeEmptyCard(
                icon: "icon-lists",
                title: "Nothing yet",
                hint: "Type anything above and press ↵. That’s a to-do."
            )
            HomeEmptyCard(
                icon: "icon-note",
                title: "No notes",
                hint: "⇧↵ in the field above saves it as a note instead."
            )
        case let .allClear(tomorrow):
            AllClearCard(tomorrow: tomorrow) {
                onOpen(tomorrow > 0 ? .list(id: contents.trackedListID.uuidString) : .lists)
            }
            usualNotesAndLists(contents)
        case .usual:
            UpNextCard(
                dots: model.dots.dots,
                links: contents.links,
                refusals: model.refusals,
                total: contents.upNext.count,
                list: contents.lists.first { $0.id == contents.trackedListID }?.list,
                onComplete: model.complete,
                onOpen: { onOpen(.list(id: $0.listID.uuidString)) },
                onOpenList: { onOpen(.list(id: contents.trackedListID.uuidString)) }
            )
            usualNotesAndLists(contents)
        }
    }

    @ViewBuilder
    private func usualNotesAndLists(_ contents: HomeContents) -> some View {
        if !contents.pinnedNotes.isEmpty {
            NotesCard(title: "Pinned", notes: contents.pinnedNotes, onOpen: open)
        }
        HStack(alignment: .top, spacing: 12) {
            NotesCard(title: "Recent notes", notes: contents.recentNotes, onOpen: open)
            ListsCard(lists: Array(contents.lists.filter { $0.id != TaskList.todayID }.prefix(3))) { list in
                onOpen(.list(id: list.id.uuidString))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 1) {
                Group {
                    if isFirstRun {
                        Text("Welcome to Margin")
                    } else {
                        Text(context.date, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                    }
                }
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
                .frame(height: 19)
                Text(isFirstRun ? "Your list lives in the notch." : progress)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .frame(height: 16)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var isFirstRun: Bool {
        model.contents.map { HomeState($0) == .firstRun } ?? false
    }

    private var progress: String {
        guard let contents = model.contents else { return " " }
        let total = contents.doneToday.count + contents.today.count
        return total == 0 ? "Nothing planned" : "\(contents.doneToday.count) of \(total) done today"
    }

    private func open(_ note: NoteSummary) {
        onOpen(.note(id: note.id.uuidString))
    }
}

/// The rounded panel behind each group on Home, with its small capital heading.
struct HomeCard<Trailing: View, Content: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title.uppercased())
                    .marginText(.monoLabel)
                    .foregroundStyle(Color.Margin.textMuted)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
                if let detail {
                    Text(detail)
                        .marginText(.monoMeta)
                        .foregroundStyle(Color.Margin.textDim)
                }
                Spacer(minLength: 0)
                trailing
            }
            .frame(height: 16)
            .padding(.horizontal, 8)
            content
        }
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
    }
}

/// One quiet line in a card that has nothing to show.
struct HomeHint: View {
    let text: String

    var body: some View {
        Text(text)
            .marginText(.small)
            .foregroundStyle(Color.Margin.textDim)
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
    }
}

/// A clickable row's background: clear, then lighter on hover and press.
struct HomeRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        private var background: Color {
            if configuration.isPressed {
                return Color.Margin.statePressed
            }
            return isHovered ? Color.Margin.stateHover : .clear
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
            configuration.label
                .background(background, in: shape)
                .contentShape(shape)
                .animation(configuration.isPressed ? Motion.press : Motion.hover, value: background)
                .onHover { isHovered = $0 }
        }
    }
}
