import MarginDesign
import MarginKit
import Observation
import SwiftUI

/// What the notch view draws. `PanelController` owns it and drives open and close.
@MainActor
@Observable
final class NotchModel {
    var geometry: NotchGeometry
    var isOpen = false
    /// Quick actions float under the chin (closed panel only).
    var showsQuickActions = false
    /// Keyboard focus in Quick actions when they came from ⌥↓; nil when hover showed them.
    var quickActionFocus: PanelSection?
    /// The pointer has rested on a Quick actions button since they last appeared.
    var quickActionsEngaged = false
    /// Lists and Notes have slid out from behind the logo button.
    var quickActionsSidesOut = false
    /// Open tasks in Up next. The dots arrive with GGS-106; until then there are none, so the
    /// chin shows the Margin mark.
    var upNextCount = 0
    /// The panel's screen stack; also where a click on the notch reopens it.
    var router = PanelRouter()
    /// Height of the open panel. Screens set this once they have real content (GGS-108).
    var openHeight: CGFloat = 320
    /// Chin width: the logo width until the dots arrive (GGS-106).
    var chinWidth: CGFloat = Size.chinWidthLogo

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
    let onTapNotch: () -> Void
    let onPick: (PanelSection) -> Void
    /// Links the chin's mark and the logo button's, so the mark travels between them.
    @Namespace private var glyphSpace

    private var notch: CGRect {
        model.geometry.notch
    }

    private var metrics: NotchGeometry.Metrics {
        model.geometry.metrics
    }

    var body: some View {
        ZStack(alignment: .top) {
            PanelShape(bottomRadius: model.isOpen ? metrics.panelRadius : metrics.notchRadius)
                .fill(Color.Margin.bgNotch)
                .frame(
                    width: model.isOpen ? model.geometry.openFrame(height: model.openHeight).width : notch.width,
                    height: model.isOpen ? model.openHeight : notch.height
                )

            ChinShape(shoulder: NotchMetrics.chinShoulder)
                .fill(Color.Margin.bgNotch)
                .frame(width: model.chinWidth, height: metrics.chinHeight)
                .offset(y: notch.height)

            // With no tasks the chin shows the Margin mark; the dots replace it (GGS-106).
            // While Quick actions are out, the mark lives on the logo button instead.
            if model.upNextCount == 0, !model.showsQuickActions {
                MarginGlyph()
                    .fill(Color.Margin.textPrimary)
                    .matchedGeometryEffect(id: GlyphID.mark, in: glyphSpace)
                    .frame(width: Size.dot, height: Size.dot)
                    .scaleEffect(model.isOpen ? Size.dotScaleOpen : 1, anchor: .top)
                    .offset(y: notch.height + (metrics.chinHeight - Size.dot) / 2)
                    .allowsHitTesting(false)
            }

            // The click target for the closed notch and chin, above the shapes.
            Color.clear
                .frame(width: max(notch.width, model.chinWidth), height: notch.height + metrics.chinHeight)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !model.isOpen {
                        onTapNotch()
                    }
                }

            if model.showsQuickActions, !model.isOpen {
                QuickActionsRow(
                    focus: model.quickActionFocus,
                    sidesOut: model.quickActionsSidesOut,
                    glyphSpace: glyphSpace,
                    onPick: onPick,
                    onButtonHover: { model.quickActionsEngaged = true }
                )
                .offset(y: notch.height + metrics.chinHeight + QuickActionsMetrics.gap)
                // Grow out of the chin and shrink back up into it.
                .transition(
                    .scale(scale: 0.3, anchor: .top)
                        .combined(with: .offset(y: -QuickActionsMetrics.gap - QuickActionsMetrics.rowSize.height / 2))
                        .combined(with: .opacity)
                )
            }

            if model.isOpen {
                VStack(spacing: 0) {
                    NavRow(selected: model.router.current.section) { model.router.go(to: PanelRoute($0)) }
                    PanelPlaceholder(router: model.router) { model.router.back() }
                }
                .frame(width: model.geometry.openFrame(height: model.openHeight).width)
                .padding(.top, notch.height + metrics.chinHeight)
                .frame(height: model.openHeight, alignment: .top)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Margin")
        .accessibilityAddTraits(model.isOpen ? [] : .isButton)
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
        .overlay(alignment: .topLeading) {
            if router.canGoBack {
                Button(action: onBack) { Image(systemName: "chevron.left") }
                    .buttonStyle(.margin(.icon))
                    .accessibilityLabel("Back")
                    .padding(.leading, NotchMetrics.panelPadding)
            }
        }
    }

    private var title: String {
        switch router.current {
        case .list: "List"
        case .note: "Note"
        default: router.current.section.title
        }
    }
}

/// Shell sizes not yet in the Figma "Margin / Size" collection. Move each one into
/// design/tokens.json once it is a Figma variable.
enum NotchMetrics {
    /// Chin height below the notch line. Figma 24:1668 draws it 12.7 pt tall at 0.88 scale.
    static let chinHeight: CGFloat = 14
    /// How far the chin's shoulders curve in. Figma 181:8980 ("Chin shape").
    static let chinShoulder: CGFloat = 6
    /// Open panel bottom corners, measured from the Home frame (Figma 24:1816).
    static let panelRadius: CGFloat = 24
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
