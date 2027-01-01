import MarginDesign
import MarginKit
import MarginStore
import Observation
import SwiftUI

/// What the notch view draws. `PanelController` owns it and drives open and close.
@MainActor
@Observable
final class NotchModel {
    var geometry: NotchGeometry
    /// The chin is out of the notch. False before launch finishes and while quitting.
    var showsChin = false
    /// The chin's mark is in place. It pops in just after the chin.
    var showsChinMark = false
    var isOpen = false
    /// The wallpaper behind the chin is so dark that the chin needs an edge.
    var isBackdropBlack = false
    /// Set when the panel opens, so Quick actions turn into the nav row where they are
    /// instead of retracting into the chin. Cleared the next time they show.
    var quickActionsBecomeNavRow = false
    /// Quick actions float under the chin (closed panel only).
    var showsQuickActions = false
    /// Keyboard focus in Quick actions when they came from ⌥↓; nil when hover showed them.
    var quickActionFocus: PanelSection?
    /// The pointer has rested on a Quick actions button since they last appeared.
    var quickActionsEngaged = false
    /// Lists and Notes have slid out from behind the logo button.
    var quickActionsSidesOut = false
    /// The panel's screen stack; also where a click on the notch reopens it.
    var router = PanelRouter()
    /// What the arrow keys are on.
    let keys = KeySelection()
    /// The message under the open panel.
    let toasts = ToastModel()
    /// Height of the open panel. Follows the showing screen's content.
    var openHeight: CGFloat = 320
    /// Width of the open panel: wider while a note shows, for its sidebar (N10).
    var openWidth: CGFloat = Size.panelWidth
    /// The least height of an open note's screen: as tall as the Notes page was, so opening
    /// a note doesn't shrink the panel.
    var noteScreenHeight: CGFloat = NotchMetrics.noteMinScreenHeight

    init(geometry: NotchGeometry) {
        self.geometry = geometry
    }
}

/// The closed notch and chin, and the open panel that grows out of them.
///
/// Laid out from the top center of the window, so the shapes stay put while the window
/// itself switches between the closed and open frames.
struct NotchView: View {
    let model: NotchModel
    let home: HomeModel
    let lists: ListsModel
    let notes: NotesModel
    let connections: ConnectionsModel
    let search: SearchModel
    let feedback: FeedbackModel
    /// Clicking the notch or chin: opens the closed panel, closes the open one.
    let onTapNotch: () -> Void
    let onPick: (PanelSection) -> Void
    let onUndo: (CommandLog.Entry.ID) -> Void
    /// The showing screen's full height changed, or a different screen is showing.
    let onScreenHeight: (CGFloat) -> Void
    let onMenuHeight: (CGFloat) -> Void
    let onRouteChange: (PanelRoute, PanelRoute) -> Void
    /// Links the chin's mark and the logo button's, so the mark travels between them.
    @Namespace private var glyphSpace
    @State private var isChinHovered = false
    @AppStorage(ShellPreferences.notchIdleKey) private var idle = NotchIdle.dots
    @AppStorage(ShellPreferences.accentKey) private var accent = MarginAccent.yellow
    @AppStorage(ShellPreferences.colorlessKey) private var isColorless = false
    @AppStorage(ShellPreferences.lineDotsKey) private var prefersLineDots = false

    private var showsTaskDots: Bool {
        idle == .dots
    }

    /// With "Nothing", the closed notch is only the notch: no chin until something comes out.
    private var showsClosedChin: Bool {
        model.showsChin && (idle != .nothing || model.isOpen || model.showsQuickActions)
    }

    /// Empty when there are no tasks or the setting is off; the chin then shows the Margin mark.
    private var dots: [ShownDot] {
        showsTaskDots ? home.dots.dots : []
    }

    /// Tucked up under the notch while there are tasks.
    private var isMarkTucked: Bool {
        showsTaskDots && !home.dots.showsMark
    }

    private var chinWidth: CGFloat {
        ChinDots.chinWidth(dots: showsTaskDots ? home.dots.slots : 0)
    }

    private var notch: CGRect {
        model.geometry.notch
    }

    private var metrics: NotchGeometry.Metrics {
        model.geometry.metrics
    }

