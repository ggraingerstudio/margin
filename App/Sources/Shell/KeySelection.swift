import MarginDesign
import MarginKit
import Observation
import SwiftUI

/// Everything in the open panel the arrow keys can land on.
enum KeyTarget: Hashable {
    case section(PanelSection)
    case back
    case newList
    /// The capture field on Home, and the list's name at the end of it.
    case capture
    /// "See tomorrow →" on All clear.
    case allClearNext
    case destination
    /// "Today →" on Up next.
    case trackedList
    /// A task on Home, and one of its page's rows.
    case task(UUID)
    case row(UUID)
    case rowMenu(UUID)
    /// A line of the open task details, and the ticket's chip in one.
    case detail(DetailField)
    case ticketLink
    case done(UUID)
    case newTask
    case list(UUID)
    case listMenu(UUID)
    case note(UUID)
    case newNote
    case newFolder
    /// The Notes page's search field.
    case noteSearch
    /// A folder's name on the Notes page: ↵ opens or shuts it.
    case folder(UUID)
    /// A folder's •••.
    case folderMenu(UUID)
    /// A control on Settings, by name.
    case setting(String)
    /// The Search screen's field, and a result under it.
    case searchField
    case result(UUID)

    var isSection: Bool {
        if case .section = self {
            return true
        }
        return false
    }

    /// One line of a list's page.
    fileprivate var isLine: Bool {
        switch self {
        case .row, .done, .newTask: true
        default: false
        }
    }

    /// Where the first arrow press lands on a page with nothing selected.
    fileprivate var isStart: Bool {
        switch self {
        case .capture, .list, .row, .newTask, .note, .searchField: true
        default: false
        }
    }
}

/// Which thing the arrow keys are on, and where they can go from there.
@MainActor
@Observable
final class KeySelection {
    struct Stop {
        let frame: CGRect
        let action: () -> Void
    }

    private(set) var selected: KeyTarget?
    /// What's on screen now.
    @ObservationIgnored var stops: [KeyTarget: Stop] = [:]
    /// Where the selection last was, in case it goes away.
    @ObservationIgnored private var lastFrame: CGRect?
    /// The last move was made with the keys, so the next page should show a selection too.
    @ObservationIgnored private(set) var usesKeys = false

    func select(_ target: KeyTarget?, byKey: Bool = false) {
        usesKeys = byKey
        selected = target
        lastFrame = target.flatMap { stops[$0]?.frame }
    }

    /// False if there's nothing that way.
    func move(_ direction: ArrowNavigation.Direction) -> Bool {
        guard let next = target(direction) else { return false }
        select(next, byKey: true)
        return true
    }

    /// ↵ on the selection. False if there is none.
    func activate() -> Bool {
        guard let selected, let stop = stops[selected] else { return false }
        usesKeys = true
        stop.action()
        return true
    }

    private func target(_ direction: ArrowNavigation.Direction) -> KeyTarget? {
        let frames = stops.mapValues(\.frame)
        guard let selected, let start = frames[selected] else {
            // Its task was just checked off, say: carry on from the one that took its place.
            if selected != nil, let lastFrame {
                return ArrowNavigation.nearest(to: lastFrame, among: frames.filter { !$0.key.isSection })
            }
            return frames.filter(\.key.isStart).min { $0.value.minY < $1.value.minY }?.key
                ?? frames.keys.first { $0 == .section(.home) }
        }
        let others = frames.filter { $0.key != selected }
        // The page comes first, then the top bar, which never scrolls away.
        let page = others.filter { !$0.key.isSection }
        let bar = others.filter(\.key.isSection)
        if direction == .left || direction == .right {
            // Lines in a list are above and below each other, however far in they sit.
            let beside = selected.isLine ? page.filter { !$0.key.isLine } : page
            return ArrowNavigation.next(direction, from: start, among: selected.isSection ? bar : beside)
        }
        return ArrowNavigation.next(direction, from: start, among: page)
            ?? (direction == .up ? ArrowNavigation.next(direction, from: start, among: bar) : nil)
    }
}

// MARK: - In views

/// The targets on screen. Nested ones add to it.
private struct KeyStops: PreferenceKey {
    struct Stop {
        let anchor: Anchor<CGRect>
        let action: () -> Void
    }

    static var defaultValue: [KeyTarget: Stop] {
        [:]
    }

    static func reduce(value: inout [KeyTarget: Stop], nextValue: () -> [KeyTarget: Stop]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Lets the arrow keys land here. ↵ runs `action`.
    func keyTarget(
        _ target: KeyTarget,
        radius: CGFloat = Size.radiusMd,
        showsRing: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        modifier(KeyTargetRing(target: target, radius: radius, showsRing: showsRing))
            .transformAnchorPreference(key: KeyStops.self, value: .bounds) { stops, anchor in
                stops[target] = .init(anchor: anchor, action: action)
            }
    }

    /// Tells `keys` where everything in this view is.
    func tracksKeyTargets(_ keys: KeySelection) -> some View {
        backgroundPreferenceValue(KeyStops.self) { stops in
            GeometryReader { keys.track(stops, in: $0) }
        }
        .environment(keys)
    }
}

private extension KeySelection {
    /// Remembers where everything is. `stops` isn't observed, so writing it while drawing is safe.
    func track(_ found: [KeyTarget: KeyStops.Stop], in proxy: GeometryProxy) -> some View {
        stops = found.mapValues { Stop(frame: proxy[$0.anchor], action: $0.action) }
        return Color.clear
    }
}

private struct KeyTargetRing: ViewModifier {
    let target: KeyTarget
    let radius: CGFloat
    let showsRing: Bool
    @Environment(KeySelection.self) private var keys: KeySelection?

    func body(content: Content) -> some View {
        let isSelected = keys?.selected == target
        content
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.Margin.textSecondary, lineWidth: 1.5)
                    .opacity(isSelected && showsRing ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .animation(Motion.hover, value: isSelected)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .id(target)
    }
}
