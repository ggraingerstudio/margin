import AppKit
import MarginDesign
import SwiftUI

extension View {
    /// Margin's tooltip (Figma N10.2 375:10754): `name`, then its key in a quieter color, in a
    /// small card that shows after the pointer rests on the view. Use instead of `.help`.
    /// `edge` is the side it shows on; it flips if there's no room on the screen.
    func tip(_ name: String, key: String? = nil, edge: VerticalEdge = .bottom) -> some View {
        modifier(TipModifier(tip: Tip(name: name, key: key), edge: edge))
    }

    /// A bigger tip: a sentence on what it does, and a moving picture of it when one helps.
    func tip(_ name: String, detail: String, preview: TipPreview? = nil, edge: VerticalEdge = .bottom) -> some View {
        modifier(TipModifier(tip: Tip(name: name, detail: detail, preview: preview), edge: edge))
    }
}

struct Tip: Equatable {
    var name: String
    var key: String?
    var detail: String?
    var preview: TipPreview?
}

private struct TipModifier: ViewModifier {
    let tip: Tip
    let edge: VerticalEdge
    @State private var anchor = TipAnchor()
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        content
            .background(TipAnchorView(anchor: anchor))
            .onHover { inside in
                if inside, let view = anchor.view {
                    TipWindow.shared.show(tip, over: view, edge: edge, owner: owner)
                } else {
                    TipWindow.shared.hide(owner: owner)
                }
            }
            // A click acts on the view; the tip would only be in the way.
            .simultaneousGesture(TapGesture().onEnded { TipWindow.shared.hide(owner: owner) })
            .onDisappear { TipWindow.shared.hide(owner: owner) }
            .onChange(of: tip) { _, new in TipWindow.shared.update(new, owner: owner) }
            // VoiceOver reads the tip here, as the view's hint; its window stays out of the way.
            // Not its name, which is what the view already says: VoiceOver would read it twice.
            .accessibilityHint(Text([tip.key, tip.detail].compactMap(\.self).joined(separator: ", ")))
    }
}

/// Where on the screen the view with the tip is.
@MainActor
private final class TipAnchor {
    weak var view: NSView?
}

private struct TipAnchorView: NSViewRepresentable {
    let anchor: TipAnchor

    func makeNSView(context _: Context) -> NSView {
        let view = PassThroughView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context _: Context) {
        anchor.view = view
    }

    private final class PassThroughView: NSView {
        override func hitTest(_: NSPoint) -> NSView? {
            nil
        }
    }
}

/// The tip's own window, so the panel's edges and the rows around it never cover it.
@MainActor
final class TipWindow {
    static let shared = TipWindow()

    /// How long the pointer rests before the tip shows, and the space between it and the view.
    private static let delay = Duration.milliseconds(600)
    private static let gap: CGFloat = 6

    private let window: NSPanel
    private let hosting = NSHostingView(rootView: TipView(tip: Tip(name: "")))
    private var owner: UUID?
    private var pending: Task<Void, Never>?

    private init() {
        window = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.contentView = hosting
        // Not a window to VoiceOver: hovering would announce a "system dialog" each time.
        window.setAccessibilityElement(false)
        hosting.setAccessibilityElement(false)
        hosting.setAccessibilityChildren([])
    }

    func show(_ tip: Tip, over view: NSView, edge: VerticalEdge, owner: UUID) {
        self.owner = owner
        pending?.cancel()
        // Moving from one button to the next shows the next tip right away, as macOS does.
        let wait = window.isVisible ? Duration.zero : Self.delay
        pending = Task { [weak self, weak view] in
            try? await Task.sleep(for: wait)
            guard let self, let view, !Task.isCancelled, self.owner == owner else { return }
            place(tip, over: view, edge: edge)
        }
    }

    func update(_ tip: Tip, owner: UUID) {
        guard self.owner == owner, window.isVisible else { return }
        hosting.rootView = TipView(tip: tip)
        let size = hosting.fittingSize
        var frame = window.frame
        frame.origin.x += (frame.width - size.width) / 2
        frame.size = size
        window.setFrame(frame, display: true)
    }

    func hide(owner: UUID) {
        guard self.owner == owner else { return }
        self.owner = nil
        pending?.cancel()
        guard window.isVisible else { return }
        window.orderOut(nil)
        // Some tips move, and would go on moving out of sight.
        hosting.rootView = TipView(tip: Tip(name: ""))
    }

    private func place(_ tip: Tip, over view: NSView, edge: VerticalEdge) {
        guard let parent = view.window, let screen = parent.screen else { return }
        hosting.rootView = TipView(tip: tip)
        let size = hosting.fittingSize
        let rect = parent.convertToScreen(view.convert(view.bounds, to: nil))
        let visible = screen.frame
        let below = rect.minY - Self.gap - size.height
        let above = rect.maxY + Self.gap
        // Screen coordinates go up, so "below" is the smaller y.
        var y = edge == .bottom ? below : above
        if edge == .bottom, below < visible.minY {
            y = above
        } else if edge == .top, above + size.height > visible.maxY {
            y = below
        }
        let x = min(max(rect.midX - size.width / 2, visible.minX + 4), visible.maxX - size.width - 4)
        window.setFrame(NSRect(origin: NSPoint(x: x.rounded(), y: y.rounded()), size: size), display: true)
        window.orderFrontRegardless()
    }
}

private struct TipView: View {
    let tip: Tip

    var body: some View {
        if tip.detail != nil || tip.preview != nil {
            TipCard(tip: tip)
        } else {
            line
        }
    }

    private var line: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return HStack(spacing: 8) {
            Text(tip.name.count > 60 ? tip.name.prefix(30) + "…" + tip.name.suffix(29) : tip.name)
                .foregroundStyle(Color.Margin.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            if let key = tip.key {
                Text(key)
                    .foregroundStyle(Color.Margin.textSecondary)
            }
        }
        .marginText(.small)
        .padding(.horizontal, 8)
        .frame(height: 26)
        .fixedSize()
        .background(shape.fill(Color.Margin.bgRaised))
        .overlay(shape.strokeBorder(Color.Margin.borderRule, lineWidth: 1))
    }
}