    var body: some View {
        ZStack(alignment: .top) {
            panelBody

            ChinShape(shoulder: NotchMetrics.chinShoulder)
                .fill(Color.Margin.bgNotch)
                .overlay {
                    ChinEdge(shoulder: NotchMetrics.chinShoulder)
                        .stroke(.white.opacity(NotchMetrics.hairlineOpacity), lineWidth: 1)
                        // Keeps the inner half: one pixel on a Retina display.
                        .clipShape(ChinShape(shoulder: NotchMetrics.chinShoulder))
                        // Open, the chin is part of the panel.
                        .opacity(model.isBackdropBlack && !model.isOpen ? 1 : 0)
                        .animation(Motion.hover, value: model.isBackdropBlack)
                }
                .frame(width: chinWidth, height: metrics.chinHeight)
                .scaleEffect(x: showsClosedChin ? 1 : 0.7, y: showsClosedChin ? 1 : 0, anchor: .top)
                .offset(y: notch.height)

            if !dots.isEmpty {
                ChinDots(dots: dots, isOut: model.showsChinMark)
                    .opacity(home.dots.groupOpacity)
                    .frame(height: metrics.chinHeight)
                    .scaleEffect(model.isOpen ? Size.dotScaleOpen : 1)
                    // The open panel's close arrow takes their place on hover.
                    .opacity(!model.showsChinMark || showsCloseArrow ? 0 : 1)
                    .offset(y: notch.height)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            // With no tasks the chin shows the Margin mark.
            // While Quick actions or the panel are out, the mark lives on the logo button instead.
            if dots.isEmpty, idle != .nothing, !model.showsQuickActions, !model.isOpen {
                MarginGlyph()
                    .fill(Color.Margin.textPrimary)
                    .matchedGeometryEffect(id: GlyphID.mark, in: glyphSpace)
                    .frame(width: Size.dot, height: Size.dot)
                    .scaleEffect(model.showsChinMark ? 1 : 0)
                    .opacity(model.showsChinMark && !isMarkTucked ? 1 : 0)
                    .offset(y: isMarkTucked && !DotAnimator.isReduced ? -DotMotion.underNotch : 0)
                    .offset(y: notch.height + (metrics.chinHeight - Size.dot) / 2)
                    .allowsHitTesting(false)
            }

            if showsCloseArrow {
                Image(systemName: "chevron.compact.up")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isChinHovered ? Color.Margin.textPrimary : Color.Margin.textMuted)
                    .frame(height: metrics.chinHeight)
                    .offset(y: notch.height)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            // The click target for the notch and chin, above the shapes.
            Color.clear
                .frame(width: max(notch.width, chinWidth), height: notch.height + metrics.chinHeight)
                .contentShape(Rectangle())
                .onTapGesture(perform: onTapNotch)
                .onHover { hovering in
                    withAnimation(Motion.hover) { isChinHovered = hovering }
                }
                .accessibilityElement()
                .accessibilityLabel(model.isOpen ? "Close Margin" : "Open Margin")
                .accessibilityValue(UpNext.summary(
                    home.contents?.upNext ?? [],
                    now: Date(),
                    calendar: .autoupdatingCurrent
                ))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onTapNotch)

            if model.showsQuickActions, !model.isOpen {
                QuickActionsRow(
                    focus: model.quickActionFocus,
                    sidesOut: model.quickActionsSidesOut,
                    glyphSpace: glyphSpace,
                    onPick: onPick,
                    onButtonHover: { model.quickActionsEngaged = true }
                )
                .offset(y: notch.height + metrics.chinHeight + QuickActionsMetrics.gap)
                .transition(QuickActionsTransition(model: model))
                // Stays above the panel while it fades into the nav row.
                .zIndex(1)
            }

            // Masked outside the `if`, so content never shows past the panel's edge while it
            // grows or shrinks.
            ZStack(alignment: .top) {
                if model.isOpen {
                    VStack(spacing: 0) {
                        NavRow(
                            selected: model.router.current.section,
                            lit: model.router.current == .home ? home.capturingFor : nil,
                            glyphSpace: glyphSpace
                        ) {
                            model.router.go(to: PanelRoute($0))
                        }
                        ScrollViewReader { scroller in
                            ScrollView(.vertical) {
                                screen(scroller)
                                    .environment(\.noteLinks, NoteLinks(
                                        title: { id in notes.all.first { $0.id == id }?.title },
                                        open: { model.router.push(.note(id: $0.uuidString)) }
                                    ))
                                    .onGeometryChange(for: CGFloat.self, of: \.size.height, action: onScreenHeight)
                                    .id(model.router.current)
                                    .transition(.opacity)
                                    .id(Self.screenID)
                            }
                            .scrollBounceBehavior(.basedOnSize)
                            .scrollIndicators(.never)
                            // Pages scroll under a margin as wide as the sides, never right up to the edge.
                            .padding(.bottom, NotchMetrics.scrollBottomInset)
                            .onChange(of: model.keys.selected) { _, new in
                                guard let new, !new.isSection else { return }
                                if model.keys.stops[new] != nil {
                                    withAnimation(Motion.hover) { scroller.scrollTo(new) }
                                } else {
                                    // On a page that's still fading in. Scrolling now would shift it.
                                    Task {
                                        try? await Task.sleep(for: .milliseconds(250))
                                        if model.keys.selected == new {
                                            scroller.scrollTo(new)
                                        }
                                    }
                                }
                            }
                        }
                        .animation(Motion.hover, value: model.router.current)
                    }
                    .frame(width: model.geometry.openFrame(height: model.openHeight, width: model.openWidth).width)
                    .padding(.top, notch.height + metrics.chinHeight)
                    .frame(height: model.openHeight, alignment: .top)
                    .tracksKeyTargets(model.keys)
                    // A link opens in the browser, so get out of its way.
                    .environment(\.openURL, OpenURLAction { _ in
                        onTapNotch()
                        return .systemAction
                    })
                    .overlayPreferenceValue(MenuAnchor.self) { anchor in
                        MenuOverlay(
                            anchor: anchor,
                            content: MenuContent.open(lists: lists, home: home, notes: notes),
                            menu: lists.menu,
                            top: notch.height + metrics.chinHeight,
                            onClose: { lists.menu.close() },
                            onNeededHeight: onMenuHeight
                        )
                    }
                    .onChange(of: model.router.current) { old, new in
                        lists.menu.close()
                        onRouteChange(old, new)
                    }
                    .transition(.opacity)
                }
            }
            .mask(alignment: .top) { panelBody }

            if model.isOpen, let toast = model.toasts.current {
                ToastView(toast: toast, onUndo: onUndo) { route in
                    model.toasts.dismiss()
                    // On top of where you are, so Back comes back here.
                    model.router.push(route)
                }
                .offset(y: model.openHeight + ToastMetrics.gap)
                .transition(ToastTransition())
                .id(toast.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Margin")
        .environment(\.marginPalette, MarginPalette(
            accent: accent,
            isColorless: isColorless,
            prefersLineDots: prefersLineDots
        ))
        // Long text keeps both ends: "longw…rd", not "longwo…" (spec: Text).
        .truncationMode(.middle)
    }

    static let screenID = "screen"

    @ViewBuilder
    private func screen(_ scroller: ScrollViewProxy) -> some View {
        switch model.router.current {
        case .home:
            HomeView(model: home, menu: lists.menu) { model.router.push($0) }
        case .lists:
            ListsView(
                model: lists,
                onOpen: { model.router.push(.list(id: $0.uuidString)) },
                onNewList: { model.router.push(.list(id: lists.startDraft().uuidString)) }
            )
        case let .list(id):
            ListDetailView(
                id: UUID(uuidString: id) ?? UUID(),
                model: lists,
                dots: home.dots.dots,
                onBack: { model.router.back() },
                scroller: scroller
            )
        case .notes:
            NotesView(
                model: notes,
                onOpen: { model.router.push(.note(id: $0.uuidString)) },
                onNewNote: { model.router.push(.note(id: notes.newNoteID(in: $0).uuidString)) }
            )
        case let .note(id):
            NoteView(
                editor: notes.open(UUID(uuidString: id) ?? UUID()),
                model: notes,
                minHeight: model.noteScreenHeight,
                onBack: { model.router.back() },
                onOpenNote: { model.router.push(.note(id: $0.uuidString)) },
                onSwitchNote: { model.router.go(to: .note(id: $0.uuidString)) },
                onNewNote: { model.router.go(to: .note(id: notes.newNoteID(in: $0).uuidString)) }
            )
            .id(id)
        case .search:
            SearchView(
                model: search,
                onOpenNote: { model.router.push(.note(id: $0.uuidString)) },
                onOpenList: { model.router.push(.list(id: $0.uuidString)) }
            )
        case .settings:
            settings
        case .feedback:
            FeedbackView(model: feedback) { model.router.back() }
        case let .connect(client):
            ConnectView(kind: AIClient(rawValue: client) ?? .other, model: connections) { model.router.back() }
                .id(client)
        default:
            PanelPlaceholder(router: model.router) { model.router.back() }
        }
    }

    /// The black shape: the hardware notch when closed, the whole panel when open.
    private var panelBody: some View {
        PanelShape(bottomRadius: model.isOpen ? metrics.panelRadius : metrics.notchRadius)
            .fill(Color.Margin.bgNotch)
            .frame(
                width: model.isOpen ? model.geometry.openFrame(height: model.openHeight, width: model.openWidth)
                    .width : closedBodyWidth,
                height: model.isOpen ? model.openHeight : notch.height
            )
    }

    /// With no notch, the panel grows out of the pill, so it starts at the pill's width.
    private var closedBodyWidth: CGFloat {
        model.geometry.hasNotch ? notch.width : chinWidth
    }

    /// The open panel's chin closes it. With no tasks the arrow always shows; with tasks the
    /// dots stay, and the arrow takes their place on hover.
    private var showsCloseArrow: Bool {
        model.isOpen && (dots.isEmpty || isChinHovered)
    }
}

private extension NotchView {
    var settings: some View {
        SettingsView(
            onConnect: { model.router.push(.connect(client: $0.rawValue)) },
            onFeedback: { model.router.push(.feedback) },
            connections: connections,
            feedback: feedback
        )
    }
}

/// Ids for `matchedGeometryEffect` between the chin and Quick actions.
enum GlyphID {
    static let mark = "margin.mark"
}

/// Stand-in for each screen until its own issue builds it.
private struct PanelPlaceholder: View {
    let router: PanelRouter
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
            Text("This screen isn't built yet.")
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
        .frame(height: 200, alignment: .top)
        .overlay(alignment: .topLeading) {
            if router.canGoBack {
                Button(action: onBack) { Image(systemName: "chevron.left") }
                    .buttonStyle(.margin(.icon))
                    .accessibilityLabel("Back")
                    .keyTarget(.back, action: onBack)
                    .padding(.leading, NotchMetrics.panelPadding)
            }
        }
    }

    private var title: String {
        router.current.section.title
    }
}

/// Shell sizes not yet in the Figma "Margin / Size" collection. Move each one into
/// design/tokens.json once it is a Figma variable.
enum NotchMetrics {
    /// Chin height below the notch line. Figma 24:1668 draws it 12.7 pt tall at 0.88 scale.
    static let chinHeight: CGFloat = 14
    /// How far the chin's shoulders curve in. Figma 181:8980 ("Chin shape").
    static let chinShoulder: CGFloat = 6
    /// The chin's edge over a black wallpaper: there if you look for it.
    static let hairlineOpacity = 0.28
    /// Open panel bottom corners (Figma 24:1816).
    static let panelRadius: CGFloat = 28
    /// Cards inside the panel. The panel's corner less the padding, so the two curves share a
    /// center and the gap between them stays even all the way around.
    static let cardRadius = panelRadius - panelPadding
    /// The open panel while a note shows: room for the notes sidebar (Figma N10.1 375:10178).
    static let notePanelWidth: CGFloat = 720
    /// An open note's screen is never shorter than this, so there's room to write.
    static let noteMinScreenHeight: CGFloat = 440
    /// Room between where a page scrolls out of sight and the panel's bottom edge: the same
    /// as at its sides, so pages don't pad their own bottoms.
    static let scrollBottomInset: CGFloat = panelPadding
    /// Side padding inside the open panel (Figma 24:1816).
    static let panelPadding: CGFloat = 16
    /// Hardware notch bottom corners on current MacBooks.
    static let notchRadius: CGFloat = 8

    static var geometryMetrics: NotchGeometry.Metrics {
        NotchGeometry.Metrics(
            chinWidthLogo: Size.chinWidthLogo,
            chinWidthMax: Size.chinWidthMax,
            chinHeight: chinHeight,
            panelWidth: Size.panelWidth,
            panelRadius: panelRadius,
            notchRadius: notchRadius
        )
    }
}
