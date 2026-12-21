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
    /// Height of the open panel's content. Screens set this once the router lands (GGS-104).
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
    let onTapClosed: () -> Void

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

            if model.isOpen {
                PanelPlaceholder()
                    .padding(.top, notch.height + metrics.chinHeight)
                    .frame(height: model.openHeight, alignment: .top)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture {
            if !model.isOpen {
                onTapClosed()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Margin")
        .accessibilityAddTraits(model.isOpen ? [] : .isButton)
    }
}

/// Stand-in content until the global nav (GGS-105) and Home (GGS-108) exist.
private struct PanelPlaceholder: View {
    var body: some View {
        VStack(spacing: 8) {
            Spacer().frame(height: Size.navRowHeight)
            Text("Home")
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
            Text("Screens arrive with the router. Esc or click outside to close.")
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
        }
        .frame(maxWidth: .infinity)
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
